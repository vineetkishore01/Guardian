//
//  GuardianApp.swift
//  Guardian
//
//  Created by Vineet Kishore on 16/12/26.
//

import SwiftUI

@main
struct GuardianApp: App {
    @State private var servers: ServerStore
    @State private var telemetry = TelemetryStore()
    @State private var actions: ActionCenter
    @State private var router = AppRouter()
    @AppStorage(AppearancePreference.storageKey) private var appearance: AppearancePreference = .dark

    init() {
        let servers = ServerStore()
        _servers = State(initialValue: servers)
        _actions = State(initialValue: ActionCenter(servers: servers))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(servers)
                .environment(telemetry)
                .environment(actions)
                .environment(router)
                .tint(.guardian.brand)
                .preferredColorScheme(appearance.colorScheme)
        }
    }
}
