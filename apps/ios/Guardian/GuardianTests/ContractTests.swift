//
//  ContractTests.swift
//  GuardianTests
//
//  The generated models against real payloads: every live topic Core emits
//  (PreviewFixture.json, built from the scrubbed serverx capture) must decode,
//  and unknown enum values from a newer server must not break decoding.
//

import Foundation
import Testing
@testable import Guardian

@Suite("Contract decoding")
struct ContractTests {
    @Test func fixtureDecodesEveryTopic() {
        let fixture = PreviewFixture.shared
        #expect(fixture.containers.count == 42)
        #expect(!fixture.summary.glance.verdict.text.isEmpty)
        #expect(fixture.summary.problems.count <= 8)
        #expect(fixture.storage.disks.isEmpty == false)
        #expect(fixture.meta.apiLevel == API.level)
    }

    @Test func topicPayloadsDecodeByName() throws {
        let url = try #require(Bundle.main.url(forResource: "PreviewFixture", withExtension: "json"))
        let json = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        for topic in LiveTopic.allCases {
            let raw = try #require(json[topic.rawValue], "fixture lacks \(topic.rawValue)")
            let data = try JSONSerialization.data(withJSONObject: raw)
            let payload = try LivePayload.decode(name: topic.rawValue, data: data)
            #expect(payload != nil, "\(topic.rawValue) did not decode")
        }
        #expect(try LivePayload.decode(name: "from-the-future", data: Data("{}".utf8)) == nil)
    }

    @Test func unknownEnumValuesDecodeAsUnrecognized() throws {
        let json = #"{"id":"x","severity":"catastrophic","scope":"galaxy","label":"l","detail":"d"}"#
        let problem = try JSONDecoder().decode(API.Problem.self, from: Data(json.utf8))
        #expect(problem.severity == .unrecognized("catastrophic"))
        #expect(problem.scope.rawValue == "galaxy")
        #expect(problem.severity.tone == .neutral)
    }

    @Test func containersUnionDecodesSnapshotAndDiff() throws {
        let diff = #"{"kind":"diff","seq":3,"baseSeq":2,"upserts":[],"removed":["a"]}"#
        guard case .diff(let d) = try JSONDecoder().decode(LiveContainers.self, from: Data(diff.utf8)) else {
            Issue.record("expected a diff")
            return
        }
        #expect(d.baseSeq == 2)
        #expect(d.removed == ["a"])
    }
}

@Suite("Container diffs")
struct ContainerDiffTests {
    private func container(_ id: String, cpu: Double = 0) -> API.ContainerItem {
        var c = PreviewFixture.shared.containers[0]
        c.id = id
        c.name = id
        c.cpuPercent = cpu
        return c
    }

    @Test func upsertsReplaceInPlaceRemovalsDropNewOnesAppend() {
        let current = [container("a"), container("b"), container("c")]
        let diff = API.LiveContainersDiff(baseSeq: 1, kind: "diff", removed: ["b"], seq: 2, upserts: [container("c", cpu: 50), container("d")])
        let result = TelemetryStore.applying(diff, to: current)
        #expect(result.map(\.id) == ["a", "c", "d"])
        #expect(result[1].cpuPercent == 50)
    }

    @Test func emptyDiffChangesNothing() {
        let current = [container("a"), container("b")]
        let diff = API.LiveContainersDiff(baseSeq: 1, kind: "diff", removed: [], seq: 2, upserts: [])
        #expect(TelemetryStore.applying(diff, to: current).map(\.id) == ["a", "b"])
    }
}

@Suite("Pairing links")
struct PairingLinkTests {
    @Test func parsesURLAndCode() throws {
        let link = try #require(PairingLink(string: "guardian://pair?url=http%3A%2F%2F192.168.1.10%3A3000&code=042114"))
        #expect(link.serverURL.absoluteString == "http://192.168.1.10:3000")
        #expect(link.code == "042114")
    }

    @Test func codeIsOptionalAndMustBeSixDigits() throws {
        #expect(try #require(PairingLink(string: "guardian://pair?url=192.168.1.10:3000")).code == nil)
        #expect(try #require(PairingLink(string: "guardian://pair?url=192.168.1.10:3000&code=12")).code == nil)
    }

    @Test(arguments: [
        "https://example.com/pair?url=http://x&code=123456",
        "guardian://other?url=http://192.168.1.10&code=123456",
        "guardian://pair?code=123456",
        "guardian://pair?url=ftp://192.168.1.10&code=123456",
    ])
    func rejectsOtherLinks(_ text: String) {
        #expect(PairingLink(string: text) == nil)
    }
}

@Suite("Formatting")
struct FormatTests {
    static let byteCases: [(Double, String)] = [
        (0, "0 B"), (512, "512 B"), (1536, "1.5 KB"), (10_240, "10 KB"), (1_503_238_554, "1.4 GB"),
    ]
    static let durationCases: [(Double, String)] = [(20, "20s"), (125, "2m"), (11_520, "3h 12m"), (878_400, "10d 4h")]

    @Test(arguments: byteCases)
    func bytes(_ value: Double, _ expected: String) {
        #expect(Format.bytes(value) == expected)
    }

    @Test(arguments: durationCases)
    func durations(_ seconds: Double, _ expected: String) {
        #expect(Format.duration(seconds: seconds) == expected)
    }

    @Test func unauthorizedIsRecognised() {
        #expect(GuardianError.fromResponse(status: 401, body: Data(#"{"error":{"code":"unauthorized","message":"Pair"}}"#.utf8)).isUnauthorized)
        #expect(!GuardianError.unreachable.isUnauthorized)
    }
}
