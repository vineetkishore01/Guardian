//
//  KpiTiles.swift
//  Guardian
//
//  The four hero KPIs (Compute, Memory, Storage, Fleet) and the quiet system
//  rows under them. Each number explains itself: load per thread, the memory
//  split into app/cache/free, the tightest volume next to the aggregate.
//

import SwiftUI

/// Shared frame: label and state dot, one hero number, then detail rows.
struct KpiTile<Detail: View>: View {
    var title: String
    var systemImage: String
    var severity: Severity
    var value: String
    var unit: String?
    var accessibilityValue: String
    @ViewBuilder var detail: Detail

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                HStack {
                    Label(title, systemImage: systemImage)
                        .font(.sectionLabel)
                        .textCase(.uppercase)
                        .foregroundStyle(.guardian.mutedForeground)
                    Spacer(minLength: 0)
                    StatusDot(severity: severity, size: 8)
                }
                Readout(value: value, unit: unit, size: .compact, tint: severity == .ok || severity == .neutral ? .guardian.foreground : severity.color)
                detail
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(accessibilityValue)
        .accessibilityAddTraits(.isButton)
    }
}

struct CpuKpi: View {
    var kpi: API.SummaryKpi
    var load: API.LoadSummary
    var history: [API.HistoryPoint]

    var body: some View {
        let cpuSev = Severity.of(kpi.cpuPercent, warn: 75, crit: 90)
        let severity = Severity.worst(cpuSev, load.severity.tone, Severity.of(kpi.tempC, warn: 75, crit: 85), Severity.of(kpi.iowaitPercent, warn: 10, crit: 25))
        KpiTile(
            title: "Compute",
            systemImage: "cpu",
            severity: severity,
            value: Format.percent(kpi.cpuPercent),
            unit: "%",
            accessibilityValue: "CPU \(Int(kpi.cpuPercent.rounded())) percent, load \(load.load1.formatted(.number.precision(.fractionLength(2)))) on \(Int(load.threads)) threads"
        ) {
            Sparkline(values: history.suffix(60).map(\.cpu), tint: .guardian.viz1, range: 0...100)
                .frame(height: 28)
            Text("load \(load.load1.formatted(.number.precision(.fractionLength(2)))) · \(Int(load.threads))t")
                .font(.caption.monospacedDigit())
                .foregroundStyle(load.severity.tone == .ok ? .guardian.mutedForeground : load.severity.tone.color)
        }
    }
}

struct MemoryKpi: View {
    var percent: Double
    var split: API.MemoryBreakdown
    var swapPercent: Double?

    var body: some View {
        let severity = Severity.worst(Severity.of(percent, warn: 80, crit: 92), Severity.of(swapPercent, warn: 40, crit: 70))
        KpiTile(
            title: "Memory",
            systemImage: "memorychip",
            severity: severity,
            value: Format.percent(percent),
            unit: "%",
            accessibilityValue: "Memory \(Int(percent.rounded())) percent, \(Format.bytes(split.appBytes)) applications, \(Format.bytes(split.freeBytes)) free of \(Format.bytes(split.totalBytes))"
        ) {
            MemorySplitBar(split: split).frame(height: 8)
            Text(split.detailed
                 ? "app \(Format.bytes(split.appBytes)) · cache \(Format.bytes(split.cacheBytes))"
                 : "in use \(Format.bytes(split.appBytes)) · free \(Format.bytes(split.freeBytes))")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.guardian.mutedForeground)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}

/// App (solid), cache (soft), other (faint) and free (track).
struct MemorySplitBar: View {
    var split: API.MemoryBreakdown

    var body: some View {
        GeometryReader { geo in
            let total = max(split.totalBytes, 1)
            HStack(spacing: 1) {
                Rectangle().fill(Color.guardian.viz1)
                    .frame(width: geo.size.width * split.appBytes / total)
                if split.detailed {
                    Rectangle().fill(Color.guardian.viz1.opacity(0.4))
                        .frame(width: geo.size.width * split.cacheBytes / total)
                }
                Rectangle().fill(Color.guardian.foreground.opacity(0.15))
                    .frame(width: geo.size.width * split.otherBytes / total)
                Spacer(minLength: 0)
            }
            .background(Color.guardian.border.opacity(0.5))
            .clipShape(Capsule())
        }
        .accessibilityHidden(true)
    }
}

struct StorageKpi: View {
    var storage: API.StorageSummary?

    var body: some View {
        if let storage {
            let severity = Severity.worst(Severity.of(storage.usedPercent, warn: 80, crit: 90), Severity.of(storage.tightestPercent, warn: 85, crit: 95))
            let free = Format.bytesParts(storage.freeBytes)
            KpiTile(
                title: "Storage",
                systemImage: "internaldrive",
                severity: severity,
                value: free.value,
                unit: "\(free.unit) free",
                accessibilityValue: "\(Format.bytes(storage.freeBytes)) free of \(Format.bytes(storage.totalBytes)). Tightest volume \(storage.tightestMount) at \(Int(storage.tightestPercent)) percent"
            ) {
                ProgressView(value: min(storage.usedPercent, 100), total: 100)
                    .tint(severity == .ok ? .guardian.viz1 : severity.color)
                Text("\(storage.tightestMount) \(Int(storage.tightestPercent))%")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Severity.of(storage.tightestPercent, warn: 85, crit: 95) == .ok ? .guardian.mutedForeground : Severity.of(storage.tightestPercent, warn: 85, crit: 95).color)
                    .lineLimit(1)
            }
        } else {
            KpiTile(title: "Storage", systemImage: "internaldrive", severity: .neutral, value: "–", unit: nil, accessibilityValue: "No volumes") {
                Text("No volumes reported").font(.caption).foregroundStyle(.guardian.mutedForeground)
            }
        }
    }
}

struct FleetKpi: View {
    var fleet: API.FleetSummary

    var body: some View {
        let severity: Severity = fleet.unhealthy > 0 || fleet.restarting > 0 ? .crit : fleet.flagged > 0 ? .warn : .ok
        KpiTile(
            title: "Fleet",
            systemImage: "shippingbox",
            severity: severity,
            value: "\(Int(fleet.running))",
            unit: "/ \(Int(fleet.total))",
            accessibilityValue: "\(Int(fleet.running)) of \(Int(fleet.total)) containers running, \(Int(fleet.flagged)) need attention"
        ) {
            Text(fleet.flagged > 0 ? "\(Int(fleet.flagged)) need attention" : "\(Int(fleet.stopped)) stopped cleanly")
                .font(.caption.monospacedDigit())
                .foregroundStyle(fleet.flagged > 0 ? severity.color : .guardian.mutedForeground)
            if fleet.unhealthy > 0 || fleet.restarting > 0 {
                Text("\(Int(fleet.unhealthy)) unhealthy · \(Int(fleet.restarting)) restarting")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.guardian.crit)
            }
        }
    }
}

// MARK: - System rows

struct SystemRows: View {
    var summary: API.LiveSummary
    var host: API.LiveHost?
    var history: [API.HistoryPoint]

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionLabel("System", systemImage: "server.rack")
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    if let temp = summary.kpi.tempC {
                        row("Temperature", "thermometer.medium", Format.temperature(temp), Severity.of(temp, warn: 75, crit: 85)) {
                            Sparkline(values: history.suffix(60).map(\.temp), tint: .guardian.viz2, showsArea: false)
                                .frame(width: 70, height: 18)
                        }
                    }
                    row("Network", "network", "↓ \(Format.rate(summary.kpi.netRxBytesPerSec))  ↑ \(Format.rate(summary.kpi.netTxBytesPerSec))", nil, valueTint: .guardian.io) { EmptyView() }
                    row("I/O wait", "hourglass", "\(Format.percent(summary.kpi.iowaitPercent))%", Severity.of(summary.kpi.iowaitPercent, warn: 10, crit: 25)) { EmptyView() }
                    if let pressure = host?.pressure {
                        let parts = [("io", pressure.io), ("mem", pressure.memory), ("cpu", pressure.cpu)]
                            .compactMap { name, m in m.map { "\(name) \(Int($0.some60.rounded()))%" } }
                        if !parts.isEmpty {
                            row("Pressure", "gauge.with.needle", parts.joined(separator: " · "), Severity.of(pressure.io?.some60, warn: 25, crit: 50)) { EmptyView() }
                        }
                    }
                    if let battery = host?.battery, battery.present {
                        let charge = battery.chargePercent.map { " \(Int($0))%" } ?? ""
                        row("Power", battery.onMains ? "powerplug" : "battery.50", (battery.onMains ? "Mains" : "On battery") + charge, battery.onMains ? nil : .crit) { EmptyView() }
                    }
                    if let throttle = host?.throttle {
                        row("Throttle", "speedometer", throttle.throttlingNow ? "Throttling now" : "Clear", throttle.throttlingNow ? .warn : nil) { EmptyView() }
                    }
                    ForEach(host?.gpu ?? [], id: \.id) { gpu in
                        let clock = gpu.clockMhz.map { " · \(Int($0)) MHz" } ?? ""
                        row("GPU", "display", "\(gpu.name) \(Int(gpu.utilizationPercent))%\(clock)", Severity.of(gpu.temperatureC, warn: 80, crit: 90)) { EmptyView() }
                    }
                }
            }
        }
    }

    private func row<Accessory: View>(
        _ title: String,
        _ symbol: String,
        _ value: String,
        _ severity: Severity?,
        valueTint: Color? = nil,
        @ViewBuilder accessory: () -> Accessory
    ) -> some View {
        HStack(spacing: Spacing.s) {
            Label(title, systemImage: symbol)
                .font(.subheadline)
                .foregroundStyle(.guardian.mutedForeground)
            Spacer(minLength: Spacing.s)
            accessory()
            Text(value)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(valueTint ?? ((severity == nil || severity == .ok) ? .guardian.foreground : severity!.color))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .contentTransition(.numericText())
        }
        .accessibilityElement(children: .combine)
    }
}
