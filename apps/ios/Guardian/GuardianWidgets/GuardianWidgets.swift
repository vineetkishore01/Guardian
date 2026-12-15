//
//  GuardianWidgets.swift
//  GuardianWidgets
//
//  Home Screen status for the paired server.
//  - small: status dot, one-word verdict, CPU and memory;
//  - medium: the verdict sentence, four mini KPIs and a CPU sparkline.
//
//  Each timeline fetches `GET /api/v1/summary` (an open read, so no token is
//  needed). Away from home it falls back to the last summary the app saved in
//  the App Group, says when it is from, and greys out after 30 minutes.
//

import SwiftUI
import WidgetKit

struct StatusEntry: TimelineEntry {
    var date: Date
    var snapshot: WidgetSnapshot?
    /// Fetched just now, as opposed to the app's cached copy.
    var isFresh: Bool
    var hasServer: Bool
}

struct StatusProvider: TimelineProvider {
    func placeholder(in context: Context) -> StatusEntry {
        StatusEntry(date: .now, snapshot: nil, isFresh: false, hasServer: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (StatusEntry) -> Void) {
        completion(StatusEntry(date: .now, snapshot: SharedContainer.loadSnapshot(), isFresh: false, hasServer: SharedContainer.loadProfile() != nil))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StatusEntry>) -> Void) {
        Task {
            let entry = await Self.loadEntry()
            // WidgetKit budgets refreshes; every 15 minutes is a fair share.
            completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(15 * 60))))
        }
    }

    static func loadEntry() async -> StatusEntry {
        guard let profile = SharedContainer.loadProfile() else {
            return StatusEntry(date: .now, snapshot: nil, isFresh: false, hasServer: false)
        }
        let cached = SharedContainer.loadSnapshot()
        var request = URLRequest(url: profile.baseURL.appending(path: "api/v1/summary"))
        request.timeoutInterval = 8
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let summary = try JSONDecoder().decode(API.LiveSummary.self, from: data)
            var series = cached?.cpuSeries ?? []
            series.append(summary.kpi.cpuPercent)
            let snapshot = WidgetSnapshot(summary: summary, cpuSeries: Array(series.suffix(WidgetSnapshot.maxPoints)), savedAt: .now)
            SharedContainer.saveSnapshot(snapshot)
            return StatusEntry(date: .now, snapshot: snapshot, isFresh: true, hasServer: true)
        } catch {
            return StatusEntry(date: .now, snapshot: cached, isFresh: false, hasServer: true)
        }
    }
}

struct GuardianStatusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "GuardianStatus", provider: StatusProvider()) { entry in
            StatusWidgetView(entry: entry)
                .containerBackground(.black, for: .widget)
        }
        .configurationDisplayName("Server status")
        .description("Guardian's verdict and key numbers for your server.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - Views

/// The few colours the widget needs (the app's asset catalog is not shared).
private enum Palette {
    static let ok = Color(red: 0.17, green: 0.80, blue: 0.56)
    static let warn = Color(red: 0.97, green: 0.68, blue: 0.20)
    static let crit = Color(red: 0.94, green: 0.36, blue: 0.47)
    static let muted = Color.white.opacity(0.6)
    static let viz = Color(red: 0.18, green: 0.44, blue: 0.89)
}

struct StatusWidgetView: View {
    var entry: StatusEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let snapshot = entry.snapshot {
            let stale = snapshot.isStale(now: entry.date)
            Group {
                if family == .systemSmall { small(snapshot.summary) } else { medium(snapshot) }
            }
            .opacity(stale ? 0.55 : 1)
            .saturation(stale ? 0 : 1)
            .overlay(alignment: .bottomTrailing) {
                if !entry.isFresh {
                    Text(snapshot.savedAt, format: .dateTime.hour().minute())
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(Palette.muted)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: "shield.lefthalf.filled").font(.title2)
                Text(entry.hasServer ? "Waiting for data" : "Open Guardian to add your server")
                    .font(.caption)
                    .foregroundStyle(Palette.muted)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func tone(_ level: API.PulseLevel) -> Color {
        switch level {
        case .ok: Palette.ok
        case .warn: Palette.warn
        case .crit: Palette.crit
        default: Palette.muted
        }
    }

    private func headline(_ s: API.LiveSummary) -> String {
        let active = s.problems.filter { $0.muted != true }.count
        switch s.glance.verdict.level {
        case .ok: return "Nominal"
        case .sample: return "Sample data"
        default: return active == 1 ? "1 issue" : "\(active) issues"
        }
    }

    private func small(_ s: API.LiveSummary) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle().fill(tone(s.glance.verdict.level)).frame(width: 9, height: 9)
                Text(s.hostname).font(.caption.weight(.semibold)).lineLimit(1)
            }
            Text(headline(s))
                .font(.title3.weight(.bold))
                .foregroundStyle(tone(s.glance.verdict.level))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            kpi("CPU", "\(Int(s.kpi.cpuPercent.rounded()))%")
            kpi("Mem", "\(Int(s.kpi.memoryPercent.rounded()))%")
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetAccentable()
    }

    private func medium(_ snapshot: WidgetSnapshot) -> some View {
        let s = snapshot.summary
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle().fill(tone(s.glance.verdict.level)).frame(width: 9, height: 9)
                Text(s.hostname).font(.caption.weight(.semibold))
                Spacer()
                Text(headline(s)).font(.caption.weight(.semibold)).foregroundStyle(tone(s.glance.verdict.level))
            }
            Text(s.glance.verdict.body)
                .font(.caption)
                .foregroundStyle(Palette.muted)
                .lineLimit(2)
            HStack(spacing: 12) {
                kpi("CPU", "\(Int(s.kpi.cpuPercent.rounded()))%")
                kpi("Mem", "\(Int(s.kpi.memoryPercent.rounded()))%")
                kpi("Free", s.glance.storage.map { Self.bytes($0.freeBytes) } ?? "–")
                kpi("Up", "\(Int(s.glance.fleet.running))/\(Int(s.glance.fleet.total))")
            }
            Sparkline(values: snapshot.cpuSeries)
                .stroke(Palette.viz, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                .frame(height: 22)
        }
        .foregroundStyle(.white)
    }

    private func kpi(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.caption2).foregroundStyle(Palette.muted)
            Text(value).font(.subheadline.weight(.semibold).monospacedDigit())
        }
    }

    static func bytes(_ v: Double) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(v), countStyle: .binary)
    }
}

/// A 0–100 polyline.
private nonisolated struct Sparkline: Shape {
    var values: [Double]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard values.count > 1 else { return path }
        for (i, v) in values.enumerated() {
            let point = CGPoint(
                x: rect.minX + rect.width * CGFloat(i) / CGFloat(values.count - 1),
                y: rect.maxY - rect.height * CGFloat(min(max(v, 0), 100) / 100)
            )
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }
}
