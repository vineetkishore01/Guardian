//
//  Theme.swift
//  Guardian
//
//  Colour tokens mirrored from client/src/index.css (light = Any, dark =
//  AMOLED). Values live in Theme.xcassets, converted from HSL to sRGB once.
//
//  Discipline, as on the web:
//  - colour means state only (ok / warn / crit);
//  - brand blue marks interactive elements only;
//  - io cyan marks bytes moving right now;
//  - viz1…viz4 are chart series in a fixed order.
//

import SwiftUI

nonisolated struct GuardianPalette: Sendable {
    let background = Color("Theme/background")
    let card = Color("Theme/card")
    let elevated = Color("Theme/elevated")
    let border = Color("Theme/border")
    let foreground = Color("Theme/foreground")
    let mutedForeground = Color("Theme/mutedForeground")
    let brand = Color("Theme/brand")
    let brandSoft = Color("Theme/brandSoft")
    let ok = Color("Theme/ok")
    let okSoft = Color("Theme/okSoft")
    let warn = Color("Theme/warn")
    let warnSoft = Color("Theme/warnSoft")
    let crit = Color("Theme/crit")
    let critSoft = Color("Theme/critSoft")
    let io = Color("Theme/io")
    let viz1 = Color("Theme/viz1")
    let viz2 = Color("Theme/viz2")
    let viz3 = Color("Theme/viz3")
    let viz4 = Color("Theme/viz4")

    /// Chart series colours in their fixed order.
    var viz: [Color] { [viz1, viz2, viz3, viz4] }
}

nonisolated extension ShapeStyle where Self == Color {
    /// Guardian's design tokens: `Color.guardian.ok`, or `.guardian.ok` in a
    /// `ShapeStyle` context such as `.foregroundStyle(.guardian.ok)`.
    static var guardian: GuardianPalette { GuardianPalette() }
}

/// State severity. Every severity has a symbol as well as a colour, so status
/// is never conveyed by colour alone.
nonisolated enum Severity: String, Sendable, CaseIterable {
    case ok, warn, crit, neutral

    var color: Color {
        switch self {
        case .ok: .guardian.ok
        case .warn: .guardian.warn
        case .crit: .guardian.crit
        case .neutral: .guardian.mutedForeground
        }
    }

    var softColor: Color {
        switch self {
        case .ok: .guardian.okSoft
        case .warn: .guardian.warnSoft
        case .crit: .guardian.critSoft
        case .neutral: .guardian.elevated
        }
    }

    var symbol: String {
        switch self {
        case .ok: "checkmark.circle.fill"
        case .warn: "exclamationmark.triangle.fill"
        case .crit: "xmark.octagon.fill"
        case .neutral: "circle.dashed"
        }
    }
}

/// The app-wide appearance setting. Dark (true black) is the default.
nonisolated enum AppearancePreference: String, CaseIterable, Identifiable, Sendable {
    case dark, light, system

    static let storageKey = "guardian.appearance"

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .dark: .dark
        case .light: .light
        case .system: nil
        }
    }

    var label: String {
        switch self {
        case .dark: "Dark"
        case .light: "Light"
        case .system: "System"
        }
    }
}

enum Spacing {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 16
    static let l: CGFloat = 24
    static let xl: CGFloat = 32
}

enum Radius {
    static let card: CGFloat = 16
    static let chip: CGFloat = 12
}
