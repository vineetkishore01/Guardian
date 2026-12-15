//
//  SharedContainer.swift
//  Guardian
//
//  What the app and the widget share through the App Group: which server to
//  ask, and the last summary the app saw (the widget's fallback when the
//  server is out of reach, e.g. away from home).
//
//  Compiled into both the app and the widget extension.
//

import Foundation

nonisolated enum SharedContainer {
    /// From Info.plist (`GuardianAppGroup`), so it follows `GUARDIAN_BUNDLE_PREFIX`.
    static let appGroup = Bundle.main.object(forInfoDictionaryKey: "GuardianAppGroup") as? String
        ?? "group.app.guardian.Guardian"

    private static let profileKey = "shared.profile"
    private static let snapshotKey = "shared.snapshot"

    /// The App Group defaults, or standard defaults when the group is not
    /// provisioned (e.g. in previews and unit tests).
    static var defaults: UserDefaults { UserDefaults(suiteName: appGroup) ?? .standard }

    static func saveProfile(_ profile: ServerProfile) {
        if let data = try? JSONEncoder().encode(profile) { defaults.set(data, forKey: profileKey) }
    }

    static func loadProfile() -> ServerProfile? {
        defaults.data(forKey: profileKey).flatMap { try? JSONDecoder().decode(ServerProfile.self, from: $0) }
    }

    static func saveSnapshot(_ snapshot: WidgetSnapshot) {
        if let data = try? JSONEncoder().encode(snapshot) { defaults.set(data, forKey: snapshotKey) }
    }

    static func loadSnapshot() -> WidgetSnapshot? {
        defaults.data(forKey: snapshotKey).flatMap { try? JSONDecoder().decode(WidgetSnapshot.self, from: $0) }
    }

    static func clear() {
        defaults.removeObject(forKey: profileKey)
        defaults.removeObject(forKey: snapshotKey)
    }
}

/// The last summary seen, plus a short CPU series for the medium widget's sparkline.
nonisolated struct WidgetSnapshot: Codable, Sendable, Equatable {
    var summary: API.LiveSummary
    /// Most recent last, at most `maxPoints`.
    var cpuSeries: [Double]
    /// When the summary was received, on this phone's clock.
    var savedAt: Date

    static let maxPoints = 30

    /// Older than this, the widget greys out instead of presenting the numbers as current.
    static let staleAfter: TimeInterval = 30 * 60

    func isStale(now: Date = .now) -> Bool { now.timeIntervalSince(savedAt) > Self.staleAfter }
}
