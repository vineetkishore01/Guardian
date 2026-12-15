//
//  GuardianClient.swift
//  Guardian
//
//  Async REST client for one Guardian server, over API v1. Payloads are the
//  generated `API.*` models (Core/Models/Generated/GuardianAPI.swift), so the
//  wire format is never re-declared by hand.
//
//  Reads are open. Writes send the paired-device token as a bearer header;
//  without one the server answers 401 (`GuardianError.isUnauthorized`) and
//  the UI offers to unlock controls.
//

import Foundation

/// Supplies an `Authorization` header value, if any.
typealias AuthorizationProvider = @Sendable () async -> String?

nonisolated struct GuardianClient: Sendable {
    static let requestTimeout: TimeInterval = 10

    let baseURL: URL
    let session: URLSession
    let authorization: AuthorizationProvider?

    init(baseURL: URL, session: URLSession = GuardianClient.defaultSession, authorization: AuthorizationProvider? = nil) {
        self.baseURL = baseURL
        self.session = session
        self.authorization = authorization
    }

    /// Ephemeral session with a 10 s timeout that fails fast instead of
    /// waiting for connectivity.
    static let defaultSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = requestTimeout
        configuration.timeoutIntervalForResource = requestTimeout * 3
        configuration.waitsForConnectivity = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }()

    /// Speed tests and image updates run for a minute or more.
    static let longSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 180
        configuration.timeoutIntervalForResource = 300
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }()

    static func makeDecoder() -> JSONDecoder { JSONDecoder() }

    // MARK: System and pairing

    func meta() async throws -> API.Meta { try await get("meta") }
    func pairingSession() async throws -> API.Session { try await get("session") }

    /// Exchanges a one-time code for a device token (native clients get it in the body).
    func pair(code: String, name: String) async throws -> API.PairResponse {
        try await send("pair", method: "POST", body: API.PairRequest(client: .native, code: code, name: name))
    }

    func requestNewPairingCode() async throws -> API.OkResponse {
        try await send("pair/new-code", method: "POST")
    }

    func devices() async throws -> API.DevicesResponse { try await get("devices") }

    func revokeDevice(id: String) async throws -> API.OkResponse {
        try await send("devices/\(id.pathEscaped)", method: "DELETE")
    }

    // MARK: State

    func summary() async throws -> API.LiveSummary { try await get("summary") }
    func recentHistory() async throws -> API.RecentHistoryResponse { try await get("history/recent") }
    func config() async throws -> API.UserConfigStore { try await get("config") }

    func history(_ metric: API.MetricKey, range: API.HistoryRange) async throws -> API.HistorySeriesResponse {
        try await get("history/\(metric.rawValue)", query: ["range": range.rawValue])
    }

    func processes(sort: API.ProcessSort, limit: Int = 40, search: String? = nil) async throws -> API.ProcessesResponse {
        var query = ["sort": sort.rawValue, "limit": String(limit)]
        if let search, !search.isEmpty { query["search"] = search }
        return try await get("processes", query: query)
    }

    func logs(level: API.LogLevel?, scope: String?, limit: Int = 300) async throws -> API.LogsResponse {
        var query = ["limit": String(limit)]
        if let level { query["level"] = level.rawValue }
        if let scope { query["scope"] = scope }
        return try await get("logs", query: query)
    }

    // MARK: Containers

    func container(id: String) async throws -> API.ContainerItem { try await get("containers/\(id.pathEscaped)") }

    func containerLogs(id: String, tail: Int = 200) async throws -> API.ContainerLogsResponse {
        try await get("containers/\(id.pathEscaped)/logs", query: ["tail": String(tail)])
    }

    enum ContainerAction: String, Sendable { case restart, stop, start }

    func perform(_ action: ContainerAction, container id: String) async throws -> API.ContainerActionResponse {
        try await send("containers/\(id.pathEscaped)/\(action.rawValue)", method: "POST")
    }

    func updateImage(container id: String) async throws -> API.ContainerUpdateResponse {
        try await send("containers/\(id.pathEscaped)/update", method: "POST", session: Self.longSession)
    }

    /// Display and alert overrides, keyed by container name.
    func updateOverride(name: String, _ patch: API.ContainerOverrideUpdate) async throws -> API.UserConfigStore {
        try await send("containers/\(name.pathEscaped)/custom", method: "POST", body: patch)
    }

    func prune(scope: API.PruneScope) async throws -> API.PruneResponse {
        try await send("docker/prune", method: "POST", body: API.PruneRequest(scope: scope))
    }

    // MARK: Storage

    func refreshSmart() async throws -> API.SmartRefreshResponse {
        try await send("disks/smart/refresh", method: "POST", session: Self.longSession)
    }

    // MARK: Network

    func refreshProbes() async throws -> [API.ServiceProbeResult] { try await send("probes/refresh", method: "POST") }
    func speedtestHistory() async throws -> API.SpeedtestHistoryResponse { try await get("speedtest/history") }
    func speedtestProgress() async throws -> API.SpeedtestProgressResponse { try await get("speedtest/progress") }

    func runSpeedtest() async throws -> API.SpeedtestRunResponse {
        try await send("speedtest/run", method: "POST", session: Self.longSession)
    }

    func refreshWan() async throws -> API.WanRefreshResponse { try await send("network/wan/refresh", method: "POST") }

    // MARK: Settings and power

    func updateSettings(_ patch: API.SettingsUpdateRequest) async throws -> API.UserConfigStore {
        try await send("config/settings", method: "POST", body: patch)
    }

    func powerCapability() async throws -> API.PowerCapability { try await get("power") }

    func power(_ action: API.PowerAction, confirmation: String) async throws -> API.PowerActionResponse {
        try await send("power/\(action.rawValue)", method: "POST", body: API.PowerActionRequest(confirmation: confirmation))
    }

    // MARK: Plumbing

    func get<T: Decodable & Sendable>(_ path: String, query: [String: String] = [:]) async throws -> T {
        let request = await makeRequest(path: path, query: query)
        return try await decode(Self.data(for: request, session: session))
    }

    func send<T: Decodable & Sendable>(
        _ path: String,
        method: String,
        session: URLSession? = nil
    ) async throws -> T {
        let request = await makeRequest(path: path, method: method)
        return try await decode(Self.data(for: request, session: session ?? self.session))
    }

    func send<T: Decodable & Sendable, Body: Encodable & Sendable>(
        _ path: String,
        method: String,
        body: Body,
        session: URLSession? = nil
    ) async throws -> T {
        var request = await makeRequest(path: path, method: method)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        return try await decode(Self.data(for: request, session: session ?? self.session))
    }

    func makeRequest(path: String, method: String = "GET", query: [String: String] = [:]) async -> URLRequest {
        var url = baseURL.appending(path: "api/v1").appending(path: path)
        if !query.isEmpty {
            url = url.appending(queryItems: query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) })
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = Self.requestTimeout
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let header = await authorization?() {
            request.setValue(header, forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private func decode<T: Decodable>(_ data: Data) throws -> T {
        do {
            return try Self.makeDecoder().decode(T.self, from: data)
        } catch {
            throw GuardianError.notGuardian
        }
    }

    private static func data(for request: URLRequest, session: URLSession) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw GuardianError(error)
        }
        guard let http = response as? HTTPURLResponse else {
            throw GuardianError.notGuardian
        }
        guard (200..<300).contains(http.statusCode) else {
            throw GuardianError.fromResponse(status: http.statusCode, body: data)
        }
        return data
    }
}

extension GuardianError {
    /// The server wants a paired device for this action.
    nonisolated var isUnauthorized: Bool {
        if case .server(401, _, _) = self { return true }
        return false
    }
}

private extension String {
    nonisolated var pathEscaped: String {
        addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))) ?? self
    }
}
