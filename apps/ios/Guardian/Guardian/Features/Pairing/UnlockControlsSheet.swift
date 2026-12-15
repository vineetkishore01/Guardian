//
//  UnlockControlsSheet.swift
//  Guardian
//
//  The only prompt Guardian shows. Viewing never asks for anything; the first
//  control action from an unpaired phone lands here. Scan the QR code from the
//  web UI, or type the code from `docker logs guardian`.
//

import SwiftUI

struct UnlockControlsSheet: View {
    var reason: String
    /// Called with true once paired (the action is then retried), false when dismissed.
    var onFinish: (Bool) -> Void

    @Environment(ServerStore.self) private var servers
    @State private var code = ""
    @State private var working = false
    @State private var error: GuardianError?
    @State private var notice: String?
    @State private var scanning = false
    @FocusState private var codeFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: Spacing.s) {
                        Label("Controls need this phone to be paired once", systemImage: "lock.shield")
                            .font(.headline)
                        Text("Viewing is open to anyone on your network. Restarting, updating, settings and power need a paired device. You were trying to: \(reason.lowercased()).")
                            .font(.subheadline)
                            .foregroundStyle(.guardian.mutedForeground)
                    }
                    .padding(.vertical, Spacing.xs)
                }

                Section {
                    Button {
                        scanning = true
                    } label: {
                        Label("Scan QR code", systemImage: "qrcode.viewfinder")
                    }
                } footer: {
                    Text("In Guardian's web UI: Settings → Devices → Pair iPhone.")
                }

                Section {
                    TextField("000000", text: $code)
                        .font(.system(.title2, design: .monospaced).weight(.semibold))
                        .keyboardType(.numberPad)
                        .textContentType(.oneTimeCode)
                        .focused($codeFocused)
                        .onChange(of: code) { code = String(code.filter(\.isNumber).prefix(6)) }
                        .accessibilityLabel("Pairing code")
                    Button {
                        Task { await pair(code: code) }
                    } label: {
                        HStack {
                            Text("Pair this phone")
                            Spacer()
                            if working { ProgressView() }
                        }
                    }
                    .disabled(code.count != 6 || working)
                } header: {
                    Text("Or type the code")
                } footer: {
                    Text("On the server, run `docker logs guardian` and find \"Guardian pairing code\". Codes last 10 minutes and work once.")
                }

                if let error {
                    Section {
                        Label(error.message, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.guardian.crit)
                    }
                }

                Section {
                    Button("Print a new code to the server log") {
                        Task { await requestNewCode() }
                    }
                    if let notice {
                        Text(notice).font(.footnote).foregroundStyle(.guardian.mutedForeground)
                    }
                }
            }
            .navigationTitle("Unlock controls")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Not now") { onFinish(false) }
                }
            }
            .sheet(isPresented: $scanning) {
                QRScannerView { link in
                    scanning = false
                    guard let code = link.code else {
                        error = .server(status: 400, code: nil, message: "That QR code has no pairing code. Make a new one in the web UI.")
                        return
                    }
                    Task { await pair(code: code) }
                }
            }
        }
    }

    private func pair(code: String) async {
        guard let profile = servers.profile else { return }
        working = true
        error = nil
        defer { working = false }
        do {
            let token = try await Pairer.pair(serverURL: profile.baseURL, code: code, name: Pairer.deviceName)
            servers.storeToken(token)
            Haptics.success()
            onFinish(true)
        } catch {
            Haptics.error()
            self.error = GuardianError(error)
        }
    }

    private func requestNewCode() async {
        guard let client = servers.client() else { return }
        do {
            _ = try await client.requestNewPairingCode()
            notice = "A new code was printed to the Guardian log."
        } catch {
            self.error = GuardianError(error)
        }
    }
}
