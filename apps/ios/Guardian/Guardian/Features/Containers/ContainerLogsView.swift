//
//  ContainerLogsView.swift
//  Guardian
//
//  The last lines of a container's stdout/stderr: monospaced, following the
//  tail, searchable, with error/warn lines highlighted. Live re-polls every 3 s.
//

import SwiftUI

struct ContainerLogsView: View {
    var containerId: String
    var title: String

    @Environment(ServerStore.self) private var servers
    @State private var lines: [API.ContainerLogLine] = []
    @State private var search = ""
    @State private var live = true
    @State private var tail = 200
    @State private var error: GuardianError?
    @State private var loaded = false

    private var shown: [API.ContainerLogLine] {
        let q = search.lowercased()
        return q.isEmpty ? lines : lines.filter { $0.message.lowercased().contains(q) }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(Array(shown.enumerated()), id: \.offset) { index, line in
                        Text(line.message)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(color(for: line))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                            .id(index)
                    }
                }
                .padding(.horizontal, Spacing.s)
                .padding(.vertical, Spacing.s)
            }
            .defaultScrollAnchor(.bottom)
            .onChange(of: lines.count) {
                if live, search.isEmpty, let last = shown.indices.last { proxy.scrollTo(last, anchor: .bottom) }
            }
        }
        .overlay {
            if !loaded { ProgressView() }
            else if let error { ContentUnavailableView("Couldn't load logs", systemImage: "exclamationmark.triangle", description: Text(error.message)) }
            else if lines.isEmpty { ContentUnavailableView("No log output", systemImage: "text.alignleft") }
        }
        .background(Color.guardian.background.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Filter lines")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Toggle(isOn: $live) { Label("Live", systemImage: "dot.radiowaves.left.and.right") }
                    .toggleStyle(.button)
                Menu {
                    Picker("Lines", selection: $tail) {
                        ForEach([100, 200, 500, 1000], id: \.self) { Text("\($0) lines").tag($0) }
                    }
                    ShareLink(item: lines.map(\.message).joined(separator: "\n"), preview: SharePreview("\(title) logs")) {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    Button { UIPasteboard.general.string = lines.map(\.message).joined(separator: "\n") } label: {
                        Label("Copy all", systemImage: "doc.on.doc")
                    }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .task(id: "\(tail)-\(live)") {
            await load()
            while live && !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                if Task.isCancelled { break }
                await load()
            }
        }
    }

    private func color(for line: API.ContainerLogLine) -> Color {
        let text = line.message.lowercased()
        if text.contains("error") || text.contains("fatal") || text.contains("panic") { return .guardian.crit }
        if text.contains("warn") { return .guardian.warn }
        return line.stream == .stderr ? .guardian.mutedForeground : .guardian.foreground
    }

    private func load() async {
        guard let client = servers.client() else { return }
        do {
            lines = try await client.containerLogs(id: containerId, tail: tail).lines
            error = nil
        } catch {
            let mapped = GuardianError(error)
            if mapped != .cancelled { self.error = mapped }
        }
        loaded = true
    }
}
