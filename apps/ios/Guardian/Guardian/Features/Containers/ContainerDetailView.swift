//
//  ContainerDetailView.swift
//  Guardian
//
//  One container: state, Core's issues, live resource use (CPU as a share of
//  its limit when capped; memory "% of limit" only when the limit is explicit),
//  diagnostics with the healthcheck timeline, network, alerts and actions.
//

import SwiftUI

struct ContainerDetailView: View {
    var name: String

    @Environment(TelemetryStore.self) private var telemetry
    @Environment(ActionCenter.self) private var actions
    @Environment(ServerStore.self) private var servers
    @Environment(\.openURL) private var openURL
    /// The full healthcheck log, which list payloads trim.
    @State private var healthLog: [API.HealthProbe] = []

    private var container: API.ContainerItem? { telemetry.container(named: name) }

    var body: some View {
        Group {
            if let c = container {
                List {
                    header(c)
                    if let issues = c.issues, !issues.isEmpty { issuesSection(issues) }
                    resources(c)
                    diagnostics(c)
                    network(c)
                    services(c)
                    alerts(c)
                    actionsSection(c)
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
                .background(Color.guardian.background.ignoresSafeArea())
                .staleWhenDisconnected(telemetry.connection)
                .containerActions(c)
                .task(id: c.id) { await loadHealthLog(c.id) }
            } else {
                ContentUnavailableView("Container not found", systemImage: "shippingbox", description: Text("\(name) is no longer reported by Docker."))
            }
        }
        .navigationTitle(container?.title ?? name)
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Sections

    private func header(_ c: API.ContainerItem) -> some View {
        Section {
            HStack(spacing: Spacing.m) {
                ContainerIcon(container: c, size: 52)
                VStack(alignment: .leading, spacing: 4) {
                    Text(c.title).font(.title3.weight(.semibold))
                    Text(c.image).technicalStyle().lineLimit(2)
                    HStack(spacing: 6) {
                        SeverityCapsule(c.state.rawValue.capitalized, severity: c.state == .running ? .ok : (c.needsAttention ? c.tone : .neutral))
                        if c.health != .noValue {
                            SeverityCapsule(c.health.rawValue.capitalized, severity: c.health == .healthy ? .ok : c.health == .unhealthy ? .crit : .neutral, systemImage: "heart.text.square")
                        }
                    }
                }
            }
            .padding(.vertical, 4)
            Text(c.status).font(.footnote).foregroundStyle(.guardian.mutedForeground)
        }
    }

    private func issuesSection(_ issues: [API.ContainerIssue]) -> some View {
        Section("Needs attention") {
            ForEach(Array(issues.enumerated()), id: \.offset) { _, issue in
                VStack(alignment: .leading, spacing: 2) {
                    Label(issue.label, systemImage: issue.severity.tone.symbol)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(issue.severity.tone.color)
                    Text(issue.detail).font(.footnote).foregroundStyle(.guardian.mutedForeground)
                }
            }
        }
    }

    @ViewBuilder
    private func resources(_ c: API.ContainerItem) -> some View {
        if c.state == .running {
            Section("Resources") {
                if let cpu = c.cpuPercent {
                    if let ofLimit = c.cpuPercentOfLimit, let cores = c.cpuLimitCores {
                        gauge("CPU", "\(Format.percent(ofLimit))% of \(cores.formatted()) core cap", ofLimit, Severity.of(ofLimit, warn: 80, crit: 95))
                    } else {
                        gauge("CPU", "\(Format.percent(cpu))% (100% = one core)", min(cpu, 100), Severity.of(cpu, warn: 80, crit: 95))
                    }
                }
                if let mem = c.memoryBytes {
                    if c.memoryLimitIsExplicit == true, let limit = c.memoryLimitBytes, limit > 0 {
                        let share = mem / limit * 100
                        gauge("Memory", "\(Format.bytes(mem)) of \(Format.bytes(limit)) limit (\(Format.percent(share))%)", share, Severity.of(share, warn: 80, crit: 90))
                    } else {
                        LabeledContent("Memory", value: Format.bytes(mem))
                    }
                }
                if c.networkRxBytesPerSec != nil || c.networkTxBytesPerSec != nil {
                    LabeledContent("Network") {
                        Text("↓ \(Format.rate(c.networkRxBytesPerSec))  ↑ \(Format.rate(c.networkTxBytesPerSec))")
                            .foregroundStyle(.guardian.io).monospacedDigit()
                    }
                }
                if c.blockReadBytesPerSec != nil || c.blockWriteBytesPerSec != nil {
                    LabeledContent("Disk") {
                        Text("R \(Format.rate(c.blockReadBytesPerSec))  W \(Format.rate(c.blockWriteBytesPerSec))")
                            .foregroundStyle(.guardian.io).monospacedDigit()
                    }
                }
            }
        }
    }

    private func gauge(_ title: String, _ detail: String, _ percent: Double, _ severity: Severity) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Text(detail).font(.footnote.monospacedDigit()).foregroundStyle(.guardian.mutedForeground)
            }
            ProgressView(value: min(max(percent, 0), 100), total: 100)
                .tint(severity == .ok ? .guardian.viz1 : severity.color)
        }
        .accessibilityElement(children: .combine)
    }

    private func diagnostics(_ c: API.ContainerItem) -> some View {
        Section("Diagnostics") {
            if let restarts = c.restartCount { LabeledContent("Restarts", value: "\(Int(restarts))") }
            if let code = c.exitCode, c.state != .running { LabeledContent("Exit code", value: "\(Int(code))") }
            if c.oomKilled == true {
                Label("Killed for exceeding its memory limit", systemImage: "memorychip").foregroundStyle(.guardian.crit)
            }
            if let error = c.stateError, !error.isEmpty {
                Text(error).font(.footnote).foregroundStyle(.guardian.crit)
            }
            if let started = Format.date(ms: c.startedAt), c.state == .running {
                LabeledContent("Up since", value: started.formatted(date: .abbreviated, time: .shortened))
            }
            let probes = healthLog.isEmpty ? (c.lastHealthCheck.map { [API.HealthProbe(exitCode: $0.exitCode, output: $0.output, start: $0.start)] } ?? []) : healthLog
            if !probes.isEmpty {
                DisclosureGroup("Healthcheck (\(probes.count))") {
                    ForEach(Array(probes.suffix(5).reversed().enumerated()), id: \.offset) { _, probe in
                        HStack(alignment: .top, spacing: Spacing.s) {
                            Image(systemName: probe.exitCode == 0 ? Severity.ok.symbol : Severity.crit.symbol)
                                .foregroundStyle(probe.exitCode == 0 ? .guardian.ok : .guardian.crit)
                            VStack(alignment: .leading, spacing: 2) {
                                if let date = Format.date(ms: probe.start) {
                                    Text(date.formatted(date: .omitted, time: .standard)).font(.caption.monospacedDigit())
                                }
                                Text(probe.output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "exit \(Int(probe.exitCode))" : probe.output)
                                    .technicalStyle()
                                    .lineLimit(4)
                            }
                        }
                    }
                }
            }
        }
    }

    private func network(_ c: API.ContainerItem) -> some View {
        Section("Network") {
            if let mode = c.networkMode { LabeledContent("Mode", value: c.networkParent.map { "\(mode) → \($0)" } ?? mode) }
            ForEach(Array(c.ports.enumerated()), id: \.offset) { _, port in
                LabeledContent(port.publicPort.map { "\(Int($0)) → \(Int(port.privatePort))" } ?? "\(Int(port.privatePort))", value: port.type)
                    .font(.technicalBody)
            }
            if let url = c.launchURL(serverHost: servers.profile?.baseURL.host()) {
                Button { openURL(url) } label: { Label(url.absoluteString, systemImage: "safari") }
            }
        }
    }

    @ViewBuilder
    private func services(_ c: API.ContainerItem) -> some View {
        let signals = telemetry.logSignals.filter { $0.containerName == c.name }
        let health = telemetry.serviceHealth.filter { $0.name.lowercased() == c.name.lowercased() || c.name.lowercased().contains($0.service) }
        if !signals.isEmpty || health.contains(where: { !$0.issues.isEmpty || $0.unreachable != nil }) {
            Section("Service health") {
                ForEach(signals, id: \.containerName) { s in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(Format.percent(s.errorsPerMin, digits: 0)) error lines/min").font(.subheadline.weight(.medium))
                        if let sample = s.sample { Text(sample).technicalStyle().lineLimit(3) }
                    }
                }
                ForEach(health, id: \.name) { report in
                    if let unreachable = report.unreachable {
                        Label("\(report.service) API unreachable: \(unreachable)", systemImage: "network.slash").font(.footnote)
                    }
                    ForEach(Array(report.issues.enumerated()), id: \.offset) { _, issue in
                        Label(issue.message, systemImage: issue.type == .error ? Severity.crit.symbol : Severity.warn.symbol)
                            .font(.footnote)
                            .foregroundStyle(issue.type == .error ? .guardian.crit : .guardian.warn)
                    }
                }
            }
        }
    }

    private func alerts(_ c: API.ContainerItem) -> some View {
        Section {
            Picker("Alerts", selection: Binding(get: { AlertMode(c.alerts) }, set: { setAlerts($0, c) })) {
                ForEach(AlertMode.allCases) { Text($0.label).tag($0) }
            }
            .disabled(c.alerts?.reason == .label || c.alerts?.reason == .ephemeral)
        } header: {
            Text("Alerts")
        } footer: {
            Text(alertFooter(c.alerts))
        }
    }

    private func actionsSection(_ c: API.ContainerItem) -> some View {
        Section {
            NavigationLink(value: ContainerRoute.logs(id: c.id, name: c.title)) {
                Label("Logs", systemImage: "text.alignleft")
            }
        } footer: {
            Text("Long-press anywhere above for restart, stop, update and pin.")
        }
    }

    // MARK: Alerts

    enum AlertMode: String, CaseIterable, Identifiable {
        case on, snooze, off
        var id: String { rawValue }
        var label: String {
            switch self {
            case .on: "On"
            case .snooze: "Muted for 24 h"
            case .off: "Off"
            }
        }

        init(_ state: API.ContainerAlertState?) {
            switch state?.reason {
            case .override: self = .off
            case .snooze: self = .snooze
            default: self = .on
            }
        }
    }

    private func alertFooter(_ state: API.ContainerAlertState?) -> String {
        switch state?.reason {
        case .label: "Silenced by the guardian.alerts=off label on the container."
        case .ephemeral: "Silenced because its Compose project matches an ephemeral pattern."
        case .snooze:
            "Muted until \(Format.date(ms: state?.until)?.formatted(date: .abbreviated, time: .shortened) ?? "later"). Problems stay listed but never notify."
        default: "Muted or off: problems stay on the dashboard but never send a Telegram or WhatsApp alert."
        }
    }

    private func setAlerts(_ mode: AlertMode, _ c: API.ContainerItem) {
        let name = c.name
        let patch: API.ContainerOverrideUpdate = switch mode {
        // 0 ends a running snooze (an absent field would keep it).
        case .on: API.ContainerOverrideUpdate(alertsOff: false, mutedUntil: 0)
        case .off: API.ContainerOverrideUpdate(alertsOff: true, mutedUntil: 0)
        case .snooze: API.ContainerOverrideUpdate(alertsOff: false, mutedUntil: Date().addingTimeInterval(24 * 3600).timeIntervalSince1970 * 1000)
        }
        Task {
            await actions.run("Change alerts", success: { (_: API.UserConfigStore) in "Alerts \(mode.label.lowercased()) for \(name)" }) {
                try await $0.updateOverride(name: name, patch)
            }
        }
    }

    private func loadHealthLog(_ id: String) async {
        guard let client = servers.client() else { return }
        healthLog = (try? await client.container(id: id))?.healthLog ?? []
    }
}
