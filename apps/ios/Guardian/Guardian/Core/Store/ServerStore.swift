//
//  ServerStore.swift
//  Guardian
//
//  Persists the server profile (UserDefaults, as JSON) and owns the Keychain
//  slot for the paired-device token that control actions will need in
//  Phase 2. Pairing itself is not built yet.
//

import Foundation
import Observation
import Security

@Observable
@MainActor
final class ServerStore {
    static let profileKey = "guardian.serverProfile"

    private let defaults: UserDefaults

    /// The active server, or `nil` before onboarding.
    private(set) var profile: ServerProfile?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // Stored as a JSON string so it can also be seeded with a launch
        // argument: `-guardian.serverProfile '{"name":"…","baseURL":"…"}'`.
        if let json = defaults.string(forKey: Self.profileKey),
           let profile = try? JSONDecoder().decode(ServerProfile.self, from: Data(json.utf8)) {
            self.profile = profile
        }
    }

    func save(_ profile: ServerProfile) {
        self.profile = profile
        if let data = try? JSONEncoder().encode(profile) {
            defaults.set(String(decoding: data, as: UTF8.self), forKey: Self.profileKey)
        }
    }

    func reset() {
        profile = nil
        defaults.removeObject(forKey: Self.profileKey)
        DeviceToken.delete()
    }
}

/// Keychain slot for the paired-device token (Phase 2). Stored "after first
/// unlock" so a future widget extension can read it in the background.
nonisolated enum DeviceToken {
    private static let service = "app.guardian.device-token"
    private static let account = "default"

    private static var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    static func read() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data
        else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func save(_ token: String) -> Bool {
        delete()
        var query = baseQuery
        query[kSecValueData as String] = Data(token.utf8)
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    static func delete() {
        SecItemDelete(baseQuery as CFDictionary)
    }

    /// The header value for control requests, once a device is paired.
    static func authorizationHeader() -> String? {
        read().map { "Bearer \($0)" }
    }
}
