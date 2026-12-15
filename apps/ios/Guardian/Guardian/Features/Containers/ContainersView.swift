//
//  ContainersView.swift
//  Guardian
//
//  The container fleet: "Needs attention" pinned first, then groups by
//  category (falling back to the Compose project), pinned containers first
//  within a group, and cleanly stopped ones folded away. Issues, severity and
//  "quietly stopped" are Core's call; this view only arranges them.
//

import SwiftUI

enum ContainerFilter: String, CaseIterable, Identifiable {
    case all, attention, running, stopped
    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: "All"
        case .attention: "Attention"
        case .running: "Running"
        case .stopped: "Stopped"
        }
    }
}

struct ContainersView: View {
    @Environment(TelemetryStore.self) private var telemetry
    @Environment(AppRouter.self) private var router
    @State private var search = ""
    @State private var showStopped = false

    private var visible: [API.ContainerItem] {
        telemetry.containers.filter { $0.hidden != true }
    }

    private var filtered: [API.ContainerItem] {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        return visible.filter { c in
            let matchesSearch = query.isEmpty
                || c.name.lowercased().contains(query)
                || (c.displayName?.lowercased().contains(query) ?? false)
                || c.image.lowercased().contains(query)
            guard matchesSearch else { return false }
            switch router.containerFilter {
            case .all: return true
            case .attention: return c.needsAttention
            case .running: return c.state == .running
            case .stopped: return c.state != .running
            }
        }
    }

    var body: some View {
        @Bindable var router = router
        NavigationStack {
            List {
                Section {
                    ConnectionBanner()
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                    filterChips
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                        .listRowBackground(Color.clear)
                }

                if telemetry.containers.isEmpty {
                    emptyState.listRowBackground(Color.clear)
                } else {
                    let attention = filtered.filter(\.needsAttention)
                    if !attention.isEmpty {
                        Section("Needs attention") {
                            ForEach(attention, id: \.id) { ContainerRowLink(container: $0) }
                        }
                    }
                    ForEach(groups, id: \.title) { group in
                        Section(group.title) {
                            ForEach(group.items, id: \.id) { ContainerRowLink(container: $0) }
                        }
                    }
                    let stopped = filtered.filter { $0.quietlyStopped == true && !$0.needsAttention }
                    if !stopped.isEmpty {
                        Section {
                            DisclosureGroup(isExpanded: $showStopped) {
                                ForEach(stopped, id: \.id) { ContainerRowLink(container: $0) }
                            } label: {
                                Text("\(stopped.count) stopped cleanly")
                                    .font(.subheadline)
                                    .foregroundStyle(.guardian.mutedForeground)
                            }
                        }
                    }
                    if filtered.isEmpty {
                        ContentUnavailableView.search(text: search).listRowBackground(Color.clear)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color.guardian.background.ignoresSafeArea())
            .staleWhenDisconnected(telemetry.connection)
            .navigationTitle("Containers")
            .searchable(text: $search, prompt: "Name or image")
            .refreshable { await telemetry.refresh() }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { SyncStatus() } }
            .navigationDestination(for: ContainerRoute.self) { route in
                switch route {
                case .detail(let name): ContainerDetailView(name: name)
                case .logs(let id, let name): ContainerLogsView(containerId: id, title: name)
                }
            }
        }
    }

    /// Running/active containers by category, then Compose project, then "Other".
    private var groups: [(title: String, items: [API.ContainerItem])] {
        let regular = filtered.filter { !$0.needsAttention && $0.quietlyStopped != true }
        let grouped = Dictionary(grouping: regular) { $0.category ?? $0.composeProject ?? "Other" }
        return grouped
            .map { key, items in
                (key, items.sorted {
                    if ($0.pinned ?? false) != ($1.pinned ?? false) { return $0.pinned ?? false }
                    if let a = $0.order, let b = $1.order, a != b { return a < b }
                    return $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
                })
            }
            .sorted { $0.0.localizedCaseInsensitiveCompare($1.0) == .orderedAscending }
    }

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.s) {
                ForEach(ContainerFilter.allCases) { filter in
                    let count = count(for: filter)
                    let selected = router.containerFilter == filter
                    Button {
                        router.containerFilter = filter
                        Haptics.selection()
                    } label: {
                        Text("\(filter.label) \(count)")
                            .font(.subheadline.weight(.medium).monospacedDigit())
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .foregroundStyle(selected ? Color.white : (filter == .attention && count > 0 ? Color.guardian.warn : Color.guardian.foreground))
                            .background(selected ? Color.guardian.brand : Color.guardian.card, in: Capsule())
                            .overlay(Capsule().strokeBorder(Color.guardian.border, lineWidth: selected ? 0 : 0.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(.horizontal, Spacing.m)
        }
    }

    private func count(for filter: ContainerFilter) -> Int {
        switch filter {
        case .all: visible.count
        case .attention: visible.filter(\.needsAttention).count
        case .running: visible.filter { $0.state == .running }.count
        case .stopped: visible.filter { $0.state != .running }.count
        }
    }

    private var emptyState: some View {
        Group {
            if telemetry.connection.isLive {
                ContentUnavailableView("No containers", systemImage: "shippingbox", description: Text("Docker reported no containers on this host."))
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 200)
            }
        }
    }
}

enum ContainerRoute: Hashable {
    case detail(name: String)
    case logs(id: String, name: String)
}

extension API.ContainerItem {
    var title: String { displayName ?? name }
    /// Core's verdict: any warn/crit issue.
    var needsAttention: Bool { severity == .warn || severity == .crit }
    var tone: Severity { severity?.tone ?? .ok }
}

/// A row that pushes the detail view and carries the row actions.
struct ContainerRowLink: View {
    var container: API.ContainerItem

    var body: some View {
        NavigationLink(value: ContainerRoute.detail(name: container.name)) {
            ContainerRow(container: container)
        }
        .containerActions(container)
    }
}

struct ContainerRow: View {
    var container: API.ContainerItem
    @Environment(ActionCenter.self) private var actions

    var body: some View {
        HStack(spacing: 12) {
            ContainerIcon(container: container, size: 34)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(container.title).font(.body.weight(.medium)).lineLimit(1)
                    if container.pinned == true {
                        Image(systemName: "pin.fill").font(.caption2).foregroundStyle(.guardian.mutedForeground)
                    }
                    if container.alerts?.muted == true {
                        Image(systemName: "bell.slash.fill").font(.caption2).foregroundStyle(.guardian.mutedForeground)
                            .accessibilityLabel("Alerts muted")
                    }
                }
                if let issue = container.issues?.first {
                    Text(issue.label)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(issue.severity.tone.color)
                        .lineLimit(1)
                } else {
                    Text(stats).font(.footnote.monospacedDigit()).foregroundStyle(.guardian.mutedForeground).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if actions.busy.contains(container.name) {
                ProgressView().controlSize(.small)
            } else if (container.networkRxBytesPerSec ?? 0) + (container.networkTxBytesPerSec ?? 0) > 1024 {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.caption)
                    .foregroundStyle(.guardian.io)
                    .accessibilityLabel("Network traffic")
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var stats: String {
        guard container.state == .running else { return container.status }
        var parts: [String] = []
        if let cpu = container.cpuPercent { parts.append("\(Format.percent(cpu))%") }
        if let mem = container.memoryBytes { parts.append(Format.bytes(mem)) }
        return parts.isEmpty ? container.status : parts.joined(separator: " · ")
    }
}

/// The server's icon, or a monogram tinted by state.
struct ContainerIcon: View {
    var container: API.ContainerItem
    var size: CGFloat

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                if let url = container.iconUrl.flatMap(URL.init(string:)) {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFit().padding(size * 0.12)
                        } else {
                            monogram
                        }
                    }
                } else {
                    monogram
                }
            }
            .frame(width: size, height: size)
            .background(Color.guardian.elevated, in: RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous).strokeBorder(Color.guardian.border, lineWidth: 0.5))

            Circle()
                .fill(stateColor)
                .frame(width: size * 0.3, height: size * 0.3)
                .overlay(Circle().strokeBorder(Color.guardian.background, lineWidth: 2))
                .offset(x: 3, y: 3)
        }
        .accessibilityHidden(true)
    }

    private var monogram: some View {
        Text(String(container.title.prefix(1)).uppercased())
            .font(.system(size: size * 0.45, weight: .semibold, design: .rounded))
            .foregroundStyle(.guardian.mutedForeground)
    }

    private var stateColor: Color {
        if container.needsAttention { return container.tone.color }
        return container.state == .running ? .guardian.ok : .guardian.mutedForeground
    }
}

// MARK: - Row actions

extension View {
    /// Swipe (leading: open, trailing: restart/logs) and long-press actions for a container.
    func containerActions(_ container: API.ContainerItem) -> some View {
        modifier(ContainerActions(container: container))
    }
}

private struct ContainerActions: ViewModifier {
    var container: API.ContainerItem
    @Environment(ActionCenter.self) private var actions
    @Environment(ServerStore.self) private var servers
    @Environment(\.openURL) private var openURL
    @State private var confirm: Confirm?

    enum Confirm: Identifiable {
        case stop, update
        var id: Self { self }
    }

    func body(content: Content) -> some View {
        content
            .swipeActions(edge: .leading) {
                if let url = container.launchURL(serverHost: servers.profile?.baseURL.host()) {
                    Button { openURL(url) } label: { Label("Open", systemImage: "safari") }.tint(.guardian.brand)
                }
            }
            .swipeActions(edge: .trailing) {
                Button { restart() } label: { Label("Restart", systemImage: "arrow.clockwise") }.tint(.guardian.brand)
            }
            .contextMenu {
                if let url = container.launchURL(serverHost: servers.profile?.baseURL.host()) {
                    Button { openURL(url) } label: { Label("Open", systemImage: "safari") }
                    Button { UIPasteboard.general.url = url } label: { Label("Copy URL", systemImage: "doc.on.doc") }
                }
                Button { restart() } label: { Label("Restart", systemImage: "arrow.clockwise") }
                if container.state == .running {
                    Button(role: .destructive) { confirm = .stop } label: { Label("Stop", systemImage: "stop.circle") }
                } else {
                    Button { start() } label: { Label("Start", systemImage: "play.circle") }
                }
                Button { confirm = .update } label: { Label("Update image", systemImage: "arrow.down.circle") }
                Divider()
                Button { setPinned(!(container.pinned ?? false)) } label: {
                    Label(container.pinned == true ? "Unpin" : "Pin", systemImage: container.pinned == true ? "pin.slash" : "pin")
                }
                Button { setHidden() } label: { Label("Hide", systemImage: "eye.slash") }
            }
            .confirmationDialog(confirmTitle, isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }), titleVisibility: .visible) {
                switch confirm {
                case .stop: Button("Stop \(container.title)", role: .destructive) { stop() }
                case .update: Button("Pull and recreate") { update() }
                case nil: EmptyView()
                }
            } message: {
                switch confirm {
                case .stop: Text("It stays stopped until you start it again.")
                case .update: Text("Guardian pulls the latest image and recreates \(container.title). It is briefly unavailable.")
                case nil: EmptyView()
                }
            }
    }

    private var confirmTitle: String {
        switch confirm {
        case .stop: "Stop \(container.title)?"
        case .update: "Update \(container.title)?"
        case nil: ""
        }
    }

    private func restart() {
        let name = container.name
        Task {
            await actions.run("Restart \(container.title)", subject: name, success: { (_: API.ContainerActionResponse) in "Restarted \(name)" }) {
                try await $0.perform(.restart, container: name)
            }
        }
    }

    private func start() {
        let name = container.name
        Task {
            await actions.run("Start \(container.title)", subject: name, success: { (_: API.ContainerActionResponse) in "Started \(name)" }) {
                try await $0.perform(.start, container: name)
            }
        }
    }

    private func stop() {
        let name = container.name
        Task {
            await actions.run("Stop \(container.title)", subject: name, destructive: true, success: { (_: API.ContainerActionResponse) in "Stopped \(name)" }) {
                try await $0.perform(.stop, container: name)
            }
        }
    }

    private func update() {
        let name = container.name
        Task {
            await actions.run("Update \(container.title)", subject: name, destructive: true, success: { (_: API.ContainerUpdateResponse) in "Updated \(name)" }) {
                try await $0.updateImage(container: name)
            }
        }
    }

    private func setPinned(_ pinned: Bool) {
        let name = container.name
        Task {
            await actions.run(pinned ? "Pin" : "Unpin") { try await $0.updateOverride(name: name, API.ContainerOverrideUpdate(pinned: pinned)) }
        }
    }

    private func setHidden() {
        let name = container.name
        Task {
            await actions.run("Hide \(name)", success: { (_: API.UserConfigStore) in "Hidden. Unhide it from the web UI." }) {
                try await $0.updateOverride(name: name, API.ContainerOverrideUpdate(hidden: true))
            }
        }
    }
}

extension API.ContainerItem {
    /// The custom URL, or the first published port on the server's host.
    func launchURL(serverHost: String?) -> URL? {
        if let custom = customUrl, let url = URL(string: custom) { return url }
        guard let host = serverHost,
              let port = ports.first(where: { $0.publicPort != nil && $0.type == "tcp" })?.publicPort
        else { return nil }
        let scheme = [443, 8443, 9443].contains(Int(port)) ? "https" : "http"
        return URL(string: "\(scheme)://\(host):\(Int(port))")
    }
}

#Preview("Containers") {
    let servers = ServerStore(defaults: UserDefaults(suiteName: "preview.containers")!)
    ContainersView()
        .environment(servers)
        .environment(TelemetryStore.preview())
        .environment(ActionCenter(servers: servers))
        .environment(AppRouter())
        .preferredColorScheme(.dark)
}
