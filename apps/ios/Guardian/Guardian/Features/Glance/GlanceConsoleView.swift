//
//  GlanceConsoleView.swift
//  Guardian
//
//  Temporary Glance screen for M0/M1: a connection console that proves the
//  live stream end to end. The real Glance (verdict, KPIs) lands in M2.
//

import SwiftUI

struct GlanceConsoleView: View {
    @Environment(TelemetryStore.self) private var store

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.m) {
                    identityHeader
                    connectionCard
                    streamCard
                }
                .padding(.horizontal, Spacing.m)
                .padding(.bottom, Spacing.l)
                .opacity(store.connection.isLive || store.identity == nil ? 1 : 0.6)
                .saturation(store.connection.isLive || store.identity == nil ? 1 : 0)
                .animation(.easeInOut(duration: 0.3), value: store.connection.isLive)
            }
            .refreshable { await store.refresh() }
            .background(Color.guardian.background.ignoresSafeArea())
            .navigationTitle(store.identity?.hostname ?? store.profile?.name ?? "Guardian")
        }
    }

    private var identityHeader: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                if let identity = store.identity {
                    Text([identity.os, identity.uptimeText.map { "up \($0)" }].compactMap { $0 }.joined(separator: " · "))
                        .font(.subheadline)
                        .foregroundStyle(.guardian.mutedForeground)
                    if let kernel = identity.kernel {
                        Text(kernel).technicalStyle()
                    }
                } else {
                    Text("Waiting for the first frame…")
                        .font(.subheadline)
                        .foregroundStyle(.guardian.mutedForeground)
                }
            }
            Spacer()
            if store.identity?.isSampleData == true {
                SeverityCapsule("Sample data", severity: .neutral, systemImage: "flask")
            }
        }
    }

    private var connectionCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.m) {
                SectionLabel("Connection", systemImage: "antenna.radiowaves.left.and.right")
                HStack(spacing: Spacing.s) {
                    StatusDot(severity: severity, pulse: store.framesReceived, size: 12)
                    Text(store.connection.label)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.guardian.foreground)
                    Spacer()
                    syncedLabel
                }
                if let detail = connectionDetail {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(.guardian.mutedForeground)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let url = store.profile?.baseURL {
                    Text(url.absoluteString).technicalStyle()
                }
            }
        }
    }

    private var streamCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.m) {
                SectionLabel("Live stream", systemImage: "waveform.path.ecg")
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Frames").font(.caption).foregroundStyle(.guardian.mutedForeground)
                        Readout(value: store.framesReceived.formatted(), unit: nil, size: .compact)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Last frame").font(.caption).foregroundStyle(.guardian.mutedForeground)
                        Readout(value: frameSize.value, unit: frameSize.unit, size: .compact)
                    }
                }
            }
        }
    }

    private var syncedLabel: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(syncedText(now: context.date))
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.guardian.mutedForeground)
                .contentTransition(.numericText())
        }
    }

    // MARK: Derived

    private var severity: Severity {
        switch store.connection {
        case .live: .ok
        case .connecting: .neutral
        case .reconnecting: .warn
        case .offline: .crit
        }
    }

    private var connectionDetail: String? {
        switch store.connection {
        case .connecting:
            "Opening the live stream."
        case .live:
            nil
        case .reconnecting(let since):
            "Connection lost \(since.formatted(.relative(presentation: .named))). Retrying."
        case .offline(let error):
            "\(error.title). \(error.message)"
        }
    }

    private func syncedText(now: Date) -> String {
        guard let last = store.lastSyncAt else { return "never synced" }
        let seconds = max(0, Int(now.timeIntervalSince(last)))
        if seconds < 60 { return "synced \(seconds)s ago" }
        if seconds < 3600 { return "synced \(seconds / 60)m ago" }
        return "synced \(seconds / 3600)h ago"
    }

    private var frameSize: (value: String, unit: String?) {
        guard let bytes = store.lastFrameBytes else { return ("–", nil) }
        let formatted = Int64(bytes).formatted(.byteCount(style: .file))
        let parts = formatted.split(separator: " ", maxSplits: 1)
        return parts.count == 2 ? (String(parts[0]), String(parts[1])) : (formatted, nil)
    }
}

#Preview("Glance console · Live") {
    GlanceConsoleView()
        .environment(TelemetryStore.preview())
        .preferredColorScheme(.dark)
}

#Preview("Glance console · Reconnecting, light") {
    GlanceConsoleView()
        .environment(TelemetryStore.preview(connection: .reconnecting(since: Date().addingTimeInterval(-90))))
        .preferredColorScheme(.light)
}
