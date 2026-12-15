//
//  Typography.swift
//  Guardian
//
//  - Labels: SF Pro (the system default).
//  - Hero numbers: SF Pro Rounded, semibold, monospaced digits, with a
//    smaller unit beside them.
//  - Technical strings (hosts, mounts, devices, images): SF Mono.
//  All styles scale with Dynamic Type.
//

import SwiftUI

extension Font {
    /// Big KPI number. Scales with Dynamic Type from `.largeTitle`.
    static let heroReadout = Font.system(.largeTitle, design: .rounded, weight: .semibold).monospacedDigit()
    /// Unit beside a hero number.
    static let heroUnit = Font.system(.title3, design: .rounded, weight: .medium)
    /// Smaller readout used in rows and compact cards.
    static let compactReadout = Font.system(.title2, design: .rounded, weight: .semibold).monospacedDigit()
    static let compactUnit = Font.system(.subheadline, design: .rounded, weight: .medium)
    /// Technical strings.
    static let technical = Font.system(.footnote, design: .monospaced)
    static let technicalBody = Font.system(.body, design: .monospaced)
    /// Quiet uppercase section labels.
    static let sectionLabel = Font.system(.caption, weight: .semibold)
}

extension View {
    /// SF Mono, muted: hosts, URLs, kernels, mount points.
    func technicalStyle() -> some View {
        font(.technical).foregroundStyle(.guardian.mutedForeground)
    }
}
