//
//  LiveTopics.swift
//  Guardian
//
//  The topics of `GET /api/v1/live` and their decoded payloads.
//

import Foundation

nonisolated enum LiveTopic: String, CaseIterable, Sendable, Hashable, Comparable {
    case summary, problems, containers, host, storage, network, routers

    static func < (lhs: LiveTopic, rhs: LiveTopic) -> Bool {
        allCases.firstIndex(of: lhs)! < allCases.firstIndex(of: rhs)!
    }
}

/// `containers` is a snapshot on connect, then diffs chained by `baseSeq`.
/// Not a named schema in the contract (it is an inline union), so declared here.
nonisolated enum LiveContainers: Decodable, Sendable {
    case snapshot(API.LiveContainersSnapshot)
    case diff(API.LiveContainersDiff)

    private enum CodingKeys: String, CodingKey { case kind }

    init(from decoder: any Decoder) throws {
        let kind = try decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .kind)
        switch kind {
        case "snapshot": self = .snapshot(try API.LiveContainersSnapshot(from: decoder))
        case "diff": self = .diff(try API.LiveContainersDiff(from: decoder))
        default:
            throw DecodingError.dataCorrupted(.init(codingPath: [CodingKeys.kind], debugDescription: "Unknown containers kind \(kind)"))
        }
    }
}

/// One decoded topic event.
nonisolated enum LivePayload: Sendable {
    case summary(API.LiveSummary)
    case problems(API.LiveProblems)
    case containers(LiveContainers)
    case host(API.LiveHost)
    case storage(API.LiveStorage)
    case network(API.LiveNetwork)
    case routers(API.LiveRouters)

    /// Decodes an event by name. Unknown topics (a newer server) return nil.
    static func decode(name: String, data: Data) throws -> LivePayload? {
        let decoder = JSONDecoder()
        switch LiveTopic(rawValue: name) {
        case .summary: return .summary(try decoder.decode(API.LiveSummary.self, from: data))
        case .problems: return .problems(try decoder.decode(API.LiveProblems.self, from: data))
        case .containers: return .containers(try decoder.decode(LiveContainers.self, from: data))
        case .host: return .host(try decoder.decode(API.LiveHost.self, from: data))
        case .storage: return .storage(try decoder.decode(API.LiveStorage.self, from: data))
        case .network: return .network(try decoder.decode(API.LiveNetwork.self, from: data))
        case .routers: return .routers(try decoder.decode(API.LiveRouters.self, from: data))
        case nil: return nil
        }
    }
}
