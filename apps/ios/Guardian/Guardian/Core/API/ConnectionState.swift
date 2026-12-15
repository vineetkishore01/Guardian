//
//  ConnectionState.swift
//  Guardian
//

import Foundation

/// The state of the live connection to the Guardian server.
nonisolated enum ConnectionState: Equatable, Sendable {
    /// Opening the first connection.
    case connecting
    /// Frames are arriving.
    case live
    /// The connection dropped and is being re-established. `since` is when
    /// the outage started, so the UI can say "last data 2 min ago".
    case reconnecting(since: Date)
    /// Repeated attempts failed; still retrying in the background.
    case offline(GuardianError)

    var isLive: Bool { self == .live }

    var label: String {
        switch self {
        case .connecting: "Connecting"
        case .live: "Live"
        case .reconnecting: "Reconnecting"
        case .offline: "Offline"
        }
    }
}
