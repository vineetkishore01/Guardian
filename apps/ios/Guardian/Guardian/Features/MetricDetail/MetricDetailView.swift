//
//  MetricDetailView.swift
//  Guardian
//
//  Long-term history of one metric: 1h · 6h · 24h · 7d · 30d, min/avg/max/
//  latest, dashed threshold rules that explain the colours, a companion
//  series where one belongs (download with upload), scrubbing with a
//  selection haptic, and the top processes for CPU, memory and network.
//

import Charts
import SwiftUI

struct MetricDetailView: View {
    var metric: API.MetricKey

    @Environment(ServerStore.self) private var servers
    @State private var range: API.HistoryRange = .v24h
    @State private var primary: API.HistorySeriesResponse?
    @State private var companion: API.HistorySeriesResponse?
    @State private var processes: [API.ProcessItem] = []
    @State private var error: GuardianError?
    @State private var selection: Date?

    private var spec: MetricSpec { MetricSpec(metric) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                Picker("Range", selection: $range) {
                    ForEach(API.HistoryRange.allCases, id: \.self) { r in
                        Text(r.rawValue).tag(r)
                    }
                }
                .pickerStyle(.segmented)

                Card {
                    VStack(alignment: .leading, spacing: Spacing.m) {
                        selectionHeader
                        chart.frame(height: 240)
                    }
                }

                if let stats = primary?.stats {
                    statTiles(stats)
                }

                if let error {
                    Label(error.message, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.guardian.crit)
                }

                if !processes.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.s) {
                        SectionLabel("Top processes", systemImage: "list.bullet")
                        Card(padding: 0) {
                            VStack(spacing: 0) {
                                ForEach(Array(processes.prefix(10).enumerated()), id: \.offset) { index, p in
                                    ProcessRow(process: p, sort: spec.processSort ?? .cpu)
                                        .padding(.horizontal, Spacing.m)
                                        .padding(.vertical, 10)
                                    if index < min(processes.count, 10) - 1 { Divider().padding(.leading, Spacing.m) }
                                }
                            }
                        }
                    }
                }

                if let coverage = primary?.coverage, let oldest = Format.date(ms: coverage.oldest) {
                    Text("History since \(oldest.formatted(date: .abbreviated, time: .shortened)) · \(Int(coverage.totalPoints).formatted()) samples")
                        .font(.caption)
                        .foregroundStyle(.guardian.mutedForeground)
                }
            }
            .padding(Spacing.m)
        }
        .background(Color.guardian.background.ignoresSafeArea())
        .navigationTitle(spec.title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: range) { await load() }
        .refreshable { await load() }
    }

    // MARK: Chart

    private struct Sample: Identifiable {
        var series: String
        var date: Date
        var value: Double
        var id: String { "\(series)-\(date.timeIntervalSince1970)" }
    }

    private var samples: [Sample] {
        var out = (primary?.points ?? []).map { Sample(series: spec.label, date: Date(timeIntervalSince1970: $0.t / 1000), value: $0.v) }
        if let companion, let label = spec.companionLabel {
            out += companion.points.map { Sample(series: label, date: Date(timeIntervalSince1970: $0.t / 1000), value: $0.v) }
        }
        return out
    }

    private var chart: some View {
        Chart {
            ForEach(samples) { s in
                LineMark(x: .value("Time", s.date), y: .value(spec.label, s.value))
                    .foregroundStyle(by: .value("Series", s.series))
                    .interpolationMethod(.monotone)
                if s.series == spec.label {
                    AreaMark(x: .value("Time", s.date), y: .value(spec.label, s.value))
                        .foregroundStyle(LinearGradient(colors: [spec.color.opacity(0.25), spec.color.opacity(0)], startPoint: .top, endPoint: .bottom))
                        .interpolationMethod(.monotone)
                }
            }
            if let warn = spec.warnAt {
                RuleMark(y: .value("Warning", warn))
                    .foregroundStyle(Color.guardian.warn.opacity(0.7))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
            if let crit = spec.critAt {
                RuleMark(y: .value("Critical", crit))
                    .foregroundStyle(Color.guardian.crit.opacity(0.7))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
            if let selection {
                RuleMark(x: .value("Selected", selection))
                    .foregroundStyle(Color.guardian.mutedForeground.opacity(0.6))
            }
        }
        .chartForegroundStyleScale(spec.companionLabel.map { [spec.label: spec.color, $0: Color.guardian.viz2] } ?? [spec.label: spec.color])
        .chartLegend(spec.companionLabel == nil ? .hidden : .visible)
        .chartYScale(domain: spec.fixedDomain ?? 0...(max((samples.map(\.value).max() ?? 1) * 1.1, 1)))
        .chartYAxis {
            AxisMarks { value in
                AxisGridLine().foregroundStyle(Color.guardian.border)
                AxisValueLabel { if let v = value.as(Double.self) { Text(spec.axis(v)) } }
            }
        }
        .chartXSelection(value: $selection)
        .onChange(of: selection) { old, new in
            if new != nil, bucket(old) != bucket(new) { Haptics.selection() }
        }
        .overlay {
            if primary == nil && error == nil { ProgressView() }
            else if primary?.points.isEmpty == true {
                Text("No history yet for this range").font(.footnote).foregroundStyle(.guardian.mutedForeground)
            }
        }
        .accessibilityLabel("\(spec.title) chart, \(range.rawValue)")
        .accessibilityValue(primary?.stats.map { "minimum \(spec.format($0.min)), average \(spec.format($0.avg)), maximum \(spec.format($0.max))" } ?? "loading")
    }

    private func bucket(_ date: Date?) -> Int? {
        guard let date, let ms = primary?.bucketMs, ms > 0 else { return nil }
        return Int(date.timeIntervalSince1970 * 1000 / ms)
    }

    private var selectionHeader: some View {
        let point = nearest(to: selection)
        let value = point?.v ?? primary?.stats?.latest
        let parts = value.map(spec.parts) ?? ("–", nil)
        return VStack(alignment: .leading, spacing: 2) {
            Readout(value: parts.0, unit: parts.1, size: .compact, tint: spec.color)
            Text(point.map { Date(timeIntervalSince1970: $0.t / 1000).formatted(date: .abbreviated, time: .shortened) } ?? "Latest")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.guardian.mutedForeground)
        }
    }

    private func nearest(to date: Date?) -> API.HistoryPointValue? {
        guard let date, let points = primary?.points, !points.isEmpty else { return nil }
        let ms = date.timeIntervalSince1970 * 1000
        return points.min { abs($0.t - ms) < abs($1.t - ms) }
    }

    private func statTiles(_ stats: API.HistoryStats) -> some View {
        HStack(spacing: Spacing.s) {
            tile("Min", stats.min)
            tile("Avg", stats.avg)
            tile("Max", stats.max)
            tile("Latest", stats.latest)
        }
    }

    private func tile(_ label: String, _ value: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.guardian.mutedForeground)
            Text(spec.format(value))
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(spec.severity(value).color == Severity.ok.color ? .guardian.foreground : spec.severity(value).color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.guardian.card, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous).strokeBorder(Color.guardian.border, lineWidth: 0.5))
        .accessibilityElement(children: .combine)
    }

    // MARK: Loading

    private func load() async {
        guard let client = servers.client() else { return }
        error = nil
        do {
            let spec = self.spec
            let range = self.range
            async let main = client.history(metric, range: range)
            async let pair: API.HistorySeriesResponse? = {
                guard let key = spec.companion else { return nil }
                return try await client.history(key, range: range)
            }()
            async let procs: API.ProcessesResponse? = {
                guard let sort = spec.processSort else { return nil }
                return try? await client.processes(sort: sort, limit: 10)
            }()
            primary = try await main
            companion = try await pair
            processes = await procs?.processes ?? []
        } catch {
            let mapped = GuardianError(error)
            if mapped != .cancelled { self.error = mapped }
        }
    }
}

/// How each metric is labelled, coloured, thresholded and formatted.
struct MetricSpec {
    var title: String
    var label: String
    var color: Color
    var warnAt: Double?
    var critAt: Double?
    var fixedDomain: ClosedRange<Double>?
    var companion: API.MetricKey?
    var companionLabel: String?
    var processSort: API.ProcessSort?
    var isRate = false
    var unit = "%"

    init(_ metric: API.MetricKey) {
        switch metric {
        case .cpu:
            self.init(title: "CPU", label: "CPU", color: .guardian.viz1, warnAt: 75, critAt: 90, fixedDomain: 0...100, processSort: .cpu)
        case .ram:
            self.init(title: "Memory", label: "Memory", color: .guardian.viz1, warnAt: 80, critAt: 92, fixedDomain: 0...100, companion: .swap, companionLabel: "Swap", processSort: .mem)
        case .swap:
            self.init(title: "Swap", label: "Swap", color: .guardian.viz3, warnAt: 60, critAt: 85, fixedDomain: 0...100)
        case .temp:
            self.init(title: "Temperature", label: "Temp", color: .guardian.viz2, warnAt: 75, critAt: 85, unit: "°C")
        case .netRx:
            self.init(title: "Download", label: "Download", color: .guardian.io, companion: .netTx, companionLabel: "Upload", processSort: .net, isRate: true)
        case .netTx:
            self.init(title: "Upload", label: "Upload", color: .guardian.io, companion: .netRx, companionLabel: "Download", processSort: .net, isRate: true)
        case .disk:
            self.init(title: "Fullest volume", label: "Used", color: .guardian.viz4, warnAt: 80, critAt: 90, fixedDomain: 0...100)
        case .battery:
            self.init(title: "Battery", label: "Charge", color: .guardian.viz4, fixedDomain: 0...100)
        case .unrecognized(let raw):
            self.init(title: raw, label: raw, color: .guardian.viz1)
        }
    }

    private init(
        title: String, label: String, color: Color, warnAt: Double? = nil, critAt: Double? = nil,
        fixedDomain: ClosedRange<Double>? = nil, companion: API.MetricKey? = nil, companionLabel: String? = nil,
        processSort: API.ProcessSort? = nil, isRate: Bool = false, unit: String = "%"
    ) {
        self.title = title
        self.label = label
        self.color = color
        self.warnAt = warnAt
        self.critAt = critAt
        self.fixedDomain = fixedDomain
        self.companion = companion
        self.companionLabel = companionLabel
        self.processSort = processSort
        self.isRate = isRate
        self.unit = unit
    }

    func parts(_ value: Double) -> (String, String?) {
        if isRate {
            let p = Format.rateParts(value)
            return (p.value, p.unit)
        }
        return (Format.percent(value), unit)
    }

    func format(_ value: Double) -> String {
        let p = parts(value)
        return p.1.map { "\(p.0) \($0)" } ?? p.0
    }

    func axis(_ value: Double) -> String {
        isRate ? Format.rate(value) : "\(Int(value))\(unit == "%" ? "%" : "°")"
    }

    func severity(_ value: Double) -> Severity {
        guard let warnAt, let critAt else { return .ok }
        return Severity.of(value, warn: warnAt, crit: critAt)
    }
}

struct ProcessRow: View {
    var process: API.ProcessItem
    var sort: API.ProcessSort

    var body: some View {
        HStack(spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text(process.name).font(.subheadline.weight(.medium)).lineLimit(1)
                Text("\(Int(process.pid)) · \(process.user)").technicalStyle().lineLimit(1)
            }
            Spacer(minLength: Spacing.s)
            VStack(alignment: .trailing, spacing: 2) {
                Text(primaryValue).font(.subheadline.monospacedDigit().weight(.semibold))
                Text(secondaryValue).font(.caption.monospacedDigit()).foregroundStyle(.guardian.mutedForeground)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var primaryValue: String {
        switch sort {
        case .mem: Format.bytes(process.memBytes)
        case .net: "↓\(Format.rate(process.netRxBytesPerSec ?? 0))"
        default: "\(Format.percent(process.cpuPercent))%"
        }
    }

    private var secondaryValue: String {
        switch sort {
        case .mem: "\(Format.percent(process.cpuPercent))% CPU"
        case .net: "↑\(Format.rate(process.netTxBytesPerSec ?? 0))"
        default: Format.bytes(process.memBytes)
        }
    }
}
