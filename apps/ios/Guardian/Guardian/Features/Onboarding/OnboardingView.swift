//
//  OnboardingView.swift
//  Guardian
//
//  "Add your Guardian": scan the pairing QR code from the web UI (address and
//  controls in one step), or enter the LAN address and test it against
//  `/api/v1/meta`. Viewing works without pairing. Also used from More to
//  switch servers.
//

import SwiftUI

struct OnboardingView: View {
    enum Phase: Equatable {
        case idle
        case testing
        case success(API.Meta, URL)
        case failure(GuardianError)
    }

    var initialAddress: String = ""
    var isEditing = false
    /// Lets previews start in a result state.
    var initialPhase: Phase = .idle
    /// A `guardian://pair` link that opened the app (system Camera scan).
    var initialLink: PairingLink?
    /// The profile, and a device token when the user paired along the way.
    var onComplete: (ServerProfile, String?) -> Void
    var onCancel: (() -> Void)?

    @State private var address = ""
    @State private var phase: Phase = .idle
    @State private var testTask: Task<Void, Never>?
    @State private var scanning = false
    /// A code from a scanned link, exchanged for a token on Continue.
    @State private var pendingCode: String?
    @State private var pairing = false
    @FocusState private var addressFocused: Bool

    private var normalizedURL: URL? { ServerURLNormalizer.normalize(address) }

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.l) {
                header
                addressField
                resultCard
                actions
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.xl)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.guardian.background.ignoresSafeArea())
        .toolbar {
            if let onCancel {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
            }
        }
        .onAppear {
            if address.isEmpty { address = initialAddress }
            if phase == .idle { phase = initialPhase }
            if let initialLink { use(initialLink) }
        }
        .sheet(isPresented: $scanning) {
            QRScannerView { link in
                scanning = false
                use(link)
            }
        }
        .onDisappear { testTask?.cancel() }
    }

    // MARK: Sections

    private var header: some View {
        VStack(spacing: Spacing.m) {
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color.guardian.card)
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(Color.guardian.border, lineWidth: 0.5)
                    )
                Image(systemName: "shield.lefthalf.filled")
                    .font(.system(size: 38, weight: .semibold))
                    .foregroundStyle(.guardian.foreground)
                    .symbolEffect(.bounce, value: isSuccess)
            }
            .frame(width: 84, height: 84)
            .padding(.top, Spacing.l)

            VStack(spacing: Spacing.s) {
                Text(isEditing ? "Edit your Guardian" : "Add your Guardian")
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(.guardian.foreground)
                Text("Scan the pairing code from Guardian's web UI, or enter the server's address on your home network.")
                    .font(.body)
                    .foregroundStyle(.guardian.mutedForeground)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private var addressField: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionLabel("Server address")
            HStack(spacing: Spacing.s) {
                Image(systemName: "network")
                    .foregroundStyle(.guardian.mutedForeground)
                TextField("192.168.1.10:3001", text: $address)
                    .font(.technicalBody)
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .focused($addressFocused)
                    .onSubmit(test)
                    .accessibilityLabel("Server address")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
            .background(Color.guardian.card, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Radius.chip, style: .continuous)
                    .strokeBorder(addressFocused ? Color.guardian.brand : Color.guardian.border,
                                  lineWidth: addressFocused ? 1 : 0.5)
            )
            .onChange(of: address) {
                if phase != .testing { phase = .idle }
            }

            if let url = normalizedURL, url.absoluteString != address.trimmingCharacters(in: .whitespaces) {
                Text("Connecting to \(url.absoluteString)")
                    .technicalStyle()
                    .transition(.opacity)
            }
        }
    }

    @ViewBuilder
    private var resultCard: some View {
        switch phase {
        case .idle, .testing:
            EmptyView()
        case let .success(meta, url):
            Card(fill: .guardian.okSoft) {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    HStack {
                        SeverityCapsule("Connected", severity: .ok)
                        if pendingCode != nil {
                            SeverityCapsule("Will pair", severity: .neutral, systemImage: "lock.open")
                        }
                    }
                    Text(meta.hostname)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.guardian.foreground)
                    Text("Guardian \(meta.version) · API level \(meta.apiLevel)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.guardian.mutedForeground)
                    Text(url.absoluteString).technicalStyle()
                    if meta.apiLevel > API.level {
                        SeverityCapsule("Server is newer than this app", severity: .warn, systemImage: "arrow.up.circle")
                    }
                    if meta.sources.host == .synthetic || meta.sources.docker == .synthetic {
                        SeverityCapsule("Sample data", severity: .neutral, systemImage: "flask")
                    }
                }
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        case let .failure(error):
            Card(fill: .guardian.critSoft) {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    Label(error.title, systemImage: Severity.crit.symbol)
                        .font(.headline)
                        .foregroundStyle(.guardian.crit)
                    Text(error.message)
                        .font(.subheadline)
                        .foregroundStyle(.guardian.foreground)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private var actions: some View {
        VStack(spacing: Spacing.m) {
            Button {
                scanning = true
            } label: {
                Label("Scan QR code", systemImage: "qrcode.viewfinder").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .tint(.guardian.brand)

            Button(action: test) {
                HStack(spacing: Spacing.s) {
                    if phase == .testing {
                        ProgressView().controlSize(.small)
                    }
                    Text(phase == .testing ? "Testing…" : "Test connection")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .tint(.guardian.brand)
            .disabled(normalizedURL == nil || phase == .testing)

            Button {
                Task { await complete() }
            } label: {
                HStack(spacing: Spacing.s) {
                    if pairing { ProgressView().controlSize(.small) }
                    Text(pendingCode == nil ? "Continue" : "Pair and continue")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(.guardian.brand)
            .disabled(!isSuccess || pairing)

            if isSuccess && pendingCode == nil {
                Text("You can view everything now. Restarting containers and other controls will ask you to pair once.")
                    .font(.footnote)
                    .foregroundStyle(.guardian.mutedForeground)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.top, Spacing.s)
    }

    // MARK: Actions

    private var isSuccess: Bool {
        if case .success = phase { return true }
        return false
    }

    private func test() {
        guard let url = normalizedURL else {
            withAnimation { phase = .failure(.invalidURL) }
            return
        }
        addressFocused = false
        testTask?.cancel()
        phase = .testing
        testTask = Task {
            let result: Phase
            do {
                let meta = try await GuardianClient(baseURL: url).meta()
                result = .success(meta, url)
            } catch {
                let mapped = GuardianError(error)
                if mapped == .cancelled { return }
                result = .failure(mapped)
            }
            withAnimation(.snappy) { phase = result }
        }
    }

    /// A scanned link fills in the address and tests it; its code pairs on Continue.
    private func use(_ link: PairingLink) {
        address = link.serverURL.absoluteString
        pendingCode = link.code
        test()
    }

    private func complete() async {
        guard case let .success(meta, url) = phase else { return }
        let profile = ServerProfile(name: meta.hostname, baseURL: url, instanceId: meta.instanceId)
        guard let code = pendingCode else {
            onComplete(profile, nil)
            return
        }
        pairing = true
        defer { pairing = false }
        do {
            let token = try await Pairer.pair(serverURL: url, code: code, name: Pairer.deviceName)
            onComplete(profile, token)
        } catch {
            // Pairing failed (expired code, say), but viewing still works.
            pendingCode = nil
            withAnimation { phase = .failure(GuardianError(error)) }
        }
    }
}

#Preview("Onboarding") {
    NavigationStack {
        OnboardingView(onComplete: { _, _ in })
    }
    .preferredColorScheme(.dark)
}

#Preview("Onboarding · Connected") {
    NavigationStack {
        OnboardingView(
            initialAddress: "192.168.1.10:3001",
            initialPhase: .success(PreviewFixture.shared.meta, URL(string: "http://192.168.1.10:3001")!),
            onComplete: { _, _ in }
        )
    }
    .preferredColorScheme(.dark)
}

#Preview("Onboarding · Light, failed") {
    NavigationStack {
        OnboardingView(
            initialAddress: "192.168.1.10:3001",
            initialPhase: .failure(.connectionRefused),
            onComplete: { _, _ in }
        )
    }
    .preferredColorScheme(.light)
}
