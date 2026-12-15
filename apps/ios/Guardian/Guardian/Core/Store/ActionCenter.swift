//
//  ActionCenter.swift
//  Guardian
//
//  Every control action goes through here, so the cross-cutting rules live in
//  one place:
//  - destructive actions (stop, update, prune all, power) pass a Face ID gate
//    first, unless turned off in Settings;
//  - a 401 means this phone is not paired: the "Unlock controls" sheet opens,
//    and the action is retried once pairing succeeds;
//  - success and failure end in a haptic and a short toast.
//
//  The server re-broadcasts after each action, so results arrive on the stream.
//

import Foundation
import LocalAuthentication
import Observation
import UIKit

@Observable
@MainActor
final class ActionCenter {
    nonisolated struct Toast: Equatable, Identifiable, Sendable {
        let id = UUID()
        var message: String
        var isError: Bool
    }

    static let biometricsKey = "guardian.requireBiometrics"

    private(set) var toast: Toast?
    /// Set when an action needs pairing; RootView presents the unlock sheet.
    var unlockRequest: UnlockRequest?
    /// Names of containers with an action in flight, for row spinners.
    private(set) var busy: Set<String> = []

    nonisolated struct UnlockRequest: Identifiable, Sendable {
        let id = UUID()
        /// Shown in the sheet: what the user was trying to do.
        var reason: String
    }

    private let servers: ServerStore
    private var pendingRetry: (@MainActor () async -> Void)?
    private var toastTask: Task<Void, Never>?

    init(servers: ServerStore) {
        self.servers = servers
    }

    var requiresBiometrics: Bool {
        UserDefaults.standard.object(forKey: Self.biometricsKey) as? Bool ?? true
    }

    // MARK: Running actions

    /// Runs `work` against the active server. Returns its result, or nil when
    /// it failed, was cancelled, or is waiting for pairing (it then retries).
    @discardableResult
    func run<T: Sendable>(
        _ label: String,
        subject: String? = nil,
        destructive: Bool = false,
        success: ((T) -> String?)? = nil,
        _ work: @escaping @Sendable (GuardianClient) async throws -> T
    ) async -> T? {
        guard let client = servers.client() else { return nil }
        if destructive, requiresBiometrics, !(await authenticate(reason: label)) { return nil }

        if let subject { busy.insert(subject) }
        defer { if let subject { busy.remove(subject) } }

        do {
            let result = try await work(client)
            Haptics.success()
            if let message = success?(result) { show(message, isError: false) }
            return result
        } catch {
            let mapped = GuardianError(error)
            if mapped.isUnauthorized {
                // The token is missing or was revoked on the server.
                servers.forgetToken()
                pendingRetry = { [weak self] in
                    _ = await self?.run(label, subject: subject, destructive: false, success: success, work)
                }
                unlockRequest = UnlockRequest(reason: label)
                return nil
            }
            if mapped != .cancelled {
                Haptics.error()
                show("\(label) failed: \(mapped.message)", isError: true)
            }
            return nil
        }
    }

    /// Called by the unlock sheet once pairing succeeded or was dismissed.
    func finishUnlock(paired: Bool) {
        unlockRequest = nil
        let retry = pendingRetry
        pendingRetry = nil
        if paired, let retry { Task { await retry() } }
    }

    // MARK: Feedback

    func show(_ message: String, isError: Bool) {
        toast = Toast(message: message, isError: isError)
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(isError ? 5 : 3))
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }

    func dismissToast() {
        toastTask?.cancel()
        toast = nil
    }

    // MARK: Face ID

    /// Face ID / Touch ID, falling back to the passcode. True when no
    /// authentication is available at all (simulator without enrolment).
    func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else { return true }
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch {
            return false
        }
    }
}

/// Haptics per the design system: success, warning, error, selection, rigid impact.
@MainActor
enum Haptics {
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func warning() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
    static func error() { UINotificationFeedbackGenerator().notificationOccurred(.error) }
    static func selection() { UISelectionFeedbackGenerator().selectionChanged() }
    static func rigid() { UIImpactFeedbackGenerator(style: .rigid).impactOccurred() }
}
