//
//  LiveScreen.swift
//  Guardian
//
//  The chrome every live tab shares:
//  - a connection banner when data is not live. Away from home (LAN only,
//    decision D4) it says so plainly and keeps the last data on screen;
//  - stale data desaturates to 60% so old numbers never pass for live ones;
//  - pull to refresh resubscribes for fresh snapshots.
//

import SwiftUI

struct ConnectionBanner: View {
    @Environment(TelemetryStore.self) private var telemetry

    var body: some View {
        if let content {
            HStack(alignment: .top, spacing: Spacing.s) {
                Image(systemName: content.symbol)
                    .foregroundStyle(content.severity.color)
                VStack(alignment: .leading, spacing: 2) {
                    Text(content.title).font(.subheadline.weight(.semibold))
                    TimelineView(.periodic(from: .now, by: 15)) { context in
                        Text(content.detail(context.date))
                            .font(.footnote)
                            .foregroundStyle(.guardian.mutedForeground)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(content.severity.softColor, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
            .accessibilityElement(children: .combine)
        }
    }

    private struct Content {
        var symbol: String
        var title: String
        var severity: Severity
        var detail: (Date) -> String
    }

    private var content: Content? {
        let last = telemetry.lastSyncAt
        let lastText: (Date) -> String = { now in
            guard let last else { return "No data received yet." }
            return "Showing data from \(last.formatted(date: .omitted, time: .shortened)) (\(Format.synced(since: last, now: now)))."
        }
        switch telemetry.connection {
        case .live:
            return nil
        case .connecting:
            guard telemetry.isShowingCachedData else { return nil }
            return Content(symbol: "clock.arrow.circlepath", title: "Connecting…", severity: .neutral, detail: lastText)
        case .reconnecting:
            return Content(symbol: "arrow.triangle.2.circlepath", title: "Reconnecting…", severity: .warn, detail: lastText)
        case .offline(let error):
            switch error {
            case .unreachable, .connectionRefused, .stalled:
                return Content(
                    symbol: "wifi.slash",
                    title: "Not on your home network",
                    severity: .warn,
                    detail: { now in "Guardian is reachable on your LAN only. \(lastText(now))" }
                )
            default:
                return Content(symbol: Severity.crit.symbol, title: error.title, severity: .crit, detail: { _ in error.message })
            }
        }
    }
}

extension View {
    /// Desaturates and dims content whose data is not live.
    func staleWhenDisconnected(_ connection: ConnectionState) -> some View {
        modifier(StaleModifier(isLive: connection.isLive))
    }
}

private struct StaleModifier: ViewModifier {
    var isLive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(isLive ? 1 : 0.6)
            .saturation(isLive ? 1 : 0)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: isLive)
    }
}

/// Live dot + "synced 3s ago", for toolbars.
struct SyncStatus: View {
    @Environment(TelemetryStore.self) private var telemetry

    var body: some View {
        HStack(spacing: 6) {
            StatusDot(severity: severity, pulse: telemetry.tick, size: 8)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(telemetry.connection.isLive ? Format.synced(since: telemetry.lastSyncAt, now: context.date) : telemetry.connection.label)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.guardian.mutedForeground)
                    .contentTransition(.numericText())
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var severity: Severity {
        switch telemetry.connection {
        case .live: .ok
        case .connecting: .neutral
        case .reconnecting: .warn
        case .offline: .crit
        }
    }
}
