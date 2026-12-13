import AppKit
import SwiftUI

final class TerminalHistoryWindow: NSObject, NSWindowDelegate {
    private static let shared = TerminalHistoryWindow()
    private var window: NSWindow?

    static func show(_ session: TerminalSession) {
        shared.show(session: session)
    }

    private func show(session: TerminalSession) {
        let peers = WorkspaceStore.shared.selectedTab?.root.allSessions().filter {
            $0.id != session.id && !$0.kind.isTool
        } ?? []
        let content = NSHostingController(rootView: TerminalHistoryView(session: session, peers: peers))
        if let window {
            window.contentViewController = content
            window.makeKeyAndOrderFront(nil)
            return
        }
        let window = NSWindow(contentViewController: content)
        window.title = "Terminal Session History"
        window.styleMask = [.titled, .closable, .resizable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.setContentSize(NSSize(width: 760, height: 570))
        window.center()
        window.makeKeyAndOrderFront(nil)
        self.window = window
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
    }
}

private struct TerminalHistoryView: View {
    @ObservedObject var session: TerminalSession
    let peers: [TerminalSession]
    @State private var peerID: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(session.displayTitle).font(.headline).lineLimit(1)
                Spacer()
                TerminalRecordingBadge(recording: session.recording)
                Picker("Session budget", selection: Binding(get: { session.resourceBudget }, set: session.setResourceBudget)) {
                    ForEach(TerminalResourceBudget.allCases) { budget in
                        Text(budget.title).tag(budget)
                    }
                }
                .fixedSize()
                .help("Sets the retained scrollback and command history for this session.")
            }
            TabView {
                TerminalBlockList(session: session).tabItem { Text("Commands") }
                VStack(spacing: 8) {
                    if !peers.isEmpty {
                        Picker("Compare with", selection: $peerID) {
                            Text("This session").tag(nil as UUID?)
                            ForEach(peers) { peer in
                                Text(peer.displayTitle).tag(Optional(peer.id))
                            }
                        }
                    }
                    let peer = peers.first { $0.id == peerID } ?? session
                    TerminalBlockComparison(left: session, right: peer).id(peer.id)
                }
                .padding(12)
                .tabItem { Text("Compare") }
                TerminalRecordingView(session: session, recording: session.recording)
                    .padding(12)
                    .tabItem { Text("Recording") }
            }
        }
        .padding(12)
        .frame(minWidth: 550, minHeight: 360)
    }
}

struct TerminalBlockList: View {
    @ObservedObject var session: TerminalSession
    @State private var query = ""
    @State private var bookmarksOnly = false
    @State private var expanded: Set<UUID> = []
    @State private var assistantBlock: ShellIntegration.CommandBlock?

    private var blocks: [ShellIntegration.CommandBlock] {
        session.commandBlocks.filter { block in
            let bookmarked = session.blockBookmarks.contains { $0.id == block.id }
            let matches = query.isEmpty || block.preview.localizedStandardContains(query)
                || block.output?.localizedStandardContains(query) == true
            return matches && (!bookmarksOnly || bookmarked)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("Search commands and output", text: $query)
                    .textFieldStyle(.roundedBorder)
                Toggle("Bookmarks", isOn: $bookmarksOnly)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    if blocks.isEmpty, !bookmarksOnly || expiredBookmarks.isEmpty {
                        Text(emptyMessage).foregroundStyle(.secondary)
                    }
                    ForEach(blocks) { block in
                        blockRow(block)
                    }
                    if bookmarksOnly {
                        ForEach(expiredBookmarks) { bookmark in
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(bookmark.title).font(.system(.body, design: .monospaced))
                                    Text("This command is no longer retained.").foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Remove bookmark") { session.removeBookmark(bookmark.id) }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(12)
        .onChange(of: session.commandBlocks.map(\.id)) { _, ids in
            expanded.formIntersection(ids)
        }
        .sheet(item: $assistantBlock) { block in
            TerminalBlockAISheet(
                session: session, block: block,
                workspaceID: WorkspaceStore.shared.assistantWorkspace(for: session.id)?.id
            )
        }
    }

    private var expiredBookmarks: [TerminalBlockBookmark] {
        session.blockBookmarks.filter { bookmark in
            !session.commandBlocks.contains { $0.id == bookmark.id }
                && (query.isEmpty || bookmark.title.localizedStandardContains(query))
        }
    }

    private var emptyMessage: String {
        if bookmarksOnly { return "No matching bookmarks." }
        if !session.reportsCommandHistory {
            return "Command blocks require a local zsh session launched with Shell Integration enabled."
        }
        return query.isEmpty ? "Completed commands from this shell will appear here." : "No commands or output match."
    }

    private func blockRow(_ block: ShellIntegration.CommandBlock) -> some View {
        let isBookmarked = session.blockBookmarks.contains { $0.id == block.id }
        let isExpanded = Binding(
            get: { expanded.contains(block.id) },
            set: { open in
                if open { expanded.insert(block.id) } else { expanded.remove(block.id) }
            }
        )
        return HStack(alignment: .top, spacing: 8) {
            DisclosureGroup(isExpanded: isExpanded) {
                Text(verbatim: block.output.flatMap { $0.isEmpty ? nil : $0 } ?? (block.output == nil
                     ? "Output unavailable or no longer retained." : "No output."))
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 6)
                if block.output != nil && block.outputTruncated {
                    Text("Only the latest output was retained.").font(.caption).foregroundStyle(.secondary)
                }
                Button("Inspect Command Block…") { assistantBlock = block }
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: block.preview).font(.system(.body, design: .monospaced))
                    HStack(spacing: 8) {
                        Text(block.exitCode.map { "Exit \($0)" } ?? "Exit unknown")
                        Text(block.seconds.map(ShellIntegration.durationText) ?? "Duration unknown")
                        Text(block.finishedAt, style: .time)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            Button { session.toggleBookmark(block) } label: {
                Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
            }
            .buttonStyle(.borderless)
            .help(isBookmarked ? "Remove bookmark" : "Bookmark command")
            .accessibilityLabel(isBookmarked ? "Remove bookmark" : "Bookmark command")
            .disabled(!isBookmarked && session.blockBookmarks.count >= 100)
        }
        .padding(8)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 6))
    }
}

private struct TerminalBlockComparison: View {
    @ObservedObject var left: TerminalSession
    @ObservedObject var right: TerminalSession
    @State private var selection = TerminalComparisonSelection()
    @State private var linked = true

    var body: some View {
        let leftBlocks = left.commandBlocks.filter { $0.output != nil }
        let rightBlocks = right.commandBlocks.filter { $0.output != nil }
        let lhs = leftBlocks.first { $0.id == selection.left }
        let rhs = rightBlocks.first { $0.id == selection.right }
        let unavailable = (selection.left != nil && lhs == nil) || (selection.right != nil && rhs == nil)
        let leftIDs = leftBlocks.map(\.id)
        let rightIDs = rightBlocks.map(\.id)
        let leftLines = lhs?.output?.components(separatedBy: "\n") ?? []
        let rightLines = rhs?.output?.components(separatedBy: "\n") ?? []
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                selector("Left command", blocks: leftBlocks, selection: $selection.left)
                selector("Right command", blocks: rightBlocks, selection: $selection.right)
                Toggle("Link scroll", isOn: $linked)
            }
            if unavailable {
                ContentUnavailableView(
                    "Selected command output is no longer retained", systemImage: "rectangle.split.2x1",
                    description: Text("Choose a different command to resume the comparison.")
                )
            } else if lhs == nil || rhs == nil {
                ContentUnavailableView("Two retained outputs are required", systemImage: "rectangle.split.2x1")
            } else if linked {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(0..<max(leftLines.count, rightLines.count), id: \.self) { index in
                            HStack(alignment: .top, spacing: 0) {
                                line(leftLines, index)
                                Divider()
                                line(rightLines, index)
                            }
                        }
                    }
                }
            } else {
                HStack(spacing: 0) {
                    column(leftLines)
                    Divider()
                    column(rightLines)
                }
            }
        }
        .onChange(of: [leftIDs, rightIDs], initial: true) { _, _ in
            selection.selectInitial(left: leftIDs, right: rightIDs, sameSession: left.id == right.id)
        }
    }

    private func selector(
        _ title: String,
        blocks: [ShellIntegration.CommandBlock],
        selection: Binding<UUID?>
    ) -> some View {
        Picker(title, selection: selection) {
            if let id = selection.wrappedValue {
                if !blocks.contains(where: { $0.id == id }) {
                    Text("Output no longer retained").tag(Optional(id))
                }
            } else {
                Text("No output").tag(nil as UUID?)
            }
            ForEach(blocks) { block in
                Text(verbatim: String(block.preview.prefix(80))).tag(Optional(block.id))
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func column(_ lines: [String]) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(lines.indices, id: \.self) { line(lines, $0) }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func line(_ lines: [String], _ index: Int) -> some View {
        Text(verbatim: lines.indices.contains(index) ? lines[index] : "")
            .font(.system(.body, design: .monospaced))
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, minHeight: 19, alignment: .topLeading)
            .padding(.horizontal, 6)
    }
}

struct TerminalRecordingBadge: View {
    @ObservedObject var recording: TerminalRecording

    var body: some View {
        if recording.state == .recording {
            Button("Stop Recording", systemImage: "stop.circle.fill") { recording.stop() }
                .controlSize(.small)
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .padding(6)
        }
    }
}

private struct TerminalRecordingView: View {
    @ObservedObject var session: TerminalSession
    @ObservedObject var recording: TerminalRecording
    @State private var asksConsent = false
    @State private var asksDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch recording.state {
            case .empty:
                Text("Record timed text snapshots of this session. Recordings are held in memory.")
                Button("Start Recording…") { asksConsent = true }
                    .disabled(!session.isRunning)
            case .recording:
                Label("Recording this session", systemImage: "record.circle.fill").foregroundStyle(.red)
                Button("Stop Recording") { recording.stop() }
            case .ready, .limitReached:
                if recording.state == .limitReached {
                    Text("Recording stopped at its time or storage limit.").foregroundStyle(.secondary)
                }
                TerminalRecordingPlayer(frames: recording.frames, duration: recording.duration)
                Button("Delete Recording…", role: .destructive) { asksDelete = true }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .confirmationDialog("Record this terminal session?", isPresented: $asksConsent, titleVisibility: .visible) {
            Button("Start Recording") {
                guard session.isRunning else { return }
                recording.start { [weak session] in session?.engine.recordingFrame() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Display text can include echoed input, secrets, or earlier lines still on screen. The recording stores text snapshots and their timing.")
        }
        .confirmationDialog("Delete this recording?", isPresented: $asksDelete, titleVisibility: .visible) {
            Button("Delete Recording", role: .destructive) { recording.delete() }
            Button("Cancel", role: .cancel) {}
        }
    }
}

private struct TerminalRecordingPlayer: View {
    let frames: [TerminalRecording.Frame]
    let duration: Double
    @State private var elapsed = 0.0
    @State private var speed = 1.0
    @State private var playing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView([.vertical, .horizontal]) {
                Text(verbatim: frames.last { $0.seconds <= elapsed }?.text ?? "")
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(8)
            }
            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 6))
            HStack {
                Button(playing ? "Pause" : "Play") {
                    if !playing && elapsed >= duration { elapsed = 0 }
                    playing.toggle()
                }
                .disabled(duration <= 0)
                Slider(value: $elapsed, in: 0...max(duration, 0.01))
                    .accessibilityLabel("Playback position")
                Text(ShellIntegration.durationText(elapsed)).monospacedDigit()
                Picker("Speed", selection: $speed) {
                    Text("½×").tag(0.5)
                    Text("1×").tag(1.0)
                    Text("2×").tag(2.0)
                    Text("4×").tag(4.0)
                }
                .fixedSize()
            }
        }
        .task(id: playing) {
            guard playing else { return }
            var lastTick = ProcessInfo.processInfo.systemUptime
            while !Task.isCancelled, elapsed < duration {
                do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
                let tick = ProcessInfo.processInfo.systemUptime
                elapsed = min(duration, elapsed + (tick - lastTick) * speed)
                lastTick = tick
            }
            if !Task.isCancelled { playing = false }
        }
    }
}
