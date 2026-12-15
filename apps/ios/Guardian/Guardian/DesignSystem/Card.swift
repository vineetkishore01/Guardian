//
//  Card.swift
//  Guardian
//
//  The basic surface: 16 pt continuous corners and a 0.5 pt hairline. On
//  true black, shadows are invisible, so the border carries all separation;
//  light mode adds a soft ambient shadow.
//

import SwiftUI

struct Card<Content: View>: View {
    var padding: CGFloat = Spacing.m
    var fill: Color = .guardian.card
    @ViewBuilder var content: Content

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: shape)
            .overlay(shape.strokeBorder(Color.guardian.border, lineWidth: 0.5))
            .shadow(
                color: colorScheme == .dark ? .clear : Color.black.opacity(0.05),
                radius: 8, x: 0, y: 2
            )
    }
}

#Preview("Card", traits: .sizeThatFitsLayout) {
    VStack(spacing: Spacing.m) {
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                SectionLabel("CPU")
                Readout(value: "5.6", unit: "%")
                Text("load 0.60 · 8 threads").technicalStyle()
            }
        }
        Card(fill: .guardian.warnSoft) {
            Label("Attention required", systemImage: Severity.warn.symbol)
                .foregroundStyle(.guardian.warn)
        }
    }
    .padding()
    .background(Color.guardian.background)
    .preferredColorScheme(.dark)
}

#Preview("Card · Light", traits: .sizeThatFitsLayout) {
    Card {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionLabel("Memory")
            Readout(value: "73.5", unit: "%")
        }
    }
    .padding()
    .background(Color.guardian.background)
    .preferredColorScheme(.light)
}
