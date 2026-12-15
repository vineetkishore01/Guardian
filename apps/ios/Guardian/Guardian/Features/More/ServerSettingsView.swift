//
//  ServerSettingsView.swift
//  Guardian
//
//  The server-side settings a phone can sensibly change: title, refresh
//  interval, alert threshold and cooldown, ephemeral Compose projects, and the
//  write-only alert credentials (never shown; blank keeps what is stored).
//

import SwiftUI

struct ServerSettingsView: View {
    @Environment(ServerStore.self) private var servers
    @Environment(ActionCenter.self) private var actions
    @Environment(\.dismiss) private var dismiss

    @State private var settings: API.DashboardSettings?
    @State private var title = ""
    @State private var refresh = 5.0
    @State private var minSeverity: API.AlertMinSeverity = .warn
    @State private var cooldown = 60.0
    @State private var ephemeral = ""
    @State private var telegramToken = ""
    @State private var telegramChat = ""
    @State private var whatsappPhone = ""
    @State private var whatsappKey = ""
    @State private var loadError: GuardianError?

    var body: some View {
        Form {
            if let loadError {
                Label(loadError.message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.guardian.crit)
            }
            if settings != nil {
                Section("Dashboard") {
                    TextField("Title", text: $title)
                    Stepper("Refresh every \(Int(refresh)) s", value: $refresh, in: 2...300, step: refresh < 10 ? 1 : 5)
                }
                Section {
                    Picker("Notify on", selection: $minSeverity) {
                        Text("Warnings and critical").tag(API.AlertMinSeverity.warn)
                        Text("Critical only").tag(API.AlertMinSeverity.crit)
                    }
                    Picker("Repeat after", selection: $cooldown) {
                        Text("15 minutes").tag(15.0)
                        Text("1 hour").tag(60.0)
                        Text("4 hours").tag(240.0)
                        Text("24 hours").tag(1440.0)
                    }
                    TextField("Ephemeral projects, e.g. cms-pr*", text: $ephemeral)
                        .font(.technicalBody)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Alerts")
                } footer: {
                    Text("Containers in ephemeral Compose projects (comma-separated, * is a wildcard) are shown but never alert.")
                }
                Section {
                    SecureField(settings?.alertTelegramConfigured == true ? "Bot token (set)" : "Bot token", text: $telegramToken)
                    TextField(settings?.alertTelegramConfigured == true ? "Chat id (set)" : "Chat id", text: $telegramChat)
                        .keyboardType(.numbersAndPunctuation)
                } header: {
                    Text("Telegram")
                } footer: {
                    Text("Stored values are never shown. Leave blank to keep them.")
                }
                Section("WhatsApp (CallMeBot)") {
                    TextField(settings?.alertWhatsappConfigured == true ? "Phone (set)" : "Phone with country code", text: $whatsappPhone)
                        .keyboardType(.phonePad)
                    SecureField(settings?.alertWhatsappConfigured == true ? "API key (set)" : "API key", text: $whatsappKey)
                }
            }
        }
        .overlay { if settings == nil && loadError == nil { ProgressView() } }
        .navigationTitle("Server settings")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { Task { await save() } }.disabled(settings == nil)
            }
        }
        .task { await load() }
    }

    private func load() async {
        guard let client = servers.client() else { return }
        do {
            let s = try await client.config().settings
            settings = s
            title = s.title
            refresh = s.refreshIntervalSec
            minSeverity = s.alertMinSeverity ?? .warn
            cooldown = s.alertCooldownMinutes ?? 60
            ephemeral = (s.ephemeralProjectPatterns ?? []).joined(separator: ", ")
        } catch {
            loadError = GuardianError(error)
        }
    }

    private func save() async {
        /// Blank means "keep" for write-only fields, so only typed values are sent.
        func secret(_ s: String) -> String? { s.isEmpty ? nil : s }
        let patch = API.SettingsUpdateRequest(
            alertCooldownMinutes: cooldown,
            alertMinSeverity: minSeverity,
            alertTelegramBotToken: secret(telegramToken),
            alertTelegramChatId: secret(telegramChat),
            alertWhatsappApiKey: secret(whatsappKey),
            alertWhatsappPhone: secret(whatsappPhone),
            ephemeralProjectPatterns: ephemeral.split(whereSeparator: { $0 == "," || $0 == " " }).map(String.init).filter { !$0.isEmpty },
            refreshIntervalSec: refresh,
            title: title
        )
        let saved = await actions.run("Save settings", success: { (_: API.UserConfigStore) in "Settings saved" }) {
            try await $0.updateSettings(patch)
        }
        if saved != nil { dismiss() }
    }
}

// MARK: - Power

struct PowerView: View {
    @Environment(ServerStore.self) private var servers
    @Environment(ActionCenter.self) private var actions
    @State private var capability: API.PowerCapability?
    @State private var action: API.PowerAction = .reboot
    @State private var typed = ""
    @State private var issued: API.PowerActionResponse?

    var body: some View {
        Form {
            if let capability {
                if capability.enabled {
                    Section {
                        Picker("Action", selection: $action) {
                            Text("Reboot").tag(API.PowerAction.reboot)
                            Text("Shut down").tag(API.PowerAction.shutdown)
                        }
                        .pickerStyle(.segmented)
                    } footer: {
                        Text(action == .reboot
                             ? "Containers with a restart policy come back automatically. Guardian is unreachable until the host finishes booting."
                             : "Every container stops. Someone has to power the machine on again physically.")
                    }
                    Section {
                        TextField(capability.confirmationPhrase, text: $typed)
                            .font(.technicalBody)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } header: {
                        Text("Type \(capability.confirmationPhrase) to confirm")
                    }
                    Section {
                        SlideToConfirm(
                            title: "Slide to \(action == .reboot ? "reboot" : "shut down") \(capability.confirmationPhrase)",
                            enabled: typed.trimmingCharacters(in: .whitespaces) == capability.confirmationPhrase && issued == nil
                        ) {
                            Task { await perform(capability.confirmationPhrase) }
                        }
                        .listRowInsets(EdgeInsets())
                    }
                    if let issued {
                        Section {
                            Label("\(issued.action == .reboot ? "Reboot" : "Shutdown") issued via \(issued.mechanism).", systemImage: Severity.ok.symbol)
                                .foregroundStyle(.guardian.ok)
                        }
                    }
                } else {
                    Section {
                        Label(capability.reason ?? "Power controls are disabled on this server.", systemImage: "power")
                            .foregroundStyle(.guardian.mutedForeground)
                    }
                }
            }
        }
        .overlay { if capability == nil { ProgressView() } }
        .navigationTitle("Power")
        .task { capability = try? await servers.client()?.powerCapability() }
    }

    private func perform(_ phrase: String) async {
        let chosen = action
        issued = await actions.run(chosen == .reboot ? "Reboot the server" : "Shut down the server", destructive: true) {
            try await $0.power(chosen, confirmation: phrase)
        }
    }
}

/// A full-width red slider, so a power action can't be triggered by a stray tap.
struct SlideToConfirm: View {
    var title: String
    var enabled: Bool
    var action: () -> Void

    @State private var offset: CGFloat = 0
    @State private var passedThreshold = false
    private let knob: CGFloat = 52

    var body: some View {
        GeometryReader { geo in
            let travel = geo.size.width - knob - 8
            ZStack(alignment: .leading) {
                Capsule().fill(enabled ? Color.guardian.critSoft : Color.guardian.card)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(enabled ? Color.guardian.crit : Color.guardian.mutedForeground)
                    .frame(maxWidth: .infinity)
                    .padding(.leading, knob)
                    .opacity(1 - offset / max(travel, 1))
                Circle()
                    .fill(enabled ? Color.guardian.crit : Color.guardian.border)
                    .overlay(Image(systemName: "power").font(.title3.weight(.bold)).foregroundStyle(.white))
                    .frame(width: knob, height: knob)
                    .offset(x: 4 + offset)
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                guard enabled else { return }
                                offset = min(max(0, value.translation.width), travel)
                                let past = offset >= travel * 0.95
                                if past != passedThreshold {
                                    passedThreshold = past
                                    if past { Haptics.rigid() }
                                }
                            }
                            .onEnded { _ in
                                if passedThreshold { action() }
                                withAnimation(.snappy) { offset = 0 }
                                passedThreshold = false
                            }
                    )
            }
        }
        .frame(height: 60)
        .padding(4)
        .accessibilityElement()
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if enabled { action() } }
    }
}
