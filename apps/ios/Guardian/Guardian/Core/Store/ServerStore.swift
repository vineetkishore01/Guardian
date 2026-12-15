//
//  ServerStore.swift
//  Guardian
//
//  Persists the server profile and owns the Keychain slot for each server's
//  paired-device token. Viewing never needs a token; control actions do.
//
//  The profile is mirrored into the App Group so the widget knows which server
//  to ask for `/api/v1/summary` (an open read, so the widget needs no token).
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
    /// Whether this phone holds a device token for the active server.
    private(set) var isPaired = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // Stored as a JSON string so it can also be seeded with a launch
        // argument: `-guardian.serverProfile '{"name":"…","baseURL":"…"}'`.
        if let json = defaults.string(forKey: Self.profileKey),
           let profile = try? JSONDecoder().decode(ServerProfile.self, from: Data(json.utf8)) {
            self.profile = profile
            isPaired = DeviceToken.read(for: profile.tokenKey) != nil
            SharedContainer.saveProfile(profile)
        }
    }

    func save(_ profile: ServerProfile) {
        self.profile = profile
        if let data = try? JSONEncoder().encode(profile) {
            defaults.set(String(decoding: data, as: UTF8.self), forKey: Self.profileKey)
        }
        isPaired = DeviceToken.read(for: profile.tokenKey) != nil
        SharedContainer.saveProfile(profile)
    }

    /// Stores the token returned by `POST /pair` for the active server.
    func storeToken(_ token: String) {
        guard let profile else { return }
        isPaired = DeviceToken.save(token, for: profile.tokenKey)
    }

    /// Forgets this phone's token (after the device was revoked, or on request).
    func forgetToken() {
        guard let profile else { return }
        DeviceToken.delete(for: profile.tokenKey)
        isPaired = false
    }

    /// The `Authorization` header for the active server, read on demand so a
    /// token stored mid-session is used immediately.
    nonisolated static func authorization(for profile: ServerProfile) -> AuthorizationProvider {
        { DeviceToken.read(for: profile.tokenKey).map { "Bearer \($0)" } }
    }

    func client(session: URLSession = GuardianClient.defaultSession) -> GuardianClient? {
        guard let profile else { return nil }
        return GuardianClient(baseURL: profile.baseURL, session: session, authorization: Self.authorization(for: profile))
    }

    func reset() {
        if let profile { DeviceToken.delete(for: profile.tokenKey) }
        profile = nil
        isPaired = false
        defaults.removeObject(forKey: Self.profileKey)
        SharedContainer.clear()
    }
}

extension ServerProfile {
    /// Tokens are per Guardian install: the instance id when known, else the URL.
    nonisolated var tokenKey: String { instanceId ?? baseURL.absoluteString }
}

/// Keychain slots for paired-device tokens, one per server. Stored "after
/// first unlock" so background work can read them.
nonisolated enum DeviceToken {
    private static let service = "app.guardian.device-token"

    private static func query(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    static func read(for account: String) -> String? {
        var query = query(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data
        else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func save(_ token: String, for account: String) -> Bool {
        delete(for: account)
        var query = query(account)
        query[kSecValueData as String] = Data(token.utf8)
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    static func delete(for account: String) {
        SecItemDelete(query(account) as CFDictionary)
    }
}
