//
//  Sparkline.swift
//  Guardian
//
//  A tiny trend line: no axes, no legend, no grid. The fill gradient stays
//  within the series colour.
//

import Charts
import SwiftUI

struct Sparkline: View {
    var values: [Double]
    var tint: Color = .guardian.viz1
    var showsArea = true
    /// Fixes the vertical range (e.g. 0...100 for percentages). `nil` fits the data.
    var range: ClosedRange<Double>?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var points: [(index: Int, value: Double)] {
        values.enumerated().map { ($0.offset, $0.element) }
    }

    private var domain: ClosedRange<Double> {
        if let range { return range }
        let low = values.min() ?? 0
        let high = values.max() ?? 1
        return low == high ? (low - 1)...(high + 1) : low...high
    }

    var body: some View {
        Chart(points, id: \.index) { point in
            if showsArea {
                AreaMark(
                    x: .value("Sample", point.index),
                    yStart: .value("Floor", domain.lowerBound),
                    yEnd: .value("Value", point.value)
                )
                .interpolationMethod(.monotone)
                .foregroundStyle(
                    LinearGradient(
                        colors: [tint.opacity(0.28), tint.opacity(0)],
                        startPoint: .top, endPoint: .bottom
                    )
                )
            }
            LineMark(
                x: .value("Sample", point.index),
                y: .value("Value", point.value)
            )
            .interpolationMethod(.monotone)
            .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            .foregroundStyle(tint)
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .chartYScale(domain: domain)
        .chartXScale(domain: 0...max(1, values.count - 1))
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: values)
        .accessibilityHidden(true)
    }
}

private let sampleSeries: [Double] = [3.2, 4.1, 3.8, 5.6, 7.9, 6.2, 5.1, 4.4, 6.8, 9.2, 8.1, 5.6, 4.9, 5.2, 6.0]

#Preview("Sparkline", traits: .sizeThatFitsLayout) {
    VStack(spacing: Spacing.m) {
        Sparkline(values: sampleSeries).frame(height: 40)
        Sparkline(values: sampleSeries.reversed(), tint: .guardian.viz2, showsArea: false).frame(height: 40)
        Sparkline(values: sampleSeries, tint: .guardian.io, range: 0...100).frame(height: 40)
    }
    .padding()
    .frame(width: 240)
    .background(Color.guardian.card)
    .preferredColorScheme(.dark)
}

#Preview("Sparkline · Light", traits: .sizeThatFitsLayout) {
    Sparkline(values: sampleSeries)
        .frame(width: 200, height: 40)
        .padding()
        .background(Color.guardian.card)
        .preferredColorScheme(.light)
}
