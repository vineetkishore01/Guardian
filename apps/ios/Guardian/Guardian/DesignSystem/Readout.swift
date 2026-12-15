//
//  Readout.swift
//  Guardian
//
//  A number with its unit rendered smaller beside it, like the web
//  `Readout`/`splitUnit`. Digits roll with `.numericText()` instead of jumping.
//

import SwiftUI

struct Readout: View {
    enum Size { case hero, compact }

    var value: String
    var unit: String?
    var size: Size = .hero
    /// Colour of the number. Leave as foreground unless a threshold was crossed.
    var tint: Color = .guardian.foreground

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(value)
                .font(size == .hero ? .heroReadout : .compactReadout)
                .foregroundStyle(tint)
                .contentTransition(.numericText())
            if let unit {
                Text(unit)
                    .font(size == .hero ? .heroUnit : .compactUnit)
                    .foregroundStyle(.guardian.mutedForeground)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .animation(reduceMotion ? nil : .snappy(duration: 0.35), value: value)
        .accessibilityElement(children: .combine)
    }
}

extension Readout {
    /// Formats a number with a fixed number of fraction digits.
    init(_ number: Double, fractionDigits: Int = 1, unit: String?, size: Size = .hero, tint: Color = .guardian.foreground) {
        self.init(
            value: number.formatted(.number.precision(.fractionLength(fractionDigits))),
            unit: unit,
            size: size,
            tint: tint
        )
    }
}

private struct ReadoutDemo: View {
    @State private var cpu = 5.6

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Readout(cpu, unit: "%")
            Readout(value: "554", unit: "GB free", size: .compact)
            Readout(value: "87.2", unit: "%", tint: .guardian.warn)
            Readout(value: "21", unit: "/ 23", size: .compact)
        }
        .padding()
        .background(Color.guardian.background)
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.5))
                cpu = Double.random(in: 2...40)
            }
        }
    }
}

#Preview("Readout", traits: .sizeThatFitsLayout) {
    ReadoutDemo().preferredColorScheme(.dark)
}

#Preview("Readout · Light", traits: .sizeThatFitsLayout) {
    ReadoutDemo().preferredColorScheme(.light)
}
