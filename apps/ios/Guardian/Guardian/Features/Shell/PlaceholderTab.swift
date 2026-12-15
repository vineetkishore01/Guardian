//
//  PlaceholderTab.swift
//  Guardian
//
//  Stand-in for tabs whose screens arrive in later milestones.
//

import SwiftUI

struct PlaceholderTab: View {
    var title: String
    var systemImage: String
    var message: String
    var milestone: String

    var body: some View {
        NavigationStack {
            ContentUnavailableView {
                Label(title, systemImage: systemImage)
                    .foregroundStyle(.guardian.foreground)
            } description: {
                VStack(spacing: Spacing.m) {
                    Text(message)
                        .foregroundStyle(.guardian.mutedForeground)
                    SeverityCapsule("Coming in \(milestone)", severity: .neutral, systemImage: "hammer")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.guardian.background.ignoresSafeArea())
            .navigationTitle(title)
        }
    }
}

#Preview("Placeholder") {
    PlaceholderTab(
        title: "Containers",
        systemImage: "shippingbox",
        message: "Your container fleet, grouped and searchable, with restart and logs.",
        milestone: "M3"
    )
    .preferredColorScheme(.dark)
}
