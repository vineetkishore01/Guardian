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
        let error = Result { try JSONDecoder().decode(API.Meta.self, from: Data("{}".utf8)) }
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
