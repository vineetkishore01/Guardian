//
//  TelemetryStore.swift
//  Guardian
//
//  The single source of live data for the UI. One SSE connection carries the
//  topics the visible screen needs (`summary` and `problems` always), opened
//  when the scene becomes active and closed in the background, where iOS
//  would kill it anyway. Changing topics reconnects, and every connect starts
//  with a fresh snapshot of each topic.
//
//  Everything shown is Core's judgement: the verdict, problems, issues and
//  severities arrive as data. Nothing is re-derived here.
//

import Foundation
import Observation
import WidgetKit

@Observable
@MainActor
final class TelemetryStore {
    // MARK: Connection

    private(set) var profile: ServerProfile?
    private(set) var connection: ConnectionState = .connecting
    /// When the last event arrived, on the phone's clock (server and phone
    /// clocks drift, so server timestamps are not used for "synced N s ago").
    private(set) var lastSyncAt: Date?
    /// Bumped on every summary; drives the status-dot pulse and haptics.
    private(set) var tick = 0
    /// True while showing data restored from the last session, not this connection.
    private(set) var isShowingCachedData = false

    // MARK: Server

    private(set) var meta: API.Meta?

    // MARK: Topics

    private(set) var summary: API.LiveSummary?
    private(set) var problems: [API.Problem] = []
    /// Visible order: as the server lists them.
    private(set) var containers: [API.ContainerItem] = []
    private(set) var customApps: [API.CustomAppBookmark] = []
    private(set) var serviceHealth: [API.ServiceHealthReport] = []
    private(set) var logSignals: [API.ContainerLogSignal] = []
    private(set) var host: API.LiveHost?
    private(set) var storage: API.LiveStorage?
    private(set) var network: API.LiveNetwork?
    private(set) var routers: API.LiveRouters?
    /// Sparkline series: `/history/recent`, then one point per summary.
    private(set) var history: [API.HistoryPoint] = []

    /// Topics the visible screen needs, beyond `summary` and `problems`.
    private(set) var screenTopics: Set<LiveTopic> = [.host]

    static let historyCap = 120
    private static let baseTopics: Set<LiveTopic> = [.summary, .problems]

    private var containersSeq: Int?
    private var streamTask: Task<Void, Never>?
    private var liveStream: LiveStream?
    private var lastWidgetReload: Date = .distantPast

    init(profile: ServerProfile? = nil) {
        self.profile = profile
    }

    var isRunning: Bool { streamTask != nil }

    var topics: [LiveTopic] { Self.baseTopics.union(screenTopics).sorted() }

    /// The hostname to show, from the freshest source.
    var hostname: String? { summary?.hostname ?? meta?.hostname }

    /// True when any data source is sample data; the UI must label it.
    var isSampleData: Bool {
        guard let sources = summary?.sources ?? meta?.sources else { return false }
        return sources.host == .synthetic || sources.docker == .synthetic
    }

    func container(named name: String) -> API.ContainerItem? {
        containers.first { $0.name == name || $0.id == name }
    }

    // MARK: Lifecycle

    /// Points the store at a (possibly different) server, clearing old data.
    func configure(profile: ServerProfile?) {
        guard profile != self.profile else { return }
        let wasRunning = isRunning
        stop()
        self.profile = profile
        clear()
        restoreCachedSummary()
        if wasRunning { start() }
    }

    func start() {
        guard streamTask == nil, let profile else { return }
        let stream = LiveStream(
            baseURL: profile.baseURL,
            topics: topics.map(\.rawValue),
            authorization: ServerStore.authorization(for: profile)
        )
        liveStream = stream
        if connection != .live { connection = .connecting }

        streamTask = Task { [weak self] in
            await self?.loadSideData()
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

    /// The visible screen changed. Reconnects only when the topic set changes.
    func setScreenTopics(_ topics: Set<LiveTopic>) {
        let next = topics.subtracting(Self.baseTopics)
        guard next != screenTopics else { return }
        screenTopics = next
        restartStream()
    }

    /// Pull to refresh: resubscribe for fresh snapshots of every topic.
    func refresh() async {
        restartStream()
        await loadSideData()
    }

    private func restartStream() {
        guard isRunning else { return }
        stop()
        start()
    }

    /// `/meta` and the sparkline seed, fetched once per connection.
    private func loadSideData() async {
        guard let profile else { return }
        let client = GuardianClient(baseURL: profile.baseURL)
        if let meta = try? await client.meta() { self.meta = meta }
        if let recent = try? await client.recentHistory() {
            // Points that already arrived on the stream are newer; keep them.
            let since = history.first?.timestamp ?? .infinity
            history = Array((recent.points.filter { $0.timestamp < since } + history).suffix(Self.historyCap))
        }
    }

    // MARK: Events

    private func handle(_ event: LiveEvent) async {
        switch event {
        case .stateChanged(let state):
            connection = state
        case .topic(let name, let data):
            guard let payload = await Self.decode(name: name, data: data) else { return }
            apply(payload)
            lastSyncAt = Date()
            isShowingCachedData = false
        }
    }

    /// Payloads can be tens of KB, so decoding stays off the main actor.
    @concurrent
    private nonisolated static func decode(name: String, data: Data) async -> LivePayload? {
        do {
            return try LivePayload.decode(name: name, data: data)
        } catch {
            #if DEBUG
            print("[Guardian] Could not decode \(name): \(error)")
            #endif
            return nil
        }
    }

    private func apply(_ payload: LivePayload) {
        switch payload {
        case .summary(let s):
            summary = s
            tick += 1
            if history.last.map({ s.point.timestamp > $0.timestamp }) ?? true {
                history.append(s.point)
                if history.count > Self.historyCap { history.removeFirst(history.count - Self.historyCap) }
            }
            saveWidgetSnapshot(s)
        case .problems(let p):
            problems = p.problems
        case .containers(.snapshot(let snap)):
            containers = snap.containers
            customApps = snap.customApps
            serviceHealth = snap.serviceHealth
            logSignals = snap.logSignals
            containersSeq = snap.seq
        case .containers(.diff(let diff)):
            // A diff for a state we do not hold means one was missed: resync.
            guard diff.baseSeq == containersSeq else {
                restartStream()
                return
            }
            containers = Self.applying(diff, to: containers)
            if let apps = diff.customApps { customApps = apps }
            if let health = diff.serviceHealth { serviceHealth = health }
            if let signals = diff.logSignals { logSignals = signals }
            containersSeq = diff.seq
        case .host(let h):
            host = h
        case .storage(let s):
            storage = s
        case .network(let n):
            network = n
        case .routers(let r):
            routers = r
        }
    }

    /// Merges a containers diff: removals dropped, upserts replace in place,
    /// new containers appended in the order the server sent them.
    nonisolated static func applying(_ diff: API.LiveContainersDiff, to containers: [API.ContainerItem]) -> [API.ContainerItem] {
        let removed = Set(diff.removed)
        var byId: [String: API.ContainerItem] = [:]
        for c in containers where !removed.contains(c.id) { byId[c.id] = c }
        for c in diff.upserts { byId[c.id] = c }
        var ordered = containers.compactMap { byId.removeValue(forKey: $0.id) }
        ordered += diff.upserts.filter { byId.removeValue(forKey: $0.id) != nil }
        return ordered
    }

    /// Optimistic local updates after an action, until the next event lands.
    func replaceProbes(_ probes: [API.ServiceProbeResult]) {
        guard var network else { return }
        network.probes = probes
        self.network = network
    }

    func replaceWan(_ wan: API.WanTelemetry) {
        guard var network else { return }
        network.wan = wan
        self.network = network
    }

    // MARK: Cache

    private func clear() {
        meta = nil
        summary = nil
        problems = []
        containers = []
        customApps = []
        serviceHealth = []
        logSignals = []
        host = nil
        storage = nil
        network = nil
        routers = nil
        history = []
        containersSeq = nil
        lastSyncAt = nil
        connection = .connecting
        isShowingCachedData = false
    }

    /// Shows the last summary from a previous session (e.g. opened away from
    /// home), clearly marked as not live.
    private func restoreCachedSummary() {
        guard let profile, SharedContainer.loadProfile()?.baseURL == profile.baseURL,
              let snapshot = SharedContainer.loadSnapshot()
        else { return }
        summary = snapshot.summary
        problems = snapshot.summary.problems
        lastSyncAt = snapshot.savedAt
        isShowingCachedData = true
    }

    private func saveWidgetSnapshot(_ s: API.LiveSummary) {
        let cpu = history.suffix(WidgetSnapshot.maxPoints).map(\.cpu)
        SharedContainer.saveSnapshot(WidgetSnapshot(summary: s, cpuSeries: Array(cpu), savedAt: Date()))
        // WidgetKit budgets reloads; a few per hour is plenty for a glance.
        if Date().timeIntervalSince(lastWidgetReload) > 5 * 60 {
            lastWidgetReload = Date()
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}

#if DEBUG
extension TelemetryStore {
    /// A store loaded from the bundled preview fixture, frozen in a given state.
    static func preview(connection: ConnectionState = .live) -> TelemetryStore {
        let store = TelemetryStore(profile: ServerProfile(name: "homelab", baseURL: URL(string: "http://192.168.1.10:3001")!))
        store.connection = connection
        let fixture = PreviewFixture.shared
        store.summary = fixture.summary
        store.problems = fixture.problems
        store.containers = fixture.containers
        store.host = fixture.host
        store.storage = fixture.storage
        store.network = fixture.network
        store.routers = fixture.routers
        store.history = fixture.history
        store.meta = fixture.meta
        store.lastSyncAt = Date().addingTimeInterval(-3)
        store.tick = 1
        return store
    }
}
#endif
