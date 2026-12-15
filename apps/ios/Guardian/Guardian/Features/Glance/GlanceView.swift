//
//  GlanceView.swift
//  Guardian
//
//  "Is everything OK?" in one second: Core's verdict sentence first, then four
//  hero KPIs, then quiet system rows and housekeeping. Nothing here is derived
//  on the phone; the verdict, fleet, storage, memory split and load severity
//  all arrive in `summary.glance`.
//

import SwiftUI

struct GlanceView: View {
    @Environment(TelemetryStore.self) private var telemetry
    @Environment(ActionCenter.self) private var actions
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showingProblems = false
    @State private var lastCritCount = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.m) {
                    ConnectionBanner()
                    header
                    if let summary = telemetry.summary {
                        Group {
                            VerdictCard(verdict: summary.glance.verdict, problems: telemetry.problems) {
                                showingProblems = true
                            }
                            kpiGrid(summary)
                            SystemRows(summary: summary, host: telemetry.host, history: telemetry.history)
                            Housekeeping(glance: summary.glance)
                        }
                        .staleWhenDisconnected(telemetry.isShowingCachedData ? .connecting : telemetry.connection)
                    } else {
                        loading
                    }
                }
                .padding(.horizontal, Spacing.m)
                .padding(.bottom, Spacing.l)
            }
            .refreshable { await telemetry.refresh() }
            .background(Color.guardian.background.ignoresSafeArea())
            .navigationTitle(telemetry.hostname ?? "Guardian")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { SyncStatus() }
            }
            .navigationDestination(for: API.MetricKey.self) { MetricDetailView(metric: $0) }
            .sheet(isPresented: $showingProblems) {
                ProblemsSheet()
                    .presentationDetents([.medium, .large])
            }
            .onChange(of: critCount) { old, new in
                // A new critical problem while the app is open earns a warning haptic.
                if new > old { Haptics.warning() }
            }
        }
    }

    private var critCount: Int {
        telemetry.problems.filter { $0.severity == .crit && $0.muted != true }.count
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            if let summary = telemetry.summary {
                Text("\(summary.os) · up \(Format.duration(seconds: summary.uptimeSeconds))")
                    .font(.subheadline)
                    .foregroundStyle(.guardian.mutedForeground)
                    .lineLimit(1)
            }
            Spacer()
            if telemetry.isSampleData {
                SeverityCapsule("Sample data", severity: .neutral, systemImage: "flask")
            }
        }
    }

    private var loading: some View {
        VStack(spacing: Spacing.m) {
            ProgressView()
            Text("Waiting for the first frame…")
                .font(.subheadline)
                .foregroundStyle(.guardian.mutedForeground)
        }
        .frame(maxWidth: .infinity, minHeight: 240)
    }

    private func kpiGrid(_ summary: API.LiveSummary) -> some View {
        let columns = typeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        let glance = summary.glance
        return LazyVGrid(columns: columns, spacing: 12) {
            NavigationLink(value: API.MetricKey.cpu) {
                CpuKpi(kpi: summary.kpi, load: glance.load, history: telemetry.history)
            }
            NavigationLink(value: API.MetricKey.ram) {
                MemoryKpi(percent: summary.kpi.memoryPercent, split: glance.memory, swapPercent: summary.kpi.swapPercent)
            }
            NavigationLink(value: API.MetricKey.disk) {
                StorageKpi(storage: glance.storage)
            }
            Button {
                router.showContainers(glance.fleet.flagged > 0 ? .attention : .all)
            } label: {
                FleetKpi(fleet: glance.fleet)
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Verdict

struct VerdictCard: View {
    var verdict: API.Verdict
    var problems: [API.Problem]
    var onOpen: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var tone: Severity {
        switch verdict.level {
        case .ok: .ok
        case .warn: .warn
        case .crit: .crit
        case .sample, .unrecognized: .neutral
        }
    }

    private var active: [API.Problem] { problems.filter { $0.muted != true } }

    var body: some View {
        Button(action: onOpen) {
            Card(fill: tone == .ok ? .guardian.card : tone.softColor) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                        Image(systemName: verdict.level == .sample ? "flask" : tone.symbol)
                            .foregroundStyle(tone.color)
                            .symbolEffect(.bounce, value: reduceMotion ? 0 : active.count)
                        Text(verdict.lead)
                            .font(.headline)
                            .foregroundStyle(tone == .neutral ? .guardian.foreground : tone.color)
                        Spacer(minLength: 0)
                        if !problems.isEmpty {
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.guardian.mutedForeground)
                        }
                    }
                    Text(verdict.body)
                        .font(.body)
                        .foregroundStyle(.guardian.foreground)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                    if !active.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: Spacing.s) {
                                ForEach(active.prefix(8), id: \.id) { problem in
                                    ProblemChip(problem: problem)
                                }
                            }
                        }
                        .scrollClipDisabled()
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(verdict.lead). \(verdict.body)")
        .accessibilityHint(problems.isEmpty ? "" : "Shows all problems")
    }
}

struct ProblemChip: View {
    var problem: API.Problem

    var body: some View {
        Label(problem.label, systemImage: ProblemsSheet.symbol(for: problem))
            .font(.footnote.weight(.medium))
            .foregroundStyle(problem.severity.tone.color)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.guardian.background.opacity(0.5), in: Capsule())
            .overlay(Capsule().strokeBorder(problem.severity.tone.color.opacity(0.35), lineWidth: 0.5))
    }
}

// MARK: - Housekeeping

private struct Housekeeping: View {
    var glance: API.Glance
    @Environment(ActionCenter.self) private var actions
    @Environment(TelemetryStore.self) private var telemetry
    @State private var confirmPrune = false

    var body: some View {
        if glance.pruneWorthwhile || glance.rebootRequired {
            VStack(alignment: .leading, spacing: Spacing.s) {
                SectionLabel("Housekeeping", systemImage: "sparkles")
                Card {
                    VStack(alignment: .leading, spacing: 12) {
                        if glance.rebootRequired {
                            Label("Reboot required: the distro installed an update that needs a restart.", systemImage: "arrow.clockwise.circle")
                                .font(.subheadline)
                                .foregroundStyle(.guardian.foreground)
                        }
                        if glance.pruneWorthwhile {
                            HStack {
                                Label("Unused image layers can be pruned.", systemImage: "trash")
                                    .font(.subheadline)
                                    .foregroundStyle(.guardian.foreground)
                                Spacer()
                                Button("Prune") { confirmPrune = true }
                                    .buttonStyle(.bordered)
                                    .tint(.guardian.brand)
                            }
                        }
                    }
                }
            }
            .confirmationDialog("Remove dangling image layers?", isPresented: $confirmPrune, titleVisibility: .visible) {
                Button("Prune dangling images") {
                    Task {
                        await actions.run("Prune images", success: { (r: API.PruneResponse) in
                            "Reclaimed \(Format.bytes(r.spaceReclaimedBytes))"
                        }) { try await $0.prune(scope: .dangling) }
                    }
                }
            } message: {
                Text("Untagged layers left behind by image updates. Nothing a container uses is removed.")
            }
        }
    }
}

#Preview("Glance") {
    let servers = ServerStore(defaults: UserDefaults(suiteName: "preview.glance")!)
    GlanceView()
        .environment(servers)
        .environment(TelemetryStore.preview())
        .environment(ActionCenter(servers: servers))
        .environment(AppRouter())
        .preferredColorScheme(.dark)
}

#Preview("Glance · Offline, light") {
    let servers = ServerStore(defaults: UserDefaults(suiteName: "preview.glance")!)
    GlanceView()
        .environment(servers)
        .environment(TelemetryStore.preview(connection: .offline(.unreachable)))
        .environment(ActionCenter(servers: servers))
        .environment(AppRouter())
        .preferredColorScheme(.light)
}
