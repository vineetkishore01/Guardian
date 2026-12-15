//
//  PreviewFixture.swift
//  Guardian
//
//  Every live topic as Core emits it, built from the scrubbed serverx capture
//  (apps/core/scripts/preview-fixture.ts). Drives previews and decoding tests.
//

import Foundation

nonisolated struct PreviewFixture: Decodable, Sendable {
    var meta: API.Meta
    var history: [API.HistoryPoint]
    var summary: API.LiveSummary
    private var problemsTopic: API.LiveProblems
    private var containersTopic: API.LiveContainersSnapshot
    var host: API.LiveHost
    var storage: API.LiveStorage
    var network: API.LiveNetwork
    var routers: API.LiveRouters

    var problems: [API.Problem] { problemsTopic.problems }
    var containers: [API.ContainerItem] { containersTopic.containers }

    private enum CodingKeys: String, CodingKey {
        case meta, history, summary, host, storage, network, routers
        case problemsTopic = "problems"
        case containersTopic = "containers"
    }

    static let shared: PreviewFixture = {
        guard let url = Bundle.main.url(forResource: "PreviewFixture", withExtension: "json") else {
            fatalError("PreviewFixture.json is missing from the bundle")
        }
        do {
            return try JSONDecoder().decode(PreviewFixture.self, from: Data(contentsOf: url))
        } catch {
            fatalError("PreviewFixture.json does not decode: \(error)")
        }
    }()
}
