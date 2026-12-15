//
//  ServerProfile.swift
//  Guardian
//

import Foundation

/// A Guardian server the app talks to. LAN only for now (decision D4).
nonisolated struct ServerProfile: Codable, Equatable, Sendable {
    var name: String
    var baseURL: URL
    /// `Meta.instanceId`: tells two servers apart and keys the device token.
    /// Absent in profiles saved before API v1.
    var instanceId: String?
}

/// Turns what people type into a base URL.
///
/// - `192.168.1.10:3001` becomes `http://192.168.1.10:3001`
/// - scheme and host are lowercased; a trailing slash, query and fragment are dropped
/// - only `http` and `https` are accepted, and a host is required
nonisolated enum ServerURLNormalizer {
    static func normalize(_ input: String) -> URL? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(where: \.isWhitespace) else { return nil }

        if !text.contains("://") {
            text = "http://" + text
        }

        guard var components = URLComponents(string: text),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host, !host.isEmpty
        else { return nil }

        if let port = components.port, !(1...65_535).contains(port) {
            return nil
        }

        components.scheme = scheme
        components.host = host.lowercased()
        components.user = nil
        components.password = nil
        components.query = nil
        components.fragment = nil
        while components.path.hasSuffix("/") {
            components.path.removeLast()
        }
        return components.url
    }
}
