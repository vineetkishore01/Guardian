//
//  NetworkView.swift
//  Guardian
//
//  WAN (public IP masked until revealed), a speed test with a live gauge and
//  history chart, service probes, and the OpenWrt router fleet.
//

import Charts
import SwiftUI

struct NetworkView: View {
    @Environment(TelemetryStore.self) private var telemetry
    @Environment(ActionCenter.self) private var actions

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.m) {
                    ConnectionBanner()
                    if let network = telemetry.network {
                        Group {
                            WanCard(wan: network.wan)
                            SpeedtestCard()
                            ProbesSection(probes: network.probes)
                            if let fleet = telemetry.routers?.routers, !fleet.nodes.isEmpty {
                                RouterFleetSection(fleet: fleet)
                            }
                        }
                        .staleWhenDisconnected(telemetry.connection)
                    } else {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 240)
                    }
                }
                .padding(.horizontal, Spacing.m)
                .padding(.bottom, Spacing.l)
            }
            .refreshable {
                if let probes = await actions.run("Refresh probes", { try await $0.refreshProbes() }) {
                    telemetry.replaceProbes(probes)
                }
                await telemetry.refresh()
            }
            .background(Color.guardian.background.ignoresSafeArea())
            .navigationTitle("Network")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { SyncStatus() } }
            .navigationDestination(for: RouterRoute.self) { RouterDetailView(endpoint: $0.endpoint) }
            .navigationDestination(for: API.MetricKey.self) { MetricDetailView(metric: $0) }
        }
    }
}

// MARK: - WAN

struct WanCard: View {
    var wan: API.WanTelemetry?
    @Environment(ActionCenter.self) private var actions
    @Environment(TelemetryStore.self) private var telemetry
    @State private var revealed = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack {
                SectionLabel("Internet", systemImage: "globe")
                Spacer()
                NavigationLink(value: API.MetricKey.netRx) { Text("History").font(.footnote) }
            }
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(revealed ? (wan?.publicIp ?? "–") : masked(wan?.publicIp))
                                .font(.title3.weight(.semibold).monospaced())
                                .contentTransition(.opacity)
                            Text([wan?.isp, wan?.city, wan?.countryCode].compactMap { $0 }.joined(separator: " · "))
                                .font(.caption)
                                .foregroundStyle(.guardian.mutedForeground)
                        }
                        Spacer()
                        Button { withAnimation { revealed.toggle() } } label: {
                            Image(systemName: revealed ? "eye.slash" : "eye")
                        }
                        .accessibilityLabel(revealed ? "Hide public IP" : "Show public IP")
                        if revealed, let ip = wan?.publicIp {
                            Button { UIPasteboard.general.string = ip } label: { Image(systemName: "doc.on.doc") }
                                .accessibilityLabel("Copy public IP")
                        }
                    }
                    HStack {
                        if let ping = wan?.pingMs { Label("\(Int(ping)) ms", systemImage: "timer").font(.footnote.monospacedDigit()) }
                        if let summary = telemetry.summary {
                            Text("↓ \(Format.rate(summary.kpi.netRxBytesPerSec))  ↑ \(Format.rate(summary.kpi.netTxBytesPerSec))")
                                .font(.footnote.monospacedDigit())
                                .foregroundStyle(.guardian.io)
                        }
                        Spacer()
                        Button("Refresh") {
                            Task {
                                if let r = await actions.run("Refresh WAN", { try await $0.refreshWan() }) { telemetry.replaceWan(r.wan) }
                            }
                        }
                        .font(.footnote)
                    }
                }
            }
        }
    }

    /// 203.0.113.42 → 203.•••.•••.42
    private func masked(_ ip: String?) -> String {
        guard let ip else { return "–" }
        let parts = ip.split(separator: ".")
        guard parts.count == 4 else { return String(repeating: "•", count: 8) }
        return "\(parts[0]).•••.•••.\(parts[3])"
    }
}

// MARK: - Speed test

struct SpeedtestCard: View {
    @Environment(ServerStore.self) private var servers
    @Environment(ActionCenter.self) private var actions
    @State private var history: [API.SpeedtestResult] = []
    @State private var progress: API.SpeedtestProgress?
    @State private var running = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionLabel("Speed test", systemImage: "speedometer")
            Card {
                VStack(spacing: Spacing.m) {
                    SpeedGauge(progress: progress, latest: history.first)
                        .frame(height: 170)
                    Button {
                        Task { await run() }
                    } label: {
                        Text(running ? "Testing…" : "Run speed test").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.guardian.brand)
                    .disabled(running)
                    if history.count > 1 { historyChart.frame(height: 140) }
                }
            }
        }
        .task { await loadHistory() }
    }

    private var historyChart: some View {
        Chart {
            ForEach(history.prefix(30), id: \.id) { r in
                let date = Date(timeIntervalSince1970: r.timestamp / 1000)
                LineMark(x: .value("Time", date), y: .value("Mbps", r.downloadMbps))
                    .foregroundStyle(by: .value("Direction", "Download"))
                LineMark(x: .value("Time", date), y: .value("Mbps", r.uploadMbps))
                    .foregroundStyle(by: .value("Direction", "Upload"))
            }
        }
        .chartForegroundStyleScale(["Download": Color.guardian.viz1, "Upload": Color.guardian.viz2])
        .accessibilityLabel("Speed test history")
    }

    private func loadHistory() async {
        guard let client = servers.client(), let r = try? await client.speedtestHistory() else { return }
        history = r.history
        progress = r.progress
    }

    private func run() async {
        running = true
        defer { running = false; progress = nil }
        // Poll live progress (~400 ms) while the run request is in flight.
        let poller = Task {
            while !Task.isCancelled {
                if let p = try? await servers.client()?.speedtestProgress().progress { progress = p }
                try? await Task.sleep(for: .milliseconds(400))
            }
        }
        defer { poller.cancel() }
        if let result = await actions.run("Speed test", success: { (r: API.SpeedtestRunResponse) in
            "↓ \(Int(r.result.downloadMbps)) Mbps  ↑ \(Int(r.result.uploadMbps)) Mbps"
        }, { try await $0.runSpeedtest() }) {
            history.insert(result.result, at: 0)
        }
    }
}

struct SpeedGauge: View {
    var progress: API.SpeedtestProgress?
    var latest: API.SpeedtestResult?

    var body: some View {
        let mbps = progress?.currentMbps ?? latest?.downloadMbps ?? 0
        let scale = max(100, ((max(latest?.downloadMbps ?? 0, mbps) / 100).rounded(.up)) * 100)
        ZStack {
            Circle()
                .trim(from: 0.15, to: 0.85)
                .stroke(Color.guardian.border, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                .rotationEffect(.degrees(90))
            Circle()
                .trim(from: 0.15, to: 0.15 + 0.7 * min(mbps / scale, 1))
                .stroke(Color.guardian.io, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                .rotationEffect(.degrees(90))
                .animation(.easeOut(duration: 0.3), value: mbps)
            VStack(spacing: 2) {
                Readout(value: Format.percent(mbps, digits: 0), unit: "Mbps", size: .compact)
                Text(phaseText).font(.caption).foregroundStyle(.guardian.mutedForeground)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var phaseText: String {
        guard let progress else {
            guard let latest else { return "No tests yet" }
            return "Last: ↑ \(Int(latest.uploadMbps)) Mbps · \(Int(latest.pingMs)) ms"
        }
        switch progress.phase {
        case .ping: return "Measuring ping"
        case .download: return "Download"
        case .upload: return "Upload"
        case .error: return progress.error ?? "Failed"
        default: return progress.phase.rawValue.capitalized
        }
    }
}

// MARK: - Probes

struct ProbesSection: View {
    var probes: [API.ServiceProbeResult]
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionLabel("Services", systemImage: "network")
            Card(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(Array(probes.enumerated()), id: \.offset) { index, probe in
                        Button {
                            if let url = URL(string: probe.url) { openURL(url) }
                        } label: {
                            HStack(spacing: 10) {
                                StatusDot(severity: tone(probe.status), size: 8)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(probe.name).font(.subheadline).foregroundStyle(.guardian.foreground)
                                    Text(":\(Int(probe.port))\(probe.notes.map { " · \($0)" } ?? "")").technicalStyle().lineLimit(1)
                                }
                                Spacer()
                                Text(probe.status == .down ? "down" : "\(Int(probe.latencyMs)) ms")
                                    .font(.footnote.monospacedDigit())
                                    .foregroundStyle(probe.status == .down ? .guardian.crit : .guardian.mutedForeground)
                            }
                            .padding(.horizontal, Spacing.m)
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(probe.name), \(probe.status.rawValue)")
                        if index < probes.count - 1 { Divider().padding(.leading, Spacing.m) }
                    }
                    if probes.isEmpty {
                        Text("No services probed.").font(.subheadline).foregroundStyle(.guardian.mutedForeground).padding(Spacing.m)
                    }
                }
            }
        }
    }

    /// `unauthorized` is amber, not red: the service answered.
    private func tone(_ status: API.ServiceProbeResult.Status) -> Severity {
        switch status {
        case .up, .redirect: .ok
        case .unauthorized: .warn
        case .down: .crit
        default: .neutral
        }
    }
}

// MARK: - Routers

struct RouterRoute: Hashable { var endpoint: String }

struct RouterFleetSection: View {
    var fleet: API.RouterFleet

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionLabel("Routers · \(Int(fleet.summary.totalClients)) clients", systemImage: "wifi.router")
            ForEach(fleet.nodes, id: \.endpoint) { node in
                NavigationLink(value: RouterRoute(endpoint: node.endpoint)) { RouterCard(node: node) }
                    .buttonStyle(.plain)
            }
        }
    }
}

extension API.RouterTelemetry {
    var tone: Severity {
        switch status {
        case .live: .ok
        case .stale: .warn
        case .offline: .crit
        default: .neutral
        }
    }
}

struct RouterCard: View {
    var node: API.RouterTelemetry

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    StatusDot(severity: node.tone, size: 8)
                    Text(node.label ?? node.data?.system.hostname ?? node.endpoint).font(.headline)
                    Spacer()
                    Text((node.role?.rawValue ?? "router").uppercased()).font(.caption2.weight(.bold)).foregroundStyle(.guardian.mutedForeground)
                }
                if let sys = node.data?.system {
                    HStack {
                        Text("CPU \(Int(sys.cpuUsagePercent))%")
                        Text("Mem \(Int(sys.memory.usedPercent))%")
                        Text("up \(Format.duration(seconds: sys.uptimeSecs))")
                    }
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.guardian.mutedForeground)
                }
                if let multi = node.data?.multiWan {
                    HStack(spacing: 6) {
                        ForEach(multi.interfaces, id: \.name) { wan in
                            SeverityCapsule(wan.label, severity: wan.online ? (wan.name == multi.active ? .ok : .neutral) : .crit)
                        }
                        if multi.failover { SeverityCapsule("Failover", severity: .warn, systemImage: "arrow.triangle.swap") }
                    }
                }
                if let error = node.error, node.status != .live {
                    Text(error).font(.caption).foregroundStyle(.guardian.crit).lineLimit(2)
                }
            }
        }
    }
}

struct RouterDetailView: View {
    var endpoint: String
    @Environment(TelemetryStore.self) private var telemetry

    private var node: API.RouterTelemetry? { telemetry.routers?.routers?.nodes.first { $0.endpoint == endpoint } }

    var body: some View {
        List {
            if let node, let data = node.data {
                Section("System") {
                    LabeledContent("Model", value: data.system.model)
                    LabeledContent("Firmware", value: data.version)
                    LabeledContent("Load", value: data.system.loadAverage.map { $0.formatted(.number.precision(.fractionLength(2))) }.joined(separator: " / "))
                    LabeledContent("Memory", value: "\(Format.bytes(data.system.memory.usedBytes)) of \(Format.bytes(data.system.memory.totalBytes))")
                }
                if let isp = data.ispBandwidth, !isp.isEmpty {
                    Section("ISP usage") {
                        ForEach(isp, id: \.interface) { b in
                            LabeledContent(b.label) {
                                Text("today \(Format.bytes(b.todayRxBytes + b.todayTxBytes)) · month \(Format.bytes(b.monthRxBytes + b.monthTxBytes))")
                                    .font(.footnote.monospacedDigit())
                            }
                        }
                    }
                }
                if let wifi = data.wifi {
                    Section("Wi-Fi radios") {
                        ForEach(wifi.radios, id: \.device) { r in
                            LabeledContent(r.ssid) {
                                Text("\(r.frequencyGhz.map { "\($0.formatted()) GHz" } ?? r.mode) · \(Int(r.clients)) clients").font(.footnote)
                            }
                        }
                    }
                    if let clients = wifi.clients, !clients.isEmpty {
                        Section("Clients (\(clients.count))") {
                            ForEach(clients, id: \.mac) { c in
                                HStack {
                                    Image(systemName: signalSymbol(c.signalDbm)).foregroundStyle(.guardian.mutedForeground)
                                    VStack(alignment: .leading) {
                                        Text(c.hostname.isEmpty ? c.ip : c.hostname).font(.subheadline)
                                        Text("\(c.ip) · \(c.connectionType)").technicalStyle()
                                    }
                                    Spacer()
                                    if let rate = c.txRateMbps { Text("\(Int(rate)) Mbps").font(.caption.monospacedDigit()) }
                                }
                            }
                        }
                    }
                }
            } else {
                ContentUnavailableView("No data from this router", systemImage: "wifi.router", description: Text(node?.error ?? ""))
            }
        }
        .navigationTitle(node?.label ?? "Router")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func signalSymbol(_ dbm: Double?) -> String {
        guard let dbm else { return "cable.connector" }
        return dbm > -60 ? "wifi" : dbm > -72 ? "wifi.exclamationmark" : "wifi.slash"
    }
}

#Preview("Network") {
    let servers = ServerStore(defaults: UserDefaults(suiteName: "preview.network")!)
    NetworkView()
        .environment(servers)
        .environment(TelemetryStore.preview())
        .environment(ActionCenter(servers: servers))
        .environment(AppRouter())
        .preferredColorScheme(.dark)
}
