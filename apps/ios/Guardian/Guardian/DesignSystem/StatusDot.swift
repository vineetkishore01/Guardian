//
//  StatusDot.swift
//  Guardian
//
//  A small state dot. When `pulse` changes (for example, the frame counter)
//  it gives one short pulse plus an expanding halo. Nothing animates
//  continuously, and nothing animates under Reduce Motion.
//

import SwiftUI

struct StatusDot<Trigger: Equatable>: View {
    var severity: Severity
    var pulse: Trigger
    var size: CGFloat = 10

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var haloScale: CGFloat = 1
    @State private var haloOpacity: Double = 0

    var body: some View {
        ZStack {
            Circle()
                .fill(severity.color)
                .scaleEffect(haloScale)
                .opacity(haloOpacity)
            Image(systemName: "circle.fill")
                .resizable()
                .foregroundStyle(severity.color)
                .symbolEffect(.pulse.wholeSymbol, options: .nonRepeating, value: pulse)
                .symbolEffectsRemoved(reduceMotion)
        }
        .frame(width: size, height: size)
        .onChange(of: pulse) {
            guard !reduceMotion else { return }
            haloScale = 1
            haloOpacity = 0.55
            withAnimation(.easeOut(duration: 0.9)) {
                haloScale = 2.6
                haloOpacity = 0
            }
        }
        .accessibilityHidden(true)
    }
}

extension StatusDot where Trigger == Int {
    /// A static dot that never pulses.
    init(severity: Severity, size: CGFloat = 10) {
        self.init(severity: severity, pulse: 0, size: size)
    }
}

private struct StatusDotDemo: View {
    @State private var tick = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            ForEach(Severity.allCases, id: \.self) { severity in
                HStack(spacing: Spacing.s) {
                    StatusDot(severity: severity, pulse: tick)
                    Text(severity.rawValue.capitalized)
                }
            }
            Button("Pulse") { tick += 1 }
                .tint(.guardian.brand)
        }
        .padding()
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                tick += 1
            }
        }
    }
}

#Preview("StatusDot", traits: .sizeThatFitsLayout) {
    StatusDotDemo()
        .background(Color.guardian.background)
        .preferredColorScheme(.dark)
}

#Preview("StatusDot · Light", traits: .sizeThatFitsLayout) {
    StatusDotDemo()
        .background(Color.guardian.background)
        .preferredColorScheme(.light)
}
