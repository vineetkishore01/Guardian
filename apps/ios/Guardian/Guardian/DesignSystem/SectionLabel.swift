//
//  SectionLabel.swift
//  Guardian
//
//  A quiet uppercase label that introduces a group of content.
//

import SwiftUI

struct SectionLabel: View {
    var title: String
    var systemImage: String?

    init(_ title: String, systemImage: String? = nil) {
        self.title = title
        self.systemImage = systemImage
    }

    var body: some View {
        HStack(spacing: 5) {
            if let systemImage {
                Image(systemName: systemImage)
                    .imageScale(.small)
            }
            Text(title.uppercased())
                .tracking(0.8)
        }
        .font(.sectionLabel)
        .foregroundStyle(.guardian.mutedForeground)
        .accessibilityAddTraits(.isHeader)
    }
}

#Preview("SectionLabel", traits: .sizeThatFitsLayout) {
    VStack(alignment: .leading, spacing: Spacing.m) {
        SectionLabel("System")
        SectionLabel("Connection", systemImage: "antenna.radiowaves.left.and.right")
    }
    .padding()
    .background(Color.guardian.background)
    .preferredColorScheme(.dark)
}

#Preview("SectionLabel · Light", traits: .sizeThatFitsLayout) {
    SectionLabel("Housekeeping", systemImage: "trash")
        .padding()
        .background(Color.guardian.background)
        .preferredColorScheme(.light)
}
