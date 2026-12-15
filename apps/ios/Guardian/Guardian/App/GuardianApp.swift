//
//  GuardianApp.swift
//  Guardian
//
//  Created by Vineet Kishore on 16/12/26.
//

import SwiftUI

@main
struct GuardianApp: App {
    @State private var servers = ServerStore()
    @State private var telemetry = TelemetryStore()
    @AppStorage(AppearancePreference.storageKey) private var appearance: AppearancePreference = .dark

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(servers)
                .environment(telemetry)
                .tint(.guardian.brand)
                .preferredColorScheme(appearance.colorScheme)
        }
    }
}
