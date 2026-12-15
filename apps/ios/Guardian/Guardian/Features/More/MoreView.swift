//
//  MoreView.swift
//  Guardian
//
//  For now: the server profile (edit or reset) and the appearance setting.
//  Processes, logs, settings and power arrive in M6.
//

import SwiftUI

struct MoreView: View {
    @Environment(ServerStore.self) private var servers
    @Environment(TelemetryStore.self) private var telemetry
    @AppStorage(AppearancePreference.storageKey) private var appearance: AppearancePreference = .dark

    @State private var isEditingServer = false
    @State private var isConfirmingReset = false

    var body: some View {
        NavigationStack {
            List {
                Section("Server") {
                    if let profile = servers.profile {
                        Button {
                            isEditingServer = true
                        } label: {
                            HStack(spacing: Spacing.m) {
                                Image(systemName: "server.rack")
                                    .font(.title3)
                                    .foregroundStyle(.guardian.mutedForeground)
                                    .frame(width: 28)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(profile.name)
                                        .foregroundStyle(.guardian.foreground)
                                    Text(profile.baseURL.absoluteString).technicalStyle()
                                }
                                Spacer()
                                StatusDot(severity: telemetry.connection.isLive ? .ok : .neutral)
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .accessibilityHint("Edit the server address")
                    }
                    Button("Reset server", role: .destructive) {
                        isConfirmingReset = true
                    }
                    .foregroundStyle(.guardian.crit)
                }
                .listRowBackground(Color.guardian.card)

                Section("Appearance") {
                    Picker("Theme", selection: $appearance) {
                        ForEach(AppearancePreference.allCases) { option in
                            Text(option.label).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                .listRowBackground(Color.guardian.card)

                Section {
                    LabeledContent("Version", value: Self.versionString)
                } footer: {
                    Text("Processes, Guardian logs, settings and power controls arrive in a later update.")
                }
                .listRowBackground(Color.guardian.card)
            }
            .scrollContentBackground(.hidden)
            .background(Color.guardian.background.ignoresSafeArea())
            .navigationTitle("More")
            .sheet(isPresented: $isEditingServer) {
                NavigationStack {
                    OnboardingView(
                        initialAddress: servers.profile?.baseURL.absoluteString ?? "",
                        isEditing: true,
                        onComplete: { profile in
                            servers.save(profile)
                            isEditingServer = false
                        },
                        onCancel: { isEditingServer = false }
                    )
                }
            }
            .confirmationDialog(
                "Reset server?",
                isPresented: $isConfirmingReset,
                titleVisibility: .visible
            ) {
                Button("Reset", role: .destructive) { servers.reset() }
            } message: {
                Text("Guardian will forget this server and return to setup.")
            }
        }
    }

    private static var versionString: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}

#Preview("More") {
    let servers = ServerStore(defaults: UserDefaults(suiteName: "preview.more")!)
    servers.save(ServerProfile(name: "homelab", baseURL: URL(string: "http://192.168.1.10:3001")!))
    return MoreView()
        .environment(servers)
        .environment(TelemetryStore.preview())
        .preferredColorScheme(.dark)
}
