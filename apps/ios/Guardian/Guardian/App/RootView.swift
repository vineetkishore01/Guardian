//
//  RootView.swift
//  Guardian
//
//  Onboarding until a server profile exists, then the five-tab shell.
//  Owns the stream lifecycle: open on `.active`, close on `.background`.
//

import SwiftUI

struct RootView: View {
    @Environment(ServerStore.self) private var servers
    @Environment(TelemetryStore.self) private var telemetry
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if servers.profile != nil {
                MainTabView()
            } else {
                NavigationStack {
                    OnboardingView { profile in
                        servers.save(profile)
                    }
                }
            }
        }
        .animation(.default, value: servers.profile)
        .onChange(of: servers.profile, initial: true) {
            telemetry.configure(profile: servers.profile)
            if scenePhase == .active { telemetry.start() }
        }
        .onChange(of: scenePhase) {
            switch scenePhase {
            case .active: telemetry.start()
            case .background: telemetry.stop()
            default: break
            }
        }
    }
}

struct MainTabView: View {
    enum Tab: Hashable { case glance, containers, storage, network, more }

    @State private var selection: Tab = .glance

    var body: some View {
        TabView(selection: $selection) {
            GlanceConsoleView()
                .tabItem { Label("Glance", systemImage: "gauge.with.dots.needle.33percent") }
                .tag(Tab.glance)

            PlaceholderTab(
                title: "Containers",
                systemImage: "shippingbox",
                message: "Your container fleet, grouped and searchable, with restart, logs and health.",
                milestone: "M3"
            )
            .tabItem { Label("Containers", systemImage: "shippingbox") }
            .tag(Tab.containers)

            PlaceholderTab(
                title: "Storage",
                systemImage: "internaldrive",
                message: "Volumes and fill trends, physical disks with SMART health, and reclaimable space.",
                milestone: "M4"
            )
            .tabItem { Label("Storage", systemImage: "internaldrive") }
            .tag(Tab.storage)

            PlaceholderTab(
                title: "Network",
                systemImage: "globe",
                message: "WAN, speed tests, service probes and your router fleet.",
                milestone: "M5"
            )
            .tabItem { Label("Network", systemImage: "globe") }
            .tag(Tab.network)

            MoreView()
                .tabItem { Label("More", systemImage: "ellipsis") }
                .tag(Tab.more)
        }
    }
}

#Preview("Shell") {
    MainTabView()
        .environment(ServerStore(defaults: UserDefaults(suiteName: "preview.shell")!))
        .environment(TelemetryStore.preview())
        .tint(.guardian.brand)
        .preferredColorScheme(.dark)
}
