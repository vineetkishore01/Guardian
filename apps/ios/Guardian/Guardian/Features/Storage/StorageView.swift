//
//  StorageView.swift
//  Guardian
//
//  Volumes and their fill trends, the physical drive bay with S.M.A.R.T.
//  health, stale download folders that could be reclaimed (report only), and
//  the Docker image footprint with prune.
//

import SwiftUI

struct StorageView: View {
    @Environment(TelemetryStore.self) private var telemetry

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.m) {
                    ConnectionBanner()
                    if let storage = telemetry.storage {
                        Group {
                            volumes(storage)
                            if !storage.physicalDisks.isEmpty { DriveBay(disks: storage.physicalDisks) }
                            if let df = storage.dockerDf { DockerFootprint(df: df) }
                            if let reclaim = storage.reclaim, reclaim.reclaimableCount > 0 { ReclaimSection(report: reclaim) }
                        }
                        .staleWhenDisconnected(telemetry.connection)
                    } else {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 240)
                    }
                }
                .padding(.horizontal, Spacing.m)
                .padding(.bottom, Spacing.l)
            }
            .refreshable { await telemetry.refresh() }
            .background(Color.guardian.background.ignoresSafeArea())
            .navigationTitle("Storage")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { SyncStatus() } }
            .navigationDestination(for: DiskRoute.self) { DiskDetailView(device: $0.device) }
            .navigationDestination(for: API.MetricKey.self) { MetricDetailView(metric: $0) }
        }
    }

    private func volumes(_ storage: API.LiveStorage) -> some View {
        // Boot and EFI partitions are noise on a dashboard, as on the web.
        let mounts = storage.disks.filter { !$0.mountPoint.hasPrefix("/boot") && !$0.mountPoint.hasPrefix("/efi") }
        return VStack(alignment: .leading, spacing: Spacing.s) {
            HStack {
                SectionLabel("Volumes", systemImage: "externaldrive")
                Spacer()
                NavigationLink(value: API.MetricKey.disk) {
                    Text("History").font(.footnote)
                }
            }
            ForEach(mounts, id: \.mountPoint) { mount in
                VolumeCard(mount: mount, trend: storage.diskTrends.first { $0.mountPoint == mount.mountPoint })
            }
            if mounts.isEmpty {
                Text("No volumes reported.").font(.subheadline).foregroundStyle(.guardian.mutedForeground)
            }
        }
    }
}

struct DiskRoute: Hashable { var device: String }

// MARK: - Volumes

struct VolumeCard: View {
    var mount: API.DiskMount
    var trend: API.DiskTrend?

    var body: some View {
        let severity = Severity.of(mount.usedPercent, warn: 80, crit: 90)
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(mount.label.isEmpty ? mount.mountPoint : mount.label).font(.headline)
                        Text("\(mount.mountPoint) · \(mount.fsType)").technicalStyle()
                    }
                    Spacer()
                    Readout(value: Format.percent(mount.usedPercent), unit: "%", size: .compact, tint: severity == .ok ? .guardian.foreground : severity.color)
                }
                ProgressView(value: min(mount.usedPercent, 100), total: 100)
                    .tint(severity == .ok ? .guardian.viz1 : severity.color)
                HStack {
                    Text("\(Format.bytes(mount.freeBytes)) free of \(Format.bytes(mount.totalBytes))")
                    Spacer()
                    if let trend { Text(trendText(trend)).foregroundStyle(trendColor(trend)) }
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.guardian.mutedForeground)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(mount.mountPoint), \(Int(mount.usedPercent)) percent used, \(Format.bytes(mount.freeBytes)) free")
    }

    private func trendText(_ t: API.DiskTrend) -> String {
        switch t.direction {
        case .filling:
            // Only quote a date the server actually projected.
            let days = t.daysUntilFull.map { " · full in ~\(Int($0.rounded()))d" } ?? ""
            return "Filling \(Format.bytes(t.bytesPerDay))/day\(days)"
        case .draining: return "Freeing \(Format.bytes(abs(t.bytesPerDay)))/day"
        default: return "Stable"
        }
    }

    private func trendColor(_ t: API.DiskTrend) -> Color {
        guard let days = t.daysUntilFull else { return .guardian.mutedForeground }
        return days <= 7 ? .guardian.crit : days <= 14 ? .guardian.warn : .guardian.mutedForeground
    }
}

// MARK: - Drive bay

struct DriveBay: View {
    var disks: [API.PhysicalDisk]

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionLabel("Drive bay", systemImage: "internaldrive.fill")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                ForEach(disks, id: \.device) { disk in
                    NavigationLink(value: DiskRoute(device: disk.device)) { DriveTile(disk: disk) }
                        .buttonStyle(.plain)
                }
            }
        }
    }
}

extension API.PhysicalDisk {
    var tone: Severity {
        switch health {
        case .passed: .ok
        case .warning: .warn
        case .critical: .crit
        default: .neutral
        }
    }

    var kind: String {
        if `protocol` == .nvme || mediaType == .nvme { return "NVMe" }
        return rotational || mediaType == .hdd ? "HDD" : "SSD"
    }
}

struct DriveTile: View {
    var disk: API.PhysicalDisk

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: disk.kind == "HDD" ? "internaldrive" : "memorychip")
                        .foregroundStyle(.guardian.mutedForeground)
                    Text(disk.kind).font(.caption.weight(.semibold)).foregroundStyle(.guardian.mutedForeground)
                    Spacer()
                    StatusDot(severity: disk.tone, size: 8)
                }
                Text(disk.model).font(.subheadline.weight(.medium)).lineLimit(2)
                HStack {
                    Text(Format.bytes(disk.sizeBytes))
                    Spacer()
                    if let temp = disk.tempC {
                        Text(Format.temperature(temp))
                            .foregroundStyle(Severity.of(temp, warn: 50, crit: 60) == .ok ? .guardian.mutedForeground : Severity.of(temp, warn: 50, crit: 60).color)
                    }
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.guardian.mutedForeground)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(disk.model), \(disk.kind), health \(disk.health.rawValue)")
    }
}

// MARK: - Disk detail

struct DiskDetailView: View {
    var device: String
    @Environment(TelemetryStore.self) private var telemetry
    @Environment(ActionCenter.self) private var actions
    @State private var confirmRefresh = false

    private var disk: API.PhysicalDisk? { telemetry.storage?.physicalDisks.first { $0.device == device } }

    var body: some View {
        Group {
            if let disk {
                List {
                    Section {
                        LabeledContent("Model", value: disk.model)
                        if let serial = disk.serial { LabeledContent("Serial", value: serial).font(.technicalBody) }
                        if let fw = disk.firmware { LabeledContent("Firmware", value: fw) }
                        LabeledContent("Capacity", value: Format.bytes(disk.sizeBytes))
                        LabeledContent("Type", value: disk.rotationRate.map { "\(disk.kind) · \(Int($0)) RPM" } ?? disk.kind)
                        if let hours = disk.powerOnHours { LabeledContent("Power-on", value: Format.powerOnHours(hours)) }
                        if let cycles = disk.powerCycles { LabeledContent("Power cycles", value: Int(cycles).formatted()) }
                        if let temp = disk.tempC { LabeledContent("Temperature", value: Format.temperature(temp)) }
                    } header: {
                        HStack {
                            SeverityCapsule(disk.health.rawValue.capitalized, severity: disk.tone, systemImage: disk.tone.symbol)
                        }
                    } footer: {
                        if let message = disk.healthMessage { Text(message) }
                    }

                    Section("Failure signals") {
                        counter("Reallocated sectors", disk.reallocatedSectors)
                        counter("Pending sectors", disk.pendingSectors)
                        counter("Uncorrectable sectors", disk.uncorrectableSectors)
                        counter("CRC (cable) errors", disk.crcErrors)
                        counter("Media errors", disk.mediaErrors)
                        ForEach(disk.failureReasons ?? [], id: \.self) {
                            Label($0, systemImage: Severity.crit.symbol).foregroundStyle(.guardian.crit)
                        }
                    }

                    if disk.wearoutPercent != nil || disk.tbw != nil {
                        Section("Endurance") {
                            if let wear = disk.healthPercent ?? disk.wearoutPercent.map({ 100 - $0 }) {
                                LabeledContent("Life remaining", value: "\(Int(wear))%")
                            }
                            if let tbw = disk.tbw { LabeledContent("Written", value: "\(tbw.formatted(.number.precision(.fractionLength(1)))) TB") }
                            if let tbr = disk.tbr { LabeledContent("Read", value: "\(tbr.formatted(.number.precision(.fractionLength(1)))) TB") }
                        }
                    }

                    if !disk.partitions.isEmpty {
                        Section("Partitions") {
                            ForEach(disk.partitions, id: \.device) { p in
                                LabeledContent(p.name) {
                                    Text([p.mountPoint, p.fsType, p.usedPercent.map { "\(Int($0))%" }].compactMap { $0 }.joined(separator: " · "))
                                        .font(.technical)
                                }
                            }
                        }
                    }

                    if let attrs = disk.smartAttributes, !attrs.isEmpty {
                        Section {
                            DisclosureGroup("All S.M.A.R.T. attributes (\(attrs.count))") {
                                ForEach(attrs, id: \.id) { a in
                                    HStack {
                                        Text("\(Int(a.id)) \(a.name)").font(.caption)
                                        Spacer()
                                        Text(a.rawFormatted).font(.caption.monospaced())
                                            .foregroundStyle(a.status.rawValue == "ok" ? .guardian.foreground : .guardian.warn)
                                    }
                                }
                            }
                        }
                    }

                    Section {
                        Button("Refresh S.M.A.R.T.") { confirmRefresh = true }
                    } footer: {
                        Text("Reading S.M.A.R.T. may spin up a sleeping disk. Guardian caches readings for 60 seconds.")
                    }
                }
                .navigationTitle(disk.name)
                .confirmationDialog("Read S.M.A.R.T. now?", isPresented: $confirmRefresh, titleVisibility: .visible) {
                    Button("Refresh, even if a disk is asleep") {
                        Task {
                            await actions.run("Refresh S.M.A.R.T.", success: { (r: API.SmartRefreshResponse) in "Read \(Int(r.count)) drives" }) {
                                try await $0.refreshSmart()
                            }
                        }
                    }
                }
            } else {
                ContentUnavailableView("Drive not found", systemImage: "internaldrive")
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Critical counters are highlighted only when non-zero.
    @ViewBuilder
    private func counter(_ title: String, _ value: Double?) -> some View {
        if let value {
            LabeledContent(title) {
                Text("\(Int(value))")
                    .monospacedDigit()
                    .foregroundStyle(value > 0 ? .guardian.crit : .guardian.mutedForeground)
            }
        }
    }
}

// MARK: - Docker footprint

struct DockerFootprint: View {
    var df: API.DockerSystemDf
    @Environment(ActionCenter.self) private var actions
    @State private var confirm: API.PruneScope?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionLabel("Docker", systemImage: "shippingbox")
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    row("Images", "\(Int(df.imagesTotal)) · \(Format.bytes(df.imagesSize))")
                    row("Volumes", "\(Int(df.volumesTotal)) · \(Format.bytes(df.volumesSize))")
                    Divider()
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Dangling layers").font(.subheadline)
                            Text("\(Int(df.danglingCount)) · \(Format.bytes(df.danglingBytes))").font(.caption.monospacedDigit()).foregroundStyle(.guardian.mutedForeground)
                        }
                        Spacer()
                        Button("Prune") { confirm = .dangling }.buttonStyle(.bordered).disabled(df.danglingCount == 0)
                    }
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Unused tagged images").font(.subheadline)
                            Text("\(Int(df.unusedTaggedCount)) · \(Format.bytes(df.unusedTaggedBytes))").font(.caption.monospacedDigit()).foregroundStyle(.guardian.mutedForeground)
                        }
                        Spacer()
                        Button("Prune all", role: .destructive) { confirm = .all }.buttonStyle(.bordered).disabled(df.unusedTaggedCount == 0 && df.danglingCount == 0)
                    }
                }
            }
        }
        .tint(.guardian.brand)
        .confirmationDialog(confirm == .all ? "Remove every unused image?" : "Remove dangling layers?",
                            isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }),
                            titleVisibility: .visible) {
            Button(confirm == .all ? "Prune all unused images" : "Prune dangling", role: confirm == .all ? .destructive : nil) {
                let scope = confirm ?? .dangling
                Task {
                    await actions.run("Prune images", destructive: scope == .all, success: { (r: API.PruneResponse) in
                        "Reclaimed \(Format.bytes(r.spaceReclaimedBytes))"
                    }) { try await $0.prune(scope: scope) }
                }
            }
        } message: {
            Text(confirm == .all
                 ? "Tagged images no container uses are deleted too. They will be pulled again when needed."
                 : "Untagged layers left behind by updates. Nothing a container uses is removed.")
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(.subheadline).foregroundStyle(.guardian.mutedForeground)
            Spacer()
            Text(value).font(.subheadline.monospacedDigit())
        }
    }
}

// MARK: - Reclaim (report only)

struct ReclaimSection: View {
    var report: API.ReclaimReport

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionLabel("Reclaimable downloads", systemImage: "arrow.3.trianglepath")
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(Format.bytes(report.reclaimableBytes)) in \(Int(report.reclaimableCount)) finished downloads that no library links to.")
                        .font(.subheadline)
                    ForEach(report.entries.filter(\.reclaimable).prefix(8), id: \.path) { entry in
                        HStack {
                            Text(entry.name).font(.footnote).lineLimit(1)
                            Spacer()
                            Text(Format.bytes(entry.bytes)).font(.footnote.monospacedDigit()).foregroundStyle(.guardian.mutedForeground)
                        }
                    }
                    Text("Report only: Guardian never deletes these.").font(.caption).foregroundStyle(.guardian.mutedForeground)
                }
            }
        }
    }
}

#Preview("Storage") {
    let servers = ServerStore(defaults: UserDefaults(suiteName: "preview.storage")!)
    StorageView()
        .environment(servers)
        .environment(TelemetryStore.preview())
        .environment(ActionCenter(servers: servers))
        .environment(AppRouter())
        .preferredColorScheme(.dark)
}
