//
//  ServerIdentity.swift
//  Guardian
//
//  A deliberately tiny view of `/api/status` (and each `/api/live` frame).
//  The full domain models will be generated from the server's OpenAPI
//  contract; until then this decodes only what onboarding and the connection
//  console need, and ignores every other key.
//

import Foundation

nonisolated struct ServerIdentity: Decodable, Equatable, Sendable {
    var hostname: String
    var os: String?
    var kernel: String?
    var uptimeSeconds: Double?
    var sources: Sources?

    /// Where each part of the frame came from. `synthetic` means sample data,
    /// which must never be presented as real.
    nonisolated struct Sources: Decodable, Equatable, Sendable {
        var host: DataSource?
        var docker: DataSource?
    }

    nonisolated enum DataSource: Equatable, Sendable, Decodable {
        case live
        case synthetic
        case unknown(String)

        init(from decoder: any Decoder) throws {
            let raw = try decoder.singleValueContainer().decode(String.self)
            switch raw {
            case "live": self = .live
            case "synthetic": self = .synthetic
            default: self = .unknown(raw)
            }
        }
    }

    var isSampleData: Bool {
        sources?.host == .synthetic || sources?.docker == .synthetic
    }

    init(hostname: String, os: String? = nil, kernel: String? = nil, uptimeSeconds: Double? = nil, sources: Sources? = nil) {
        self.hostname = hostname
        self.os = os
        self.kernel = kernel
        self.uptimeSeconds = uptimeSeconds
        self.sources = sources
    }

    private enum RootKeys: String, CodingKey { case host, sources }
    private enum HostKeys: String, CodingKey { case hostname, os, kernel, uptimeSeconds }

    /// Lenient: only `host.hostname` is required. Everything else that is
    /// missing or of an unexpected type decodes as `nil`.
    init(from decoder: any Decoder) throws {
        let root = try decoder.container(keyedBy: RootKeys.self)
        let host = try root.nestedContainer(keyedBy: HostKeys.self, forKey: .host)
        hostname = try host.decode(String.self, forKey: .hostname)
        os = try? host.decodeIfPresent(String.self, forKey: .os)
        kernel = try? host.decodeIfPresent(String.self, forKey: .kernel)
        uptimeSeconds = try? host.decodeIfPresent(Double.self, forKey: .uptimeSeconds)
        sources = try? root.decodeIfPresent(Sources.self, forKey: .sources)
    }
}

extension ServerIdentity {
    /// "10d 4h", "3h 12m", "54m", "40s".
    nonisolated static func formatUptime(_ seconds: Double) -> String {
        let total = max(0, Int(seconds))
        let days = total / 86_400
        let hours = (total % 86_400) / 3_600
        let minutes = (total % 3_600) / 60
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(minutes)m" }
        if minutes > 0 { return "\(minutes)m" }
        return "\(total)s"
    }

    var uptimeText: String? {
        uptimeSeconds.map(Self.formatUptime)
    }
}

#if DEBUG
extension ServerIdentity {
    static let preview = ServerIdentity(
        hostname: "homelab",
        os: "Debian GNU/Linux 13 (trixie)",
        kernel: "6.12.0-amd64",
        uptimeSeconds: 878_400,
        sources: .init(host: .live, docker: .live)
    )
}
#endif
