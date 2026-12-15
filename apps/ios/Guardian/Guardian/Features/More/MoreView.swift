//
//  MoreView.swift
//  Guardian
//
//  Server (connection, pairing, switch), tools (processes, Guardian's own
//  log, devices, settings, power) and app preferences.
//

import SwiftUI

struct MoreView: View {
    @Environment(ServerStore.self) private var servers
    @Environment(TelemetryStore.self) private var telemetry
    @Environment(ActionCenter.self) private var actions
    @AppStorage(AppearancePreference.storageKey) private var appearance: AppearancePreference = .dark
    @AppStorage(ActionCenter.biometricsKey) private var requireBiometrics = true
    @State private var editingServer = false
    @State private var confirmDisconnect = false

    var body: some View {
        NavigationStack {
            List {
                serverSection
                Section("Tools") {
                    NavigationLink { ProcessesView() } label: { Label("Processes", systemImage: "list.bullet.rectangle") }
                    NavigationLink { GuardianLogsView() } label: { Label("Guardian log", systemImage: "doc.text.magnifyingglass") }
                    NavigationLink { DevicesView() } label: { Label("Paired devices", systemImage: "iphone.and.arrow.forward") }
                    NavigationLink { ServerSettingsView() } label: { Label("Server settings", systemImage: "slider.horizontal.3") }
                    if telemetry.meta?.capabilities.power ?? false {
                        NavigationLink { PowerView() } label: { Label("Power", systemImage: "power") }
                    }
                }
                Section {
                    Picker("Appearance", selection: $appearance) {
                        ForEach(AppearancePreference.allCases) { Text($0.label).tag($0) }
                    }
                    Toggle("Face ID for stop, update, prune and power", isOn: $requireBiometrics)
                } header: {
                    Text("App")
                } footer: {
                    Text("Guardian \(Bundle.main.shortVersion) · API level \(API.level)")
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color.guardian.background.ignoresSafeArea())
            .navigationTitle("More")
            .sheet(isPresented: $editingServer) {
                NavigationStack {
                    OnboardingView(
                        initialAddress: servers.profile?.baseURL.absoluteString ?? "",
                        isEditing: true,
                        onComplete: { profile, token in
                            servers.save(profile)
                            if let token { servers.storeToken(token) }
                            editingServer = false
                        },
                        onCancel: { editingServer = false }
                    )
                }
            }
            .confirmationDialog("Disconnect from this server?", isPresented: $confirmDisconnect, titleVisibility: .visible) {
                Button("Disconnect", role: .destructive) { servers.reset() }
            } message: {
                Text("This phone forgets the address and its pairing. The server keeps running.")
            }
        }
    }

    private var serverSection: some View {
        Section {
            if let profile = servers.profile {
                HStack(spacing: 12) {
                    StatusDot(severity: telemetry.connection.isLive ? .ok : .neutral, pulse: telemetry.tick)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(telemetry.hostname ?? profile.name).font(.headline)
                        Text(profile.baseURL.absoluteString).technicalStyle()
                        if let meta = telemetry.meta {
                            Text("Guardian \(meta.version) · API level \(Int(meta.apiLevel))")
                                .font(.caption)
                                .foregroundStyle(.guardian.mutedForeground)
                        }
                    }
                }
                if let meta = telemetry.meta, Int(meta.apiLevel) > API.level {
                    Label("The server uses a newer API than this app. Update the app for full support.", systemImage: "arrow.up.circle")
                        .font(.footnote)
                        .foregroundStyle(.guardian.warn)
                }
            }
            controlsRow
            Button("Switch server…") { editingServer = true }
            Button("Disconnect", role: .destructive) { confirmDisconnect = true }
        } header: {
            Text("Server")
        }
    }

    @ViewBuilder
    private var controlsRow: some View {
        if telemetry.meta?.capabilities.controlAuth == false {
            Label("Controls unprotected (GUARDIAN_CONTROL_AUTH=off)", systemImage: "lock.open.trianglebadge.exclamationmark")
                .foregroundStyle(.guardian.warn)
        } else if servers.isPaired {
            Label("Controls unlocked on this phone", systemImage: "lock.open")
                .foregroundStyle(.guardian.ok)
        } else {
            Button {
                actions.unlockRequest = ActionCenter.UnlockRequest(reason: "Pair this phone")
            } label: {
                Label("Pair to unlock controls", systemImage: "lock")
            }
        }
    }
}

extension Bundle {
    var shortVersion: String { infoDictionary?["CFBundleShortVersionString"] as? String ?? "?" }
}

// MARK: - Processes

struct ProcessesView: View {
    @Environment(ServerStore.self) private var servers
    @State private var sort: API.ProcessSort = .cpu
    @State private var search = ""
    @State private var processes: [API.ProcessItem] = []
    @State private var error: GuardianError?

    var body: some View {
        List {
            Picker("Sort", selection: $sort) {
                Text("CPU").tag(API.ProcessSort.cpu)
                Text("Memory").tag(API.ProcessSort.mem)
                Text("Network").tag(API.ProcessSort.net)
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            if let error {
                Label(error.message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.guardian.crit)
            }
            ForEach(Array(processes.enumerated()), id: \.offset) { _, p in
                ProcessRow(process: p, sort: sort)
            }
        }
        .overlay { if processes.isEmpty && error == nil { ProgressView() } }
        .navigationTitle("Processes")
        .searchable(text: $search, prompt: "Name or command")
        .task(id: "\(sort.rawValue)|\(search)") {
            // Auto-refresh every 5 s while visible.
            while !Task.isCancelled {
                await load()
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    private func load() async {
        guard let client = servers.client() else { return }
        do {
            processes = try await client.processes(sort: sort, limit: 50, search: search).processes
            error = nil
        } catch {
            let mapped = GuardianError(error)
            if mapped != .cancelled { self.error = mapped }
        }
    }
}

// MARK: - Guardian's own log

struct GuardianLogsView: View {
    @Environment(ServerStore.self) private var servers
    @State private var level: API.LogLevel? = .info
    @State private var scope: String?
    @State private var response: API.LogsResponse?
    @State private var error: GuardianError?

    var body: some View {
        List {
            if let error {
                Label(error.message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.guardian.crit)
            }
            ForEach(response?.entries.reversed() ?? [], id: \.id) { entry in
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(entry.level.rawValue.uppercased())
                            .font(.caption2.weight(.bold).monospaced())
                            .foregroundStyle(color(entry.level))
                        Text(entry.scope).technicalStyle()
                        Spacer()
                        if let date = Format.date(ms: entry.t) {
                            Text(date.formatted(date: .omitted, time: .standard)).font(.caption2.monospacedDigit()).foregroundStyle(.guardian.mutedForeground)
                        }
                    }
                    Text(entry.message).font(.footnote).textSelection(.enabled)
                }
            }
        }
        .overlay { if response == nil && error == nil { ProgressView() } }
        .navigationTitle("Guardian log")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Level", selection: $level) {
                        Text("All").tag(API.LogLevel?.none)
                        ForEach(API.LogLevel.allCases, id: \.self) { Text($0.rawValue.capitalized).tag(API.LogLevel?.some($0)) }
                    }
                    Picker("Scope", selection: $scope) {
                        Text("All scopes").tag(String?.none)
                        ForEach(response?.scopes ?? [], id: \.self) { Text($0).tag(String?.some($0)) }
                    }
                } label: { Image(systemName: "line.3.horizontal.decrease.circle") }
            }
        }
        .refreshable { await load() }
        .task(id: "\(level?.rawValue ?? "")|\(scope ?? "")") { await load() }
    }

    private func color(_ level: API.LogLevel) -> Color {
        switch level {
        case .error: .guardian.crit
        case .warn: .guardian.warn
        case .info: .guardian.brand
        default: .guardian.mutedForeground
        }
    }

    private func load() async {
        guard let client = servers.client() else { return }
        do {
            response = try await client.logs(level: level, scope: scope)
            error = nil
        } catch {
            let mapped = GuardianError(error)
            if mapped != .cancelled { self.error = mapped }
        }
    }
}

// MARK: - Devices

struct DevicesView: View {
    @Environment(ActionCenter.self) private var actions
    @Environment(ServerStore.self) private var servers
    @State private var devices: [API.Device]?

    var body: some View {
        List {
            ForEach(devices ?? [], id: \.id) { device in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(device.name).font(.subheadline.weight(.medium))
                        if device.current { Text("this phone").font(.caption).foregroundStyle(.guardian.mutedForeground) }
                    }
                    Text(detail(device)).font(.caption).foregroundStyle(.guardian.mutedForeground)
                }
                .swipeActions {
                    Button("Revoke", role: .destructive) { Task { await revoke(device) } }
                }
            }
            if devices?.isEmpty == true {
                Text("No devices are paired.").foregroundStyle(.guardian.mutedForeground)
            }
        }
        .overlay { if devices == nil { ProgressView() } }
        .navigationTitle("Paired devices")
        .refreshable { await load() }
        .task { await load() }
    }

    private func detail(_ d: API.Device) -> String {
        var parts = ["paired \(Format.date(ms: d.createdAt)?.formatted(.relative(presentation: .named)) ?? "")"]
        if let seen = Format.date(ms: d.lastSeenAt) { parts.append("last used \(seen.formatted(.relative(presentation: .named)))") }
        if let ip = d.lastIp { parts.append(ip) }
        return parts.joined(separator: " · ")
    }

    private func load() async {
        // Listing devices needs pairing (it shows IPs); ActionCenter asks if needed.
        devices = await actions.run("View paired devices") { try await $0.devices() }?.devices ?? devices ?? []
    }

    private func revoke(_ device: API.Device) async {
        let id = device.id
        let ok = await actions.run("Revoke \(device.name)", success: { (_: API.OkResponse) in "Revoked \(device.name)" }) {
            try await $0.revokeDevice(id: id)
        }
        if ok != nil {
            if device.current { servers.forgetToken() }
            await load()
        }
    }
}
