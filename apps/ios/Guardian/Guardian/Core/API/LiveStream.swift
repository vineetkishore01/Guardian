//
//  LiveStream.swift
//  Guardian
//
//  Holds one `GET /api/v1/live?topics=…` Server-Sent Events connection open,
//  feeds the bytes through `SSEParser`, and keeps it alive:
//  - reconnects with backoff (1, 2, 5, 10 s, capped);
//  - a stall watchdog drops the connection when no byte arrives for 45 s
//    (the server's heartbeat is 20 s, so that is two missed beats plus slack).
//
//  Each topic event is yielded with its name and raw `Data`; decoding is the
//  consumer's job, off the main actor. Every (re)connect starts with a
//  snapshot of each subscribed topic, so a reconnect also resynchronises.
//

import Foundation
import Synchronization

nonisolated enum LiveEvent: Sendable {
    /// One topic payload: `summary`, `containers`, `host`, … with its `id: <seq>`.
    case topic(name: String, data: Data)
    case stateChanged(ConnectionState)
}

actor LiveStream {
    nonisolated struct Configuration: Sendable {
        var backoff: [Duration] = [.seconds(1), .seconds(2), .seconds(5), .seconds(10)]
        var stallTimeout: Duration = .seconds(45)
        /// Consecutive failed attempts before the state turns `.offline`.
        var offlineAfterFailures = 3
    }

    let baseURL: URL
    /// Topic names for `?topics=`. Never empty: an empty list would get legacy whole-state frames.
    let topics: [String]
    private let session: URLSession
    private let configuration: Configuration
    private let authorization: AuthorizationProvider?
    private var pumpTask: Task<Void, Never>?

    init(
        baseURL: URL,
        topics: [String],
        session: URLSession = LiveStream.defaultSession,
        configuration: Configuration = Configuration(),
        authorization: AuthorizationProvider? = nil
    ) {
        self.baseURL = baseURL
        self.topics = topics.isEmpty ? ["summary"] : topics
        self.session = session
        self.configuration = configuration
        self.authorization = authorization
    }

    /// The stall watchdog, not the URL loading system, decides when a quiet
    /// stream is dead, so the request timeout sits well above it.
    static let defaultSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 120
        configuration.timeoutIntervalForResource = 60 * 60 * 24
        configuration.waitsForConnectivity = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }()

    /// Starts (or restarts) the connection loop and returns its events.
    /// Ending iteration of the returned stream stops the connection.
    func events() -> AsyncStream<LiveEvent> {
        pumpTask?.cancel()
        let (stream, continuation) = AsyncStream.makeStream(of: LiveEvent.self, bufferingPolicy: .bufferingNewest(16))
        let task = Task { await self.run(continuation) }
        pumpTask = task
        continuation.onTermination = { _ in task.cancel() }
        return stream
    }

    func stop() {
        pumpTask?.cancel()
        pumpTask = nil
    }

    // MARK: Connection loop

    private func run(_ continuation: AsyncStream<LiveEvent>.Continuation) async {
        defer { continuation.finish() }
        var failures = 0
        var outageStart: Date?
        var isOffline = false
        var lastEventID: String?

        continuation.yield(.stateChanged(.connecting))

        while !Task.isCancelled {
            var request = await makeRequest()
            if let lastEventID { request.setValue(lastEventID, forHTTPHeaderField: "Last-Event-ID") }

            let outcome = await Self.connectOnce(
                request: request,
                session: session,
                stallTimeout: configuration.stallTimeout,
                continuation: continuation
            )
            if Task.isCancelled { break }

            lastEventID = outcome.lastEventID ?? lastEventID
            if outcome.receivedFrame {
                failures = 0
                outageStart = nil
                isOffline = false
            }

            let since = outageStart ?? Date()
            outageStart = since
            failures += 1

            if failures >= configuration.offlineAfterFailures {
                isOffline = true
                continuation.yield(.stateChanged(.offline(outcome.error ?? .unreachable)))
            } else if !isOffline {
                continuation.yield(.stateChanged(.reconnecting(since: since)))
            }

            let delay = configuration.backoff[min(failures - 1, configuration.backoff.count - 1)]
            do {
                try await Task.sleep(for: delay)
            } catch {
                break
            }
        }
    }

    private func makeRequest() async -> URLRequest {
        let url = baseURL
            .appending(path: "api/v1/live")
            .appending(queryItems: [URLQueryItem(name: "topics", value: topics.joined(separator: ","))])
        var request = URLRequest(url: url)
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        if let header = await authorization?() {
            request.setValue(header, forHTTPHeaderField: "Authorization")
        }
        return request
    }

    // MARK: One connection

    nonisolated struct Outcome: Sendable {
        var receivedFrame: Bool
        var lastEventID: String?
        var error: GuardianError?
    }

    /// Runs one connection to completion, entirely off the actor so the
    /// byte-by-byte loop never hops executors.
    @concurrent
    private nonisolated static func connectOnce(
        request: URLRequest,
        session: URLSession,
        stallTimeout: Duration,
        continuation: AsyncStream<LiveEvent>.Continuation
    ) async -> Outcome {
        let activity = ActivityMonitor()
        var parser = SSEParser()
        var watchdog: Task<Void, Never>?
        defer { watchdog?.cancel() }

        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse else { throw GuardianError.notGuardian }
            guard http.statusCode == 200 else {
                var body = Data()
                for try await byte in bytes {
                    body.append(byte)
                    if body.count >= 4096 { break }
                }
                throw GuardianError.fromResponse(status: http.statusCode, body: body)
            }
            guard http.value(forHTTPHeaderField: "Content-Type")?.contains("text/event-stream") == true else {
                throw GuardianError.notGuardian
            }

            activity.touch()
            let dataTask = bytes.task
            watchdog = Task.detached {
                await Self.watch(activity: activity, stallTimeout: stallTimeout, dataTask: dataTask)
            }

            var sinceTouch = 0
            for try await byte in bytes {
                sinceTouch += 1
                if byte == 0x0A || sinceTouch >= 4096 {
                    activity.touch()
                    sinceTouch = 0
                }
                // Named topic events only; unnamed legacy frames are never requested.
                guard let event = parser.feed(byte: byte), event.event != "message" else { continue }
                if activity.recordFrame() == 1 {
                    continuation.yield(.stateChanged(.live))
                }
                continuation.yield(.topic(name: event.event, data: Data(event.data.utf8)))
            }
            // Server closed the stream cleanly.
            return Outcome(receivedFrame: activity.frameCount > 0, lastEventID: parser.lastEventID.nilIfEmpty, error: nil)
        } catch {
            let mapped: GuardianError = activity.didStall ? .stalled : GuardianError(error)
            return Outcome(receivedFrame: activity.frameCount > 0, lastEventID: parser.lastEventID.nilIfEmpty, error: mapped)
        }
    }

    private nonisolated static func watch(activity: ActivityMonitor, stallTimeout: Duration, dataTask: URLSessionDataTask) async {
        let interval = min(stallTimeout / 4, .seconds(5))
        while !Task.isCancelled {
            do { try await Task.sleep(for: interval) } catch { return }
            if activity.idleTime > stallTimeout {
                activity.markStalled()
                dataTask.cancel()
                return
            }
        }
    }
}

/// Thread-safe bookkeeping shared by the reader and the watchdog.
private nonisolated final class ActivityMonitor: Sendable {
    private struct State {
        var lastActivity = ContinuousClock.now
        var frames = 0
        var stalled = false
    }

    private let state = Mutex(State())

    func touch() {
        state.withLock { $0.lastActivity = .now }
    }

    /// Records a frame and returns the frame count for this connection.
    func recordFrame() -> Int {
        state.withLock {
            $0.lastActivity = .now
            $0.frames += 1
            return $0.frames
        }
    }

    func markStalled() { state.withLock { $0.stalled = true } }

    var frameCount: Int { state.withLock { $0.frames } }
    var didStall: Bool { state.withLock { $0.stalled } }
    var idleTime: Duration { state.withLock { ContinuousClock.now - $0.lastActivity } }
}

private extension String {
    nonisolated var nilIfEmpty: String? { isEmpty ? nil : self }
}
