//
//  GuardianClient.swift
//  Guardian
//
//  Async REST helper for a single Guardian server.
//

import Foundation

/// Supplies an `Authorization` header value, if any. Reading is open today;
/// control endpoints will need the paired-device token (Phase 2).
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

    /// Guardian timestamps are JavaScript epoch milliseconds.
    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return decoder
    }

    // MARK: Endpoints

    /// `GET /api/status`, decoded only as far as the server's identity.
    func status() async throws -> ServerIdentity {
        try await get("api/status", as: ServerIdentity.self)
    }

    // MARK: Plumbing

    func get<T: Decodable & Sendable>(_ path: String, as type: T.Type) async throws -> T {
        let data = try await send(makeRequest(path: path))
        do {
            return try Self.makeDecoder().decode(T.self, from: data)
        } catch {
            throw GuardianError.notGuardian
        }
    }

    func makeRequest(path: String, method: String = "GET", accept: String = "application/json") async -> URLRequest {
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = method
        request.timeoutInterval = Self.requestTimeout
        request.setValue(accept, forHTTPHeaderField: "Accept")
        if let header = await authorization?() {
            request.setValue(header, forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private func send(_ request: URLRequest) async throws -> Data {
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
