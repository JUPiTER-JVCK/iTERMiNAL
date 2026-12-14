import AppKit
import SwiftUI

/// `PathAnalysis`'s questions, asked of this Mac.
struct LocalPathFileSystem: PathAnalysis.FileSystem {
    func kind(of path: String) -> PathAnalysis.FileKind {
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) else { return .missing }
        if isFolder.boolValue { return .folder }
        return FileManager.default.isExecutableFile(atPath: path) ? .executable : .file
    }

    /// The folder itself can be written to by everyone; or a folder above it
    /// can, without the sticky bit that stops others replacing what is in it;
    /// or one of them belongs to someone who is neither root nor you. A folder
    /// only its group can write to is not counted: Homebrew's `/usr/local/bin`
    /// is one, for the admin group, and saying so of every Intel Mac would be noise.
    func isWritableByOthers(_ path: String) -> Bool {
        let me = getuid()
        var current = path
        var isFirst = true
        while !current.isEmpty {
            var info = stat()
            if stat(current, &info) == 0 {
                let everyone = info.st_mode & S_IWOTH != 0
                let sticky = info.st_mode & S_ISVTX != 0
                if everyone && (isFirst || !sticky) { return true }
                if info.st_uid != 0 && info.st_uid != me { return true }
            }
            if current == "/" { break }
            current = (current as NSString).deletingLastPathComponent
            isFirst = false
        }
        return false
    }

    func linkTarget(of path: String) -> String? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
              attributes[.type] as? FileAttributeType == .typeSymbolicLink else { return nil }
        let resolved = (path as NSString).resolvingSymlinksInPath
        return resolved == path ? nil : resolved
    }

    func contents(of file: String) -> String? {
        try? String(contentsOfFile: file, encoding: .utf8)
    }

    func files(in folder: String) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
    }
}

/// The Environment panel: for the terminal in focus, what is on its PATH and
/// what is wrong with it, which program a name runs, and its environment —
/// each saying where it came from and how current it is.
struct EnvironmentPanelView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID

    /// What was read, kept until the next read: on appearing, on a change of
    /// focus, when the shell reports a new PATH, and on Refresh.
    @State private var reading: Reading?
    @State private var which = ""
    @State private var filter = ""
    @State private var revealed: Set<String> = []
    /// A list-of-folders variable shown in the PATH section instead of PATH.
    @State private var pathVariable = "PATH"
    /// The PATH section's folders, worked out when what they come from changes —
    /// not on every redraw, since it lists the files in each folder.
    @State private var entries: [PathAnalysis.Entry] = []

    struct Reading {
        let sessionID: UUID
        let title: String
        let remote: Bool
        let variables: [ProcessEnvironment.Variable]
        let livePath: String?
        let livePathAt: Date?
        let foreground: (program: String, variables: [ProcessEnvironment.Variable])?
        let readAt: Date
    }

    private static let fileSystem = LocalPathFileSystem()

    /// Why a running shell can show no start environment. macOS (SIP) does not
    /// hand out the environment of its own programs, so a shell that is
    /// /bin/zsh reads as empty; a Homebrew zsh does not.
    private static let withheldMessage =
        "This shell's start environment could not be read. macOS does not hand out the environment of its own programs, such as /bin/zsh, so it is hidden here (or the shell has ended). With shell integration on (zsh, Settings → Terminal), the shell reports its live PATH instead."

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        VStack(alignment: .leading, spacing: 0) {
            header(theme)
            FadedDivider()
            if let reading {
                if reading.remote {
                    message("The environment of \(reading.title) is on another machine, which this Mac's kernel cannot see.", theme: theme)
                } else if reading.variables.isEmpty && reading.livePath == nil {
                    message(Self.withheldMessage, theme: theme)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            pathSection(reading, theme: theme)
                            whichSection(reading, theme: theme)
                            if let foreground = reading.foreground {
                                variablesSection(
                                    "What \(foreground.program) was started with",
                                    note: "Everything the shell had exported when it started this program — which the shell's own start environment, below, is not.",
                                    foreground.variables, key: "fg", theme: theme
                                )
                            }
                            if reading.variables.isEmpty {
                                // Only the live PATH is known: the kernel kept the
                                // rest back, so say so rather than show nothing.
                                sectionTitle("Environment", note: Self.withheldMessage, theme: theme)
                            } else {
                                variablesSection(
                                    "Environment",
                                    note: "As this shell started, \(reading.readAt.formatted(date: .omitted, time: .shortened)) read. A later export, and anything .zshrc did, is not here.",
                                    reading.variables, key: "shell", theme: theme
                                )
                            }
                        }
                        .padding(16)
                    }
                }
            } else {
                message("Click into a terminal to see its environment.", theme: theme)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(theme.background)
        .background {
            // Reads again when the shell sends a new PATH. A view of its own, with
            // `onChange`: an `onReceive` on `$livePath` was subscribed afresh on
            // every redraw, got the current value each time, read, redrew, and
            // so on for good.
            if let session = store.focusedSession {
                LivePathWatcher(session: session) {
                    if reading?.sessionID == session.id { read() }
                }
            }
        }
        .onAppear(perform: read)
        .onChange(of: store.focusedSessionID) { read() }
        .onChange(of: pathVariable) { analysePath() }
    }

    // MARK: Reading

    private func read() {
        guard let session = store.focusedSession else {
            reading = nil
            entries = []
            return
        }
        let appEnvironment = ProcessInfo.processInfo.environment
        let byApp = ProcessEnvironment.namesSetByApp()
        let start = session.startEnvironment() ?? []
        let foreground = session.foregroundEnvironment().map {
            ($0.program, ProcessEnvironment.inspect($0.variables, appEnvironment: appEnvironment, setByApp: byApp))
        }
        if reading?.sessionID != session.id { revealed = [] }
        reading = Reading(
            sessionID: session.id,
            title: session.displayTitle,
            remote: session.isRemote,
            variables: ProcessEnvironment.inspect(start, appEnvironment: appEnvironment, setByApp: byApp),
            livePath: session.livePath,
            livePathAt: session.livePathAt,
            foreground: foreground,
            readAt: Date()
        )
        analysePath()
    }

    private func analysePath() {
        guard let reading else {
            entries = []
            return
        }
        entries = PathAnalysis.entries(of: currentPath(reading).value, fs: Self.fileSystem, toolsFolder: BundledCommand.directory?.path)
    }

    // MARK: Parts

    private func header(_ theme: Theme) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Environment")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Text(reading.map { "Of \($0.title)" } ?? "Follows the terminal in focus")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            Button {
                read()
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.plain)
            .foregroundStyle(theme.textSecondary)
            .help("Read it again")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func message(_ text: String, theme: Theme) -> some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(theme.textSecondary)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sectionTitle(_ text: String, note: String?, theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(text)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
            if let note {
                Text(note)
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The PATH to analyse: the live one when it is PATH and the shell sent one.
    private func currentPath(_ reading: Reading) -> (value: String, source: String) {
        if pathVariable == "PATH", let live = reading.livePath {
            let when = reading.livePathAt.map { $0.formatted(date: .omitted, time: .shortened) } ?? "the last prompt"
            return (live, "Live, from the shell at \(when): what it is now, after .zshrc.")
        }
        let value = reading.variables.first { $0.name == pathVariable }?.value ?? ""
        let source = pathVariable == "PATH"
            ? "As this shell started: changes by .zshrc are not shown. With shell integration on (zsh, Settings → Terminal), this is the live PATH."
            : "\(pathVariable), as this shell started."
        return (value, source)
    }

    @ViewBuilder
    private func pathSection(_ reading: Reading, theme: Theme) -> some View {
        let path = currentPath(reading)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                sectionTitle(pathVariable, note: path.source, theme: theme)
                Spacer()
                if pathVariable != "PATH" {
                    Button("Back to PATH") { pathVariable = "PATH" }
                        .controlSize(.small)
                }
            }
            if entries.isEmpty {
                Text("Empty.").font(.system(size: 12)).foregroundStyle(theme.textSecondary)
            }
            ForEach(entries, id: \.number) { entry in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(entry.number)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: 22, alignment: .trailing)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.raw.isEmpty ? "(empty)" : entry.raw)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(theme.textPrimary)
                            .textSelection(.enabled)
                        ForEach(entry.notes, id: \.text) { note in
                            Text(note.text)
                                .font(.system(size: 11))
                                .foregroundStyle(note.isWarning ? Color.ink(.caution) : theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func whichSection(_ reading: Reading, theme: Theme) -> some View {
        let path = currentPath(reading).value
        let name = which.trimmingCharacters(in: .whitespaces)
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle("Which runs", note: nil, theme: theme)
            TextField("python3", text: $which)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12, design: .monospaced))
            if !name.isEmpty {
                let matches = PathAnalysis.isLookupName(name)
                    ? PathAnalysis.which(name, in: path, fs: Self.fileSystem, toolsFolder: BundledCommand.directory?.path)
                    : []
                if matches.isEmpty {
                    Text("No \(name) on this PATH.").font(.system(size: 12)).foregroundStyle(theme.textSecondary)
                }
                ForEach(matches, id: \.path) { match in
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            Text(match.runs ? "runs" : "shadowed")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(match.runs ? Color.green : theme.textSecondary)
                                .frame(width: 58, alignment: .leading)
                            Text(match.path)
                                .font(.system(size: 12, design: .monospaced))
                                .textSelection(.enabled)
                        }
                        if let target = match.target {
                            Text("→ \(target)" + (match.formula.map { "  (Homebrew: \($0))" } ?? ""))
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(theme.textSecondary)
                                .padding(.leading, 64)
                        }
                        if match.bundled {
                            Text("Bundled with iTERMiNAL")
                                .font(.system(size: 11))
                                .foregroundStyle(theme.textSecondary)
                                .padding(.leading, 64)
                        }
                    }
                }
                Text("Aliases, shell functions, builtins and zsh's command hash come before PATH and can't be seen from here; `type -a \(name)` in the shell shows them.")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private func variablesSection(
        _ title: String,
        note: String,
        _ variables: [ProcessEnvironment.Variable],
        key: String,
        theme: Theme
    ) -> some View {
        let needle = filter.trimmingCharacters(in: .whitespaces).lowercased()
        let shown = variables.filter { variable in
            guard !needle.isEmpty else { return true }
            if variable.name.lowercased().contains(needle) { return true }
            // Values only where they are visible, so a filter cannot be used to
            // confirm a hidden secret one guess at a time.
            let visible = !variable.looksSecret || revealed.contains("\(key)/\(variable.name)")
            return visible && variable.value.lowercased().contains(needle)
        }
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle(title, note: note, theme: theme)
            if key == "shell" {
                TextField("Filter", text: $filter)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))
            }
            ForEach(shown, id: \.name) { variable in
                variableRow(variable, key: key, theme: theme)
            }
        }
    }

    private func variableRow(_ variable: ProcessEnvironment.Variable, key: String, theme: Theme) -> some View {
        let id = "\(key)/\(variable.name)"
        let hidden = variable.looksSecret && !revealed.contains(id)
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(variable.name)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(theme.textPrimary)
                if variable.setByApp {
                    tag("iTERMiNAL", theme: theme)
                        .help("iTERMiNAL sets this in every shell it starts")
                } else if variable.setAtLaunch {
                    tag("this tab", theme: theme)
                        .help("Not what iTERMiNAL itself was started with: set when the tab started, by its profile or the app")
                }
                Spacer()
                if ProcessEnvironment.pathLike.contains(variable.name), !hidden {
                    Button("As a list") { pathVariable = variable.name }
                        .controlSize(.mini)
                }
                if variable.looksSecret {
                    Button(hidden ? "Show" : "Hide") {
                        if hidden { revealed.insert(id) } else { revealed.remove(id) }
                    }
                    .controlSize(.mini)
                }
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(variable.value, forType: .string)
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(.plain)
                .foregroundStyle(theme.textSecondary)
                .help(variable.looksSecret ? "Copy the real value — a secret, on the clipboard" : "Copy the value")
            }
            Text(hidden ? String(repeating: "•", count: min(variable.value.count, 24)) + "  (\(variable.value.count) characters)" : variable.value)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(theme.textSecondary)
                .lineLimit(hidden ? 1 : 4)
                .textSelection(.enabled)
        }
        .padding(.vertical, 2)
    }

    private func tag(_ text: String, theme: Theme) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .semibold))
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(Capsule().fill(theme.surface))
            .foregroundStyle(theme.textSecondary)
    }
}

/// Calls `changed` when the shell reports a new PATH — not for the one it has
/// when this appears, which the panel has just read.
private struct LivePathWatcher: View {
    @ObservedObject var session: TerminalSession
    let changed: () -> Void

    var body: some View {
        Color.clear
            .onChange(of: session.livePath) { changed() }
    }
}
