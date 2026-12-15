//
//  ToastView.swift
//  Guardian
//
//  A short confirmation or failure line above the tab bar. Tap to dismiss.
//

import SwiftUI

struct ToastView: View {
    var toast: ActionCenter.Toast
    var onDismiss: () -> Void

    var body: some View {
        Label(toast.message, systemImage: toast.isError ? Severity.crit.symbol : Severity.ok.symbol)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.guardian.foreground)
            .labelStyle(ToastLabelStyle(tint: toast.isError ? .guardian.crit : .guardian.ok))
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, 12)
            .background(Color.guardian.elevated, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.guardian.border, lineWidth: 0.5))
            .shadow(color: .black.opacity(0.3), radius: 12, y: 4)
            .padding(.horizontal, Spacing.m)
            .onTapGesture(perform: onDismiss)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Dismiss")
    }
}

private struct ToastLabelStyle: LabelStyle {
    var tint: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: Spacing.s) {
            configuration.icon.foregroundStyle(tint)
            configuration.title.lineLimit(3)
        }
    }
}
