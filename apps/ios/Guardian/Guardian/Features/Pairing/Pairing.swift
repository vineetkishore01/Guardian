//
//  Pairing.swift
//  Guardian
//
//  Pairing a phone with a Guardian server (no login, decision D1/D2):
//  - a paired browser shows a QR code: `guardian://pair?url=<server>&code=<6 digits>`;
//  - the in-app scanner or the system Camera opens that link;
//  - or the code is typed in, read from `docker logs guardian`.
//  The code is exchanged for a 256-bit device token kept in the Keychain.
//

import Foundation
import UIKit

/// A parsed `guardian://pair` link.
nonisolated struct PairingLink: Equatable, Sendable {
    var serverURL: URL
    var code: String?

    /// Accepts `guardian://pair?url=…&code=…`; `code` is optional.
    init?(url: URL) {
        guard url.scheme?.lowercased() == "guardian", url.host?.lowercased() == "pair",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let raw = items.first(where: { $0.name == "url" })?.value,
              let server = ServerURLNormalizer.normalize(raw)
        else { return nil }
        serverURL = server
        let code = items.first(where: { $0.name == "code" })?.value?.filter(\.isNumber)
        self.code = (code?.count == 6) ? code : nil
    }

    init?(string: String) {
        guard let url = URL(string: string.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        self.init(url: url)
    }
}

nonisolated enum Pairer {
    /// The name shown under Settings → Devices on the server.
    /// `UIDevice.model` ("iPhone"/"iPad"): the user-assigned name needs a special entitlement.
    @MainActor static var deviceName: String { "Guardian app on \(UIDevice.current.model)" }

    /// Exchanges `code` for a token on `serverURL`. Throws GuardianError.
    static func pair(serverURL: URL, code: String, name: String) async throws -> String {
        let response = try await GuardianClient(baseURL: serverURL).pair(code: code, name: name)
        guard let token = response.token else { throw GuardianError.notGuardian }
        return token
    }
}
