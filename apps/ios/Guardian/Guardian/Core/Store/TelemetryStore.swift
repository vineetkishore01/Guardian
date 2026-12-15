//
//  TelemetryStore.swift
//  Guardian
//
//  The single source of live data for the UI. One SSE connection drives
//  everything; the store opens it when the scene becomes active (after an
//  immediate `/api/status`) and closes it in the background, where iOS would
//  kill it anyway.
//

import Foundation
import Observation

@Observable
@MainActor
final class TelemetryStore {
    private(set) var identity: ServerIdentity?
    private(set) var connection: ConnectionState = .connecting
    /// When the last frame arrived, on the phone's clock (server and phone
    /// clocks drift, so server timestamps are not used for "synced N s ago").
    private(set) var lastSyncAt: Date?
    private(set) var lastFrameBytes: Int?
    private(set) var framesReceived = 0
    /// The most recent REST failure, if the initial `status()` failed.
    private(set) var lastError: GuardianError?

    private(set) var profile: ServerProfile?
    private var streamTask: Task<Void, Never>?
    private var liveStream: LiveStream?

    init(profile: ServerProfile? = nil) {
        self.profile = profile
    }

    var isRunning: Bool { streamTask != nil }

    /// Points the store at a (possibly different) server, clearing old data.
    func configure(profile: ServerProfile?) {
        guard profile != self.profile else { return }
        let wasRunning = isRunning
        stop()
        self.profile = profile
        identity = nil
        lastSyncAt = nil
        lastFrameBytes = nil
        framesReceived = 0
        lastError = nil
        connection = .connecting
        if wasRunning { start() }
    }

    func start() {
        guard streamTask == nil, let profile else { return }
        let stream = LiveStream(baseURL: profile.baseURL)
        liveStream = stream
        connection = .connecting

        streamTask = Task { [weak self] in
            await self?.refresh()
            let events = await stream.events()
            for await event in events {
                guard let self, !Task.isCancelled else { break }
                await self.handle(event)
            }
        }
    }

    func stop() {
        streamTask?.cancel()
        streamTask = nil
        if let liveStream {
            Task { await liveStream.stop() }
        }
        liveStream = nil
    }

    /// `GET /api/status` now, independent of the stream.
    func refresh() async {
        guard let profile else { return }
        do {
            identity = try await GuardianClient(baseURL: profile.baseURL).status()
            lastSyncAt = Date()
            lastError = nil
        } catch {
            lastError = GuardianError(error)
        }
    }

    private func handle(_ event: LiveEvent) async {
        switch event {
        case .stateChanged(let state):
            connection = state
        case .frame(let data):
            framesReceived += 1
            lastFrameBytes = data.count
            lastSyncAt = Date()
            if let decoded = await Self.decodeIdentity(data) {
                if decoded != identity { identity = decoded }
            }
        }
    }

    /// Full frames are ~100 KB of JSON, so decoding stays off the main actor.
    @concurrent
    private nonisolated static func decodeIdentity(_ data: Data) async -> ServerIdentity? {
        try? GuardianClient.makeDecoder().decode(ServerIdentity.self, from: data)
    }
}

#if DEBUG
extension TelemetryStore {
    /// A store frozen in a given state, for previews.
    static func preview(
        identity: ServerIdentity? = .preview,
        connection: ConnectionState = .live,
        frames: Int = 42,
        bytes: Int = 108_189
    ) -> TelemetryStore {
        let store = TelemetryStore(profile: ServerProfile(name: "homelab", baseURL: URL(string: "http://192.168.1.10:3001")!))
        store.identity = identity
        store.connection = connection
        store.framesReceived = frames
        store.lastFrameBytes = bytes
        store.lastSyncAt = Date().addingTimeInterval(-3)
        return store
    }
}
#endif
