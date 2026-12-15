//
//  RootView.swift
//  Guardian
//
//  Onboarding until a server profile exists, then the five-tab shell.
//  Owns the stream lifecycle (open on `.active`, close on `.background`), the
//  topics each tab needs, the unlock sheet and toasts, and `guardian://pair`
//  links opened by the system Camera.
//

import SwiftUI

/// Cross-tab navigation, e.g. the Fleet KPI opening Containers filtered to attention.
@Observable
@MainActor
final class AppRouter {
    enum Tab: Hashable { case glance, containers, storage, network, more }

    var tab: Tab = .glance
    var containerFilter: ContainerFilter = .all
    /// A pairing link that arrived while a server is already set up.
    var pendingLink: PairingLink?

    func showContainers(_ filter: ContainerFilter) {
        containerFilter = filter
        tab = .containers
    }
}

struct RootView: View {
    @Environment(ServerStore.self) private var servers
    @Environment(TelemetryStore.self) private var telemetry
    @Environment(ActionCenter.self) private var actions
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    @State private var launchLink: PairingLink?

    var body: some View {
        Group {
            if servers.profile != nil {
                MainTabView()
            } else {
                NavigationStack {
                    OnboardingView(initialLink: launchLink) { profile, token in
                        servers.save(profile)
                        if let token { servers.storeToken(token) }
                    }
                }
                .id(launchLink?.serverURL)
            }
        }
        .animation(.default, value: servers.profile)
        .onChange(of: servers.profile, initial: true) {
            telemetry.configure(profile: servers.profile)
            // Inactive (an alert, Control Center) still shows the screen; only background stops.
            if scenePhase != .background { telemetry.start() }
        }
        .onChange(of: scenePhase) {
            if scenePhase == .background { telemetry.stop() } else { telemetry.start() }
        }
        .onOpenURL { url in
            guard let link = PairingLink(url: url) else { return }
            if servers.profile == nil {
                launchLink = link
            } else {
                router.pendingLink = link
            }
        }
        .sheet(item: Binding(get: { actions.unlockRequest }, set: { if $0 == nil { actions.finishUnlock(paired: false) } })) { request in
            UnlockControlsSheet(reason: request.reason) { paired in
                actions.finishUnlock(paired: paired)
            }
            .presentationDetents([.large])
        }
        .sheet(item: Binding(get: { router.pendingLink.map(IdentifiedLink.init) }, set: { if $0 == nil { router.pendingLink = nil } })) { item in
            PairingLinkSheet(link: item.link) { router.pendingLink = nil }
        }
        .overlay(alignment: .bottom) {
            if let toast = actions.toast {
                ToastView(toast: toast) { actions.dismissToast() }
                    .padding(.bottom, 64)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: actions.toast)
    }
}

private struct IdentifiedLink: Identifiable {
    var link: PairingLink
    var id: String { link.serverURL.absoluteString + (link.code ?? "") }
}

/// A pairing link scanned with the Camera while a server is already set up:
/// pair this one, or switch to the server it names.
private struct PairingLinkSheet: View {
    var link: PairingLink
    var onDone: () -> Void

    @Environment(ServerStore.self) private var servers
    @State private var error: GuardianError?
    @State private var working = false

    private var isSameServer: Bool { servers.profile?.baseURL == link.serverURL }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(link.serverURL.absoluteString).technicalStyle()
                } header: {
                    Text(isSameServer ? "Pair with your server" : "Switch to this server")
                } footer: {
                    Text(isSameServer
                         ? "This phone will be able to restart containers, change settings and use power controls."
                         : "You are connected to \(servers.profile?.baseURL.absoluteString ?? "another server"). Switching replaces it.")
                }
                if let error {
                    Section { Label(error.message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.guardian.crit) }
                }
                Section {
                    Button {
                        Task { await go() }
                    } label: {
                        HStack {
                            Text(isSameServer ? "Pair this phone" : "Switch and pair")
                            Spacer()
                            if working { ProgressView() }
                        }
                    }
                    .disabled(working || link.code == nil)
                }
            }
            .navigationTitle("Pairing link")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onDone) } }
        }
    }

    private func go() async {
        guard let code = link.code else { return }
        working = true
        defer { working = false }
        do {
            let meta = try await GuardianClient(baseURL: link.serverURL).meta()
            let token = try await Pairer.pair(serverURL: link.serverURL, code: code, name: Pairer.deviceName)
            servers.save(ServerProfile(name: meta.hostname, baseURL: link.serverURL, instanceId: meta.instanceId))
            servers.storeToken(token)
            Haptics.success()
            onDone()
        } catch {
            self.error = GuardianError(error)
        }
    }
}

struct MainTabView: View {
    @Environment(TelemetryStore.self) private var telemetry
    @Environment(AppRouter.self) private var router

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.tab) {
            GlanceView()
                .tabItem { Label("Glance", systemImage: "gauge.with.dots.needle.33percent") }
                .badge(activeProblemCount)
                .tag(AppRouter.Tab.glance)

            ContainersView()
                .tabItem { Label("Containers", systemImage: "shippingbox") }
                .badge(flaggedCount)
                .tag(AppRouter.Tab.containers)

            StorageView()
                .tabItem { Label("Storage", systemImage: "internaldrive") }
                .tag(AppRouter.Tab.storage)

            NetworkView()
                .tabItem { Label("Network", systemImage: "globe") }
                .badge(servicesDown)
                .tag(AppRouter.Tab.network)

            MoreView()
                .tabItem { Label("More", systemImage: "ellipsis") }
                .tag(AppRouter.Tab.more)
        }
        .onChange(of: router.tab, initial: true) {
            telemetry.setScreenTopics(Self.topics(for: router.tab))
        }
    }

    /// Beyond `summary` and `problems`, which every screen gets.
    static func topics(for tab: AppRouter.Tab) -> Set<LiveTopic> {
        switch tab {
        case .glance: [.host]
        case .containers: [.containers]
        case .storage: [.storage]
        case .network: [.network, .routers]
        case .more: []
        }
    }

    private var activeProblemCount: Int { telemetry.problems.filter { $0.muted != true }.count }
    private var flaggedCount: Int { Int(telemetry.summary?.glance.fleet.flagged ?? 0) }
    private var servicesDown: Int { telemetry.network?.probes.filter { $0.status == .down }.count ?? 0 }
}

#Preview("Shell") {
    let servers = ServerStore(defaults: UserDefaults(suiteName: "preview.shell")!)
    MainTabView()
        .environment(servers)
        .environment(TelemetryStore.preview())
        .environment(ActionCenter(servers: servers))
        .environment(AppRouter())
        .tint(.guardian.brand)
        .preferredColorScheme(.dark)
}
