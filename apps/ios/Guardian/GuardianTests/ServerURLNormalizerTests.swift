//
//  ServerURLNormalizerTests.swift
//  GuardianTests
//

import Foundation
import Testing
@testable import Guardian

@Suite("ServerURLNormalizer")
struct ServerURLNormalizerTests {
    @Test(arguments: [
        ("192.168.1.10:3001", "http://192.168.1.10:3001"),
        ("192.168.1.10", "http://192.168.1.10"),
        ("  192.168.1.10:3001  ", "http://192.168.1.10:3001"),
        ("192.168.1.10:3001/", "http://192.168.1.10:3001"),
        ("http://192.168.1.10:3001", "http://192.168.1.10:3001"),
        ("https://guardian.local", "https://guardian.local"),
        ("HTTP://Guardian.LOCAL:3001/", "http://guardian.local:3001"),
        ("guardian.local:3001", "http://guardian.local:3001"),
        ("localhost:3001", "http://localhost:3001"),
        ("nas.local/guardian/", "http://nas.local/guardian"),
        ("http://192.168.1.10:3001/?x=1#top", "http://192.168.1.10:3001"),
        ("[fe80::1]:3001", "http://[fe80::1]:3001"),
        ("http://user:pass@192.168.1.10:3001", "http://192.168.1.10:3001"),
    ])
    func normalizes(input: String, expected: String) {
        #expect(ServerURLNormalizer.normalize(input)?.absoluteString == expected)
    }

    @Test(arguments: [
        "",
        "   ",
        "http://",
        "ftp://192.168.1.10",
        "192.168.1.10:99999",
        "192.168.1.10:0",
        "192.168 .1.10",
        "://192.168.1.10",
    ])
    func rejects(input: String) {
        #expect(ServerURLNormalizer.normalize(input) == nil)
    }

    @Test func normalizedURLBuildsAPIPaths() throws {
        let base = try #require(ServerURLNormalizer.normalize("192.168.1.10:3001/"))
        #expect(base.appending(path: "api/live").absoluteString == "http://192.168.1.10:3001/api/live")
    }
}
