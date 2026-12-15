//
//  Format.swift
//  Guardian
//
//  Number formatting shared by every screen, matching the web UI: binary
//  units (1024), at most one decimal, and a value/unit split so hero numbers
//  can render the unit smaller.
//

import Foundation

nonisolated enum Format {
    /// "1.4 GB", "512 MB". Binary units, like the web's `formatBytes`.
    static func bytes(_ value: Double?) -> String {
        let parts = bytesParts(value)
        return parts.unit.isEmpty ? parts.value : "\(parts.value) \(parts.unit)"
    }

    static func bytesParts(_ value: Double?) -> (value: String, unit: String) {
        guard let value, value.isFinite else { return ("–", "") }
        let units = ["B", "KB", "MB", "GB", "TB", "PB"]
        var v = abs(value)
        var i = 0
        while v >= 1024 && i < units.count - 1 {
            v /= 1024
            i += 1
        }
        let digits = (v >= 10 || i == 0) ? 0 : 1
        let sign = value < 0 ? "-" : ""
        return (sign + v.formatted(.number.precision(.fractionLength(digits))), units[i])
    }

    /// "61 KB/s".
    static func rate(_ bytesPerSec: Double?) -> String {
        guard let bytesPerSec else { return "–" }
        return "\(bytes(bytesPerSec))/s"
    }

    static func rateParts(_ bytesPerSec: Double?) -> (value: String, unit: String) {
        let p = bytesParts(bytesPerSec)
        return (p.value, p.unit.isEmpty ? "" : "\(p.unit)/s")
    }

    /// "73.5" for a percentage; whole numbers above 99.95 read as "100".
    static func percent(_ value: Double?, digits: Int = 1) -> String {
        guard let value, value.isFinite else { return "–" }
        return value.formatted(.number.precision(.fractionLength(digits)))
    }

    /// "10d 4h", "3h 12m", "45m", "20s".
    static func duration(seconds: Double?) -> String {
        guard let seconds, seconds.isFinite, seconds >= 0 else { return "–" }
        let s = Int(seconds)
        let d = s / 86_400, h = (s % 86_400) / 3_600, m = (s % 3_600) / 60
        if d > 0 { return "\(d)d \(h)h" }
        if h > 0 { return "\(h)h \(m)m" }
        if m > 0 { return "\(m)m" }
        return "\(s)s"
    }

    /// "synced 3s ago", from the phone's clock.
    static func synced(since date: Date?, now: Date) -> String {
        guard let date else { return "never synced" }
        let s = max(0, Int(now.timeIntervalSince(date)))
        if s < 60 { return "synced \(s)s ago" }
        if s < 3_600 { return "synced \(s / 60)m ago" }
        if s < 86_400 { return "synced \(s / 3_600)h ago" }
        return "synced \(date.formatted(date: .abbreviated, time: .shortened))"
    }

    /// A JavaScript epoch-milliseconds timestamp.
    static func date(ms: Double?) -> Date? {
        ms.map { Date(timeIntervalSince1970: $0 / 1000) }
    }

    static func temperature(_ c: Double?) -> String {
        guard let c else { return "–" }
        return "\(Int(c.rounded()))°C"
    }

    /// "8,420 h (~1.0 y)".
    static func powerOnHours(_ hours: Double?) -> String {
        guard let hours else { return "–" }
        let years = hours / 8_766
        let h = Int(hours).formatted()
        return years >= 0.1 ? "\(h) h (~\(years.formatted(.number.precision(.fractionLength(1)))) y)" : "\(h) h"
    }
}

extension API.Severity {
    /// The design-system severity for a contract severity.
    nonisolated var tone: Severity {
        switch self {
        case .ok: .ok
        case .warn: .warn
        case .crit: .crit
        case .unrecognized: .neutral
        }
    }
}

extension Severity {
    /// Threshold helper for gauges whose severity is not served (mirrors the web's `severityFor`).
    nonisolated static func of(_ value: Double?, warn: Double, crit: Double) -> Severity {
        guard let value else { return .neutral }
        if value >= crit { return .crit }
        if value >= warn { return .warn }
        return .ok
    }

    nonisolated static func worst(_ values: Severity...) -> Severity {
        let rank: [Severity: Int] = [.crit: 3, .warn: 2, .ok: 1, .neutral: 0]
        return values.max { (rank[$0] ?? 0) < (rank[$1] ?? 0) } ?? .neutral
    }
}
