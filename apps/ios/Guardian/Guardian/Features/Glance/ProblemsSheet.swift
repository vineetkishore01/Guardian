//
//  ProblemsSheet.swift
//  Guardian
//
//  Everything Core says is wrong, grouped by scope, worst first, each with the
//  action that fits it. Muted problems (alerts off, snoozed, ephemeral
//  projects) are listed last: visible, but they never page anyone.
//

import SwiftUI

struct ProblemsSheet: View {
    @Environment(TelemetryStore.self) private var telemetry
    @Environment(ActionCenter.self) private var actions
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss

    private static let scopes: [(API.Problem.Scope, String)] = [
        (.host, "Host"), (.disk, "Storage"), (.container, "Containers"), (.probe, "Services"),
    ]

    var body: some View {
        NavigationStack {
            List {
                if telemetry.problems.isEmpty {
                    ContentUnavailableView("Nothing needs attention", systemImage: Severity.ok.symbol)
                        .listRowBackground(Color.clear)
                }
                ForEach(Self.scopes, id: \.0) { scope, title in
                    let items = telemetry.problems.filter { $0.scope == scope && $0.muted != true }
                    if !items.isEmpty {
                        Section(title) {
                            ForEach(items, id: \.id) { row($0) }
                        }
                    }
                }
                let other = telemetry.problems.filter { problem in
                    problem.muted != true && !Self.scopes.contains { $0.0 == problem.scope }
                }
                if !other.isEmpty {
                    Section("Other") { ForEach(other, id: \.id) { row($0) } }
                }
                let muted = telemetry.problems.filter { $0.muted == true }
                if !muted.isEmpty {
                    Section {
                        ForEach(muted, id: \.id) { row($0) }
                    } header: {
                        Text("Muted")
                    } footer: {
                        Text("Alerts are off, snoozed or the container belongs to an ephemeral project. These never send a Telegram or WhatsApp alert.")
                    }
                }
            }
            .navigationTitle("Problems")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    @ViewBuilder
    private func row(_ problem: API.Problem) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: Self.symbol(for: problem))
                .foregroundStyle(problem.muted == true ? .guardian.mutedForeground : problem.severity.tone.color)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(problem.label).font(.subheadline.weight(.semibold))
                Text(problem.detail)
                    .font(.footnote)
                    .foregroundStyle(.guardian.mutedForeground)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(problem.severity == .crit ? "Critical" : "Warning"): \(problem.label). \(problem.detail)")
        .swipeActions(edge: .trailing) { actionsFor(problem) }
        .contextMenu { actionsFor(problem) }
    }

    @ViewBuilder
    private func actionsFor(_ problem: API.Problem) -> some View {
        switch problem.scope {
        case .container:
            if let name = problem.container {
                Button {
                    Task {
                        await actions.run("Restart \(name)", subject: name, success: { (_: API.ContainerActionResponse) in "Restarted \(name)" }) {
                            try await $0.perform(.restart, container: name)
                        }
                    }
                } label: { Label("Restart", systemImage: "arrow.clockwise") }
                .tint(.guardian.brand)

                if problem.muted != true {
                    Button {
                        Task {
                            let until = Date().addingTimeInterval(24 * 3600).timeIntervalSince1970 * 1000
                            await actions.run("Mute \(name)", success: { (_: API.UserConfigStore) in "Muted \(name) for 24 hours" }) {
                                try await $0.updateOverride(name: name, API.ContainerOverrideUpdate(alertsOff: false, mutedUntil: until))
                            }
                        }
                    } label: { Label("Mute 24 h", systemImage: "bell.slash") }
                    .tint(.guardian.mutedForeground)
                }

                Button {
                    dismiss()
                    router.showContainers(.attention)
                } label: { Label("Show container", systemImage: "shippingbox") }
            }
        case .disk:
            Button {
                dismiss()
                router.tab = .storage
            } label: { Label("Open Storage", systemImage: "internaldrive") }
        case .probe:
            Button {
                dismiss()
                router.tab = .network
            } label: { Label("Open Network", systemImage: "globe") }
        default:
            EmptyView()
        }
    }

    static func symbol(for problem: API.Problem) -> String {
        switch problem.scope {
        case .host:
            if problem.id.contains("temp") { return "thermometer.high" }
            if problem.id.contains("memory") || problem.id.contains("swap") { return "memorychip" }
            if problem.id.contains("battery") { return "battery.25" }
            return "cpu"
        case .disk: return "internaldrive"
        case .container: return "shippingbox"
        case .probe: return "network.slash"
        case .unrecognized: return "exclamationmark.triangle"
        }
    }
}
