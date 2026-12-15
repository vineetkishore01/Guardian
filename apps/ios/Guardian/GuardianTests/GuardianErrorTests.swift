//
//  GuardianErrorTests.swift
//  GuardianTests
//

import Foundation
import Testing
@testable import Guardian

@Suite("Error mapping")
struct GuardianErrorTests {
    // MARK: Server bodies

    @Test func legacyStringErrorBody() {
        let body = Data(#"{"error":"Invalid settings payload"}"#.utf8)
        #expect(GuardianError.fromResponse(status: 400, body: body)
                == .server(status: 400, code: nil, message: "Invalid settings payload"))
    }

    @Test func legacyBodyWithExtraFields() {
        let body = Data(#"{"ok":false,"error":"Host IP is required"}"#.utf8)
        #expect(GuardianError.fromResponse(status: 400, body: body)
                == .server(status: 400, code: nil, message: "Host IP is required"))
    }

    @Test func envelopeErrorBody() {
        let body = Data(#"{"error":{"code":"pairing_required","message":"Pair this device to use controls"}}"#.utf8)
        #expect(GuardianError.fromResponse(status: 401, body: body)
                == .server(status: 401, code: "pairing_required", message: "Pair this device to use controls"))
    }

    @Test func envelopeWithOnlyCodeUsesCodeAsMessage() {
        let body = Data(#"{"error":{"code":"rate_limited"}}"#.utf8)
        #expect(GuardianError.fromResponse(status: 429, body: body)
                == .server(status: 429, code: "rate_limited", message: "rate_limited"))
    }

    @Test func nonJSONBodyFallsBackToStatusText() {
        let body = Data("<html>Bad Gateway</html>".utf8)
        guard case let .server(status, code, message) = GuardianError.fromResponse(status: 502, body: body) else {
            Issue.record("expected .server")
            return
        }
        #expect(status == 502)
        #expect(code == nil)
        #expect(!message.isEmpty)
    }

    @Test func notFoundWithoutGuardianBodyIsNotGuardian() {
        #expect(GuardianError.fromResponse(status: 404, body: Data("Cannot GET /api/status".utf8)) == .notGuardian)
    }

    @Test func notFoundWithGuardianBodyKeepsMessage() {
        let body = Data(#"{"error":"Not found"}"#.utf8)
        #expect(GuardianError.fromResponse(status: 404, body: body) == .server(status: 404, code: nil, message: "Not found"))
    }

    @Test func emptyBody() {
        guard case .server(500, nil, _) = GuardianError.fromResponse(status: 500, body: Data()) else {
            Issue.record("expected .server(500)")
            return
        }
    }

    // MARK: Transport errors

    @Test(arguments: [
        (URLError.Code.cannotConnectToHost, GuardianError.connectionRefused),
        (.timedOut, .unreachable),
        (.notConnectedToInternet, .unreachable),
        (.cannotFindHost, .unreachable),
        (.networkConnectionLost, .unreachable),
        (.appTransportSecurityRequiresSecureConnection, .insecureConnectionBlocked),
        (.badServerResponse, .notGuardian),
        (.cannotParseResponse, .notGuardian),
        (.unsupportedURL, .invalidURL),
        (.cancelled, .cancelled),
    ])
    func urlErrors(code: URLError.Code, expected: GuardianError) {
        #expect(GuardianError(URLError(code)) == expected)
    }

    @Test func decodingErrorMeansNotGuardian() {
        let error = Result { try JSONDecoder().decode(ServerIdentity.self, from: Data("{}".utf8)) }
        guard case let .failure(failure) = error else {
            Issue.record("expected failure")
            return
        }
        #expect(GuardianError(failure) == .notGuardian)
    }

    @Test func everyCaseHasCopy() {
        let all: [GuardianError] = [
            .invalidURL, .unreachable, .connectionRefused, .notGuardian, .insecureConnectionBlocked,
            .stalled, .server(status: 500, code: nil, message: "Boom"), .transport("x"), .cancelled,
        ]
        for error in all {
            #expect(!error.title.isEmpty)
            #expect(!error.message.isEmpty)
        }
    }
}

@Suite("ServerIdentity decoding")
struct ServerIdentityTests {
    @Test func decodesAndIgnoresUnknownKeys() throws {
        let json = """
        {
          "host": {
            "hostname": "homelab",
            "os": "Debian GNU/Linux 13 (trixie)",
            "kernel": "6.12.0-amd64",
            "uptimeSeconds": 3287,
            "cpu": { "usagePercent": 5.6 },
            "timestamp": 1797360113609
          },
          "containers": [{ "name": "app" }],
          "sources": { "host": "live", "docker": "synthetic", "router": "live" }
        }
        """
        let identity = try GuardianClient.makeDecoder().decode(ServerIdentity.self, from: Data(json.utf8))
        #expect(identity.hostname == "homelab")
        #expect(identity.os == "Debian GNU/Linux 13 (trixie)")
        #expect(identity.kernel == "6.12.0-amd64")
        #expect(identity.uptimeSeconds == 3287)
        #expect(identity.sources?.host == .live)
        #expect(identity.sources?.docker == .synthetic)
        #expect(identity.isSampleData)
    }

    @Test func toleratesMissingAndMistypedOptionals() throws {
        let json = #"{"host":{"hostname":"h","uptimeSeconds":"soon","os":null},"sources":{"host":"mystery"}}"#
        let identity = try JSONDecoder().decode(ServerIdentity.self, from: Data(json.utf8))
        #expect(identity.hostname == "h")
        #expect(identity.os == nil)
        #expect(identity.uptimeSeconds == nil)
        #expect(identity.sources?.host == .unknown("mystery"))
        #expect(!identity.isSampleData)
    }

    @Test(arguments: [
        (40.0, "40s"), (3287, "54m"), (11_520, "3h 12m"), (878_400, "10d 4h"),
    ])
    func uptimeFormatting(seconds: Double, expected: String) {
        #expect(ServerIdentity.formatUptime(seconds) == expected)
    }
}
