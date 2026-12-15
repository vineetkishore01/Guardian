//
//  OnboardingView.swift
//  Guardian
//
//  "Add your Guardian": enter the LAN address, test it against
//  `/api/status`, then continue. Also used from More to edit the server.
//

import SwiftUI

struct OnboardingView: View {
    enum Phase: Equatable {
        case idle
        case testing
        case success(ServerIdentity, URL)
        case failure(GuardianError)
    }

    var initialAddress: String = ""
    var isEditing = false
    /// Lets previews start in a result state.
    var initialPhase: Phase = .idle
    var onComplete: (ServerProfile) -> Void
    var onCancel: (() -> Void)?

    @State private var address = ""
    @State private var phase: Phase = .idle
    @State private var testTask: Task<Void, Never>?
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
                Text("Enter the address of the Guardian server on your home network.")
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
        case let .success(identity, url):
            Card(fill: .guardian.okSoft) {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    SeverityCapsule("Connected", severity: .ok)
                    Text(identity.hostname)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.guardian.foreground)
                    if let os = identity.os {
                        Text(os).font(.subheadline).foregroundStyle(.guardian.foreground)
                    }
                    if let uptime = identity.uptimeText {
                        Text("Up \(uptime)")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.guardian.mutedForeground)
                    }
                    Text(url.absoluteString).technicalStyle()
                    if identity.isSampleData {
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

            Button(action: complete) {
                Text("Continue").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(.guardian.brand)
            .disabled(!isSuccess)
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
                let identity = try await GuardianClient(baseURL: url).status()
                result = .success(identity, url)
            } catch {
                let mapped = GuardianError(error)
                if mapped == .cancelled { return }
                result = .failure(mapped)
            }
            withAnimation(.snappy) { phase = result }
        }
    }

    private func complete() {
        guard case let .success(identity, url) = phase else { return }
        onComplete(ServerProfile(name: identity.hostname, baseURL: url))
    }
}

#Preview("Onboarding") {
    NavigationStack {
        OnboardingView(onComplete: { _ in })
    }
    .preferredColorScheme(.dark)
}

#Preview("Onboarding · Connected") {
    NavigationStack {
        OnboardingView(
            initialAddress: "192.168.1.10:3001",
            initialPhase: .success(.preview, URL(string: "http://192.168.1.10:3001")!),
            onComplete: { _ in }
        )
    }
    .preferredColorScheme(.dark)
}

#Preview("Onboarding · Light, failed") {
    NavigationStack {
        OnboardingView(
            initialAddress: "192.168.1.10:3001",
            initialPhase: .failure(.connectionRefused),
            onComplete: { _ in }
        )
    }
    .preferredColorScheme(.light)
}
