//
//  SeverityCapsule.swift
//  Guardian
//
//  A tinted capsule carrying a symbol and a word, so state never depends on
//  colour alone.
//

import SwiftUI

struct SeverityCapsule: View {
    var severity: Severity
    var text: String
    var systemImage: String?

    init(_ text: String, severity: Severity, systemImage: String? = nil) {
        self.text = text
        self.severity = severity
        self.systemImage = systemImage
    }

    var body: some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: systemImage ?? severity.symbol)
        }
        .font(.caption.weight(.semibold))
        .labelStyle(.titleAndIcon)
        .foregroundStyle(severity.color)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(severity.softColor, in: Capsule())
        .overlay(Capsule().strokeBorder(severity.color.opacity(0.25), lineWidth: 0.5))
    }
}

private struct SeverityCapsuleDemo: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SeverityCapsule("Healthy", severity: .ok)
            SeverityCapsule("87% full", severity: .warn, systemImage: "internaldrive")
            SeverityCapsule("Unhealthy", severity: .crit)
            SeverityCapsule("Sample data", severity: .neutral, systemImage: "flask")
        }
        .padding()
        .background(Color.guardian.background)
    }
}

#Preview("SeverityCapsule", traits: .sizeThatFitsLayout) {
    SeverityCapsuleDemo().preferredColorScheme(.dark)
}

#Preview("SeverityCapsule · Light", traits: .sizeThatFitsLayout) {
    SeverityCapsuleDemo().preferredColorScheme(.light)
}
