import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Finder-style directory listing backed by a `FileSystemProvider`, so the
/// same pane browses this Mac or a remote host over SFTP. Remote files are
/// fetched to a temporary copy on demand for preview/open, and edits are
/// pushed back with an explicit upload.
final class FileBrowserModel: ObservableObject, Identifiable {
    let id = UUID()

    @Published private(set) var provider: FileSystemProvider
    @Published private(set) var directory: String
    @Published private(set) var items: [FileItem] = []
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?
    /// The folder could not be listed on a remote host. Read from `sftp`'s own
    /// words into what happened and what to do, and shown in place of the
    /// listing — an empty folder would say the wrong thing.
    @Published private(set) var listingProblem: RemoteProblem?
    /// The listing came through a terminal tab's sign-in, which closing that
    /// tab ends. Read with each listing.
    @Published private(set) var usesSharedSignIn = false
    /// Watches for a terminal tab to sign in to this host while the sign-in is
    /// what the listing is waiting on, so the list fills in on its own.
    private var signInWatch: Timer?

    deinit {
        signInWatch?.invalidate()
    }

    /// A transfer or a change on a remote host failed. The listing is fine, so
    /// this is a strip below it.
    @Published private(set) var operationProblem: RemoteProblem?
    @Published var selection: String? {
        didSet {
            if selection != oldValue { loadPreview() }
        }
    }
    @Published private(set) var transferNote: String?

    // MARK: Preview options (the Files pane's toggles)

    /// Show the selected file's contents beside the list.
    @Published var showPreview: Bool = FileBrowserModel.storedFlag("files.showPreview", default: true) {
        didSet {
            UserDefaults.standard.set(showPreview, forKey: "files.showPreview")
            if showPreview { loadPreview() }
        }
    }
    /// Show the file list (the tree). Off leaves the preview alone.
    @Published var showTree: Bool = FileBrowserModel.storedFlag("files.showTree", default: true) {
        didSet { UserDefaults.standard.set(showTree, forKey: "files.showTree") }
    }
    /// Wrap long lines in the preview instead of scrolling sideways.
    @Published var wordWrap: Bool = FileBrowserModel.storedFlag("files.wordWrap", default: true) {
        didSet { UserDefaults.standard.set(wordWrap, forKey: "files.wordWrap") }
    }
    @Published private(set) var preview: FilePreviewState = .none

    private static func storedFlag(_ key: String, default value: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? value
    }

    /// The most of a file the preview shows, in lines and in bytes.
    private static let previewMaxLines = 5_000
    private static let previewMaxBytes: Int64 = 2_000_000

    private func loadPreview() {
        guard showPreview, let path = selection,
              let item = items.first(where: { $0.path == path }), !item.isDirectory else {
            preview = .none
            return
        }
        if let size = item.size, size > Self.previewMaxBytes {
            preview = .message("\(item.name) is too large to preview.")
            return
        }
        preview = .loading
        let show: (URL) -> Void = { [weak self] url in
            DispatchQueue.global(qos: .userInitiated).async {
                let text = MarkdownPreview.readText(at: url)
                DispatchQueue.main.async {
                    guard let self, self.selection == path else { return }
                    self.preview = Self.previewState(name: item.name, text: text)
                }
            }
        }
        if provider.isRemote {
            fetchToTemporary(item, completion: show)
        } else {
            show(URL(fileURLWithPath: item.path))
        }
    }

    private static func previewState(name: String, text: String?) -> FilePreviewState {
        guard let text else { return .message("\(name) can't be previewed.") }
        if text.contains("\0") { return .message("\(name) is a binary file.") }
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map { String($0) }
        if lines.last == "" { lines.removeLast() }
        let truncated = lines.count > previewMaxLines
        if truncated { lines = Array(lines.prefix(previewMaxLines)) }
        return .text(name: name, text: lines.joined(separator: "\n"), truncated: truncated)
    }
    /// A Markdown file, rendered, for the sheet that shows it.
    @Published var markdownPreview: MarkdownDocument?

    /// Says something in the strip under the list, for an action that is not
    /// one of the transfers but has something to tell the person.
    func say(_ text: String) {
        transferNote = text
    }

    private var history: [String] = []

    var canGoBack: Bool { !history.isEmpty }
    var isRemote: Bool { provider.isRemote }
    var connectionID: String? { provider.isRemote ? provider.identifier : nil }

    init(path: String? = nil, connectionID: String? = nil) {
        let resolvedProvider = Self.makeProvider(connectionID: connectionID)
        provider = resolvedProvider
        directory = path ?? resolvedProvider.defaultPath()
        reload()
    }

    private static func makeProvider(connectionID: String?) -> FileSystemProvider {
        guard let connectionID, connectionID != "local",
              let connection = AppSettings.shared.connection(withID: connectionID) else {
            return LocalFileSystemProvider.shared
        }
        return SFTPFileSystemProvider(connection: connection)
    }

    // MARK: Navigation

    func reload() {
        isLoading = true
        errorMessage = nil
        listingProblem = nil
        operationProblem = nil
        let target = directory
        provider.list(target, showHidden: AppSettings.shared.showHiddenFiles) { [weak self] result in
            guard let self, self.directory == target else { return }
            self.isLoading = false
            switch result {
            case .success(let listing):
                self.stopWatchingForSignIn()
                self.directory = listing.path
                self.items = listing.items
                self.usesSharedSignIn = (self.provider as? SFTPFileSystemProvider)?.usesSharedSignIn ?? false
            case .failure(let error):
                self.items = []
                self.usesSharedSignIn = false
                if case FileProviderError.remote(let problem) = error {
                    self.listingProblem = problem
                    if case .signInRefused = problem.kind {
                        self.watchForSignIn()
                    } else {
                        self.stopWatchingForSignIn()
                    }
                } else {
                    self.stopWatchingForSignIn()
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }

    /// Looks every two seconds for a connection a terminal tab has signed in
    /// and left open (`SSHControlSocket`) and, when there is one, lists again.
    /// Looking is a `stat` and a local connect — nothing is sent to the host —
    /// so unlike retrying the listing itself it cannot count as a failed
    /// sign-in. It stops when the listing works, or is about something else.
    private func watchForSignIn() {
        guard signInWatch == nil else { return }
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            guard let self else { return }
            guard let connection = self.remoteConnection else {
                self.stopWatchingForSignIn()
                return
            }
            if SSHControlSocket.liveSocket(for: connection, base: NSTemporaryDirectory()) != nil {
                self.stopWatchingForSignIn()
                self.reload()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        signInWatch = timer
    }

    private func stopWatchingForSignIn() {
        signInWatch?.invalidate()
        signInWatch = nil
    }

    func navigate(to path: String) {
        guard path != directory else {
            reload()
            return
        }
        history.append(directory)
        directory = path
        selection = nil
        reload()
        WorkspaceStore.shared.scheduleSave()
    }

    func goBack() {
        guard let previous = history.popLast() else { return }
        directory = previous
        selection = nil
        reload()
        WorkspaceStore.shared.scheduleSave()
    }

    func goUp() {
        let parent = provider.parentPath(of: directory)
        guard parent != directory else { return }
        navigate(to: parent)
    }

    func switchTo(connectionID: String?) {
        provider = Self.makeProvider(connectionID: connectionID)
        stopWatchingForSignIn()
        history.removeAll()
        directory = provider.defaultPath()
        selection = nil
        items = []
        usesSharedSignIn = false
        listingProblem = nil
        operationProblem = nil
        reload()
        WorkspaceStore.shared.scheduleSave()
    }

    // MARK: Actions

    func open(_ item: FileItem) {
        if item.isDirectory {
            navigate(to: item.path)
            return
        }
        if provider.isRemote {
            fetchToTemporary(item) { url in
                NSWorkspace.shared.open(url)
            }
        } else {
            NSWorkspace.shared.open(URL(fileURLWithPath: item.path))
        }
    }

    /// Copies a remote file into the user's Downloads folder.
    func download(_ item: FileItem) {
        guard provider.isRemote else { return }
        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Downloads")
        let destination = downloads.appendingPathComponent(item.name)
        transferNote = "Downloading \(item.name)…"
        provider.download(item.path, to: destination) { [weak self] result in
            switch result {
            case .success(let url):
                self?.transferNote = "Saved to \(url.path)"
                NSWorkspace.shared.activateFileViewerSelecting([url])
            case .failure(let error):
                self?.transferNote = nil
                self?.fail(error)
            }
        }
    }

    /// Prompts for local files and uploads them into the current directory.
    func promptUpload() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.prompt = "Upload"
        guard panel.runModal() == .OK else { return }
        upload(panel.urls)
    }

    func upload(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        var remaining = urls.count
        transferNote = "Uploading \(remaining) item\(remaining == 1 ? "" : "s")…"
        for url in urls {
            provider.upload(url, toDirectory: directory) { [weak self] result in
                remaining -= 1
                if case .failure(let error) = result {
                    self?.fail(error)
                }
                if remaining == 0 {
                    self?.transferNote = nil
                    self?.reload()
                }
            }
        }
    }

    func delete(_ item: FileItem) {
        provider.delete(item) { [weak self] result in
            switch result {
            case .success:
                self?.reload()
            case .failure(let error):
                self?.fail(error)
            }
        }
    }

    func revealInFinder() {
        guard !provider.isRemote else { return }
        let target = selection ?? directory
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: target)])
    }

    func copyPath(_ item: FileItem) {
        NSPasteboard.general.clearContents()
        let value = provider.isRemote
            ? "\(sftpURLPrefix)\(item.path)"
            : item.path
        NSPasteboard.general.setString(value, forType: .string)
    }

    /// A Markdown file shown rendered, in a sheet; a remote one comes down to a
    /// temporary copy first. What the preview can and cannot do is
    /// `MarkdownHTML`'s, and a file too big to be a document is not read.
    func previewMarkdown(_ item: FileItem) {
        guard !item.isDirectory, MarkdownHTML.isMarkdownFile(named: item.name) else { return }
        if let size = item.size, size > Int64(MarkdownPreview.maxBytes) {
            say("\(item.name) is too large to preview. Open it instead.")
            return
        }
        if provider.isRemote {
            fetchToTemporary(item) { [weak self] url in
                self?.showMarkdown(at: url, title: item.name)
            }
        } else {
            showMarkdown(at: URL(fileURLWithPath: item.path), title: item.name)
        }
    }

    /// A file in the system's Quick Look panel. A remote one comes down to a
    /// copy in a folder of its own first, within `QuickLookPolicy`'s limit, and
    /// the copy is removed when the panel closes. Nothing is run or opened.
    func quickLook(_ item: FileItem) {
        if let refusal = QuickLookPolicy.refusal(isDirectory: item.isDirectory, isRemote: provider.isRemote, size: item.size) {
            if refusal != .folder { say(QuickLookPolicy.message(refusal, name: item.name)) }
            return
        }
        guard provider.isRemote else {
            if QuickLookPresenter.isRegularFile(atPath: item.path) {
                QuickLookPresenter.shared.show(URL(fileURLWithPath: item.path))
            } else {
                say("\(item.name) is not a plain file, so it can't be previewed.")
            }
            return
        }
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("iTERMiNAL", isDirectory: true)
            .appendingPathComponent("QuickLook-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            say("Could not make room to fetch \(item.name).")
            return
        }
        let destination = folder.appendingPathComponent(QuickLookPolicy.safeFileName(item.name))
        transferNote = "Fetching \(item.name)…"
        provider.download(item.path, to: destination) { [weak self] result in
            self?.transferNote = nil
            switch result {
            case .success(let url):
                QuickLookPresenter.shared.show(url, scratchFolder: folder)
            case .failure(let error):
                try? FileManager.default.removeItem(at: folder)
                self?.fail(error)
            }
        }
    }

    private func showMarkdown(at url: URL, title: String) {
        guard let text = MarkdownPreview.readText(at: url) else {
            say("\(title) could not be read as a text file.")
            return
        }
        markdownPreview = MarkdownDocument(title: title, html: MarkdownHTML.page(text, title: title))
    }

    private var sftpURLPrefix: String {
        guard let sftp = provider as? SFTPFileSystemProvider else { return "" }
        return "sftp://\(sftp.connection.destination)"
    }

    private func fetchToTemporary(_ item: FileItem, completion: @escaping (URL) -> Void) {
        let temporary = FileManager.default.temporaryDirectory
            .appendingPathComponent("iTERMiNAL", isDirectory: true)
        try? FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
        let destination = temporary.appendingPathComponent(item.name)
        transferNote = "Fetching \(item.name)…"
        provider.download(item.path, to: destination) { [weak self] result in
            self?.transferNote = nil
            switch result {
            case .success(let url):
                completion(url)
            case .failure(let error):
                self?.fail(error)
            }
        }
    }

    /// A transfer or change that failed. A remote host's failure arrives
    /// already read, and is shown with what to do about it; anything else is
    /// just its message.
    private func fail(_ error: Error) {
        if case FileProviderError.remote(let problem) = error {
            operationProblem = problem
        } else {
            errorMessage = error.localizedDescription
        }
    }

    func dismissError() {
        errorMessage = nil
        operationProblem = nil
    }

    /// The connection a remote problem is about.
    var remoteConnection: SSHConnection? {
        (provider as? SFTPFileSystemProvider)?.connection
    }

    /// What a button on a remote problem does. Editing the connection is the
    /// one thing the view does for itself: it needs the Settings window.
    func perform(_ action: RemoteAction) {
        switch action {
        case .tryAgain:
            reload()
        case .signInInTerminal:
            guard let connection = remoteConnection else { return }
            // Already signed in in a tab: nothing to open, only to look again.
            if SSHControlSocket.liveSocket(for: connection, base: NSTemporaryDirectory()) != nil {
                reload()
                return
            }
            // A tab whose sign-in this browser then uses; it says so when it
            // could not be set up that way.
            if let note = WorkspaceStore.shared.newSharedSignIn(for: connection) {
                errorMessage = note
            }
        case .runInLocalTerminal(_, let command):
            WorkspaceStore.shared.newTab(typing: command)
        case .openLocalNetworkSettings:
            LocalNetworkPermission.openSettings()
        case .editConnection:
            break
        }
    }

    var abbreviatedPath: String {
        guard !provider.isRemote else { return directory }
        let home = NSHomeDirectory()
        if directory == home { return "~" }
        if directory.hasPrefix(home + "/") {
            return "~" + directory.dropFirst(home.count)
        }
        return directory
    }
}

struct FilePaneView: View {
    @ObservedObject var model: FileBrowserModel
    @EnvironmentObject private var store: WorkspaceStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @Environment(\.openSettings) private var openSettings
    @State private var showingProblemDetails = false
    @State private var compactToolbar = true
    @State private var smallToolbar = false
    /// Where only one of the preview and the list fits: which of them. Only its
    /// button changes it. Choosing a file does not, or the arrows and the
    /// second click of a double-click would land on the preview.
    @State private var listInFront = true
    @FocusState private var listFocused: Bool

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter
    }()

    private static let listMinimum: CGFloat = 180
    private static let listMaximum: CGFloat = 240
    private static let previewMinimum: CGFloat = 240

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        VStack(spacing: 0) {
            toolbar(theme: theme)
            FadedDivider()
            content(theme: theme)
            if let note = model.transferNote {
                statusStrip(text: note, theme: theme, isError: false)
            } else if let problem = model.operationProblem {
                problemStrip(problem, theme: theme)
            } else if let error = model.errorMessage {
                statusStrip(text: error, theme: theme, isError: true)
            }
        }
        .background(theme.background)
        .onGeometryChange(for: Bool.self) { $0.size.width < 250 } action: { smallToolbar = $0 }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            loadDroppedFiles(providers)
            return true
        }
        .sheet(item: $model.markdownPreview) { document in
            MarkdownPreviewSheet(document: document)
                .dismissOnOutsideClick()
        }
    }

    private func toolbar(theme: Theme) -> some View {
        // Keep the location readable even when this pane is in a narrow split.
        // Use available width so a spinner or a long path never moves the list.
        let layout = compactToolbar
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: PanelMetrics.iconGap))
        return layout {
            location(theme: theme)
            actions(theme: theme)
        }
        .onGeometryChange(for: Bool.self) { $0.size.width < 480 } action: { compactToolbar = $0 }
        .foregroundStyle(theme.textSecondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    private func location(theme: Theme) -> some View {
        HStack(spacing: PanelMetrics.iconGap) {
            Button(action: model.goBack) {
                Image(systemName: "chevron.left").font(.system(size: 12))
            }
            .buttonStyle(PanelIconStyle(size: PanelMetrics.denseTarget))
            .focusEffectDisabled()
            .accessibilityLabel("Back")
            .help("Back")
            .disabled(!model.canGoBack)

            Button(action: model.goUp) {
                Image(systemName: "arrow.up").font(.system(size: 12))
            }
            .buttonStyle(PanelIconStyle(size: PanelMetrics.denseTarget))
            .focusEffectDisabled()
            .accessibilityLabel("Enclosing folder")
            .help("Enclosing folder")

            Menu {
                Button {
                    model.switchTo(connectionID: nil)
                } label: {
                    Label("This Mac", systemImage: "desktopcomputer")
                }
                if !settings.sshConnections.isEmpty {
                    Divider()
                    ForEach(settings.sshConnections) { connection in
                        Button {
                            model.switchTo(connectionID: connection.id.uuidString)
                        } label: {
                            Label(connection.name, systemImage: "network")
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: model.isRemote ? "network" : "desktopcomputer")
                        .font(.system(size: 10))
                    Text(model.provider.displayName)
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: 9))
                }
                .accessibilityElement(children: .combine)
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 7, fontSize: 11))
            .frame(maxWidth: 115, alignment: .leading)
            .layoutPriority(1)
            .accessibilityLabel("File location")
            .accessibilityValue(model.provider.displayName)
            .help(model.provider.displayName)

            Text(model.abbreviatedPath)
                .font(.system(size: 12))
                .lineLimit(1)
                .truncationMode(.head)
                .foregroundStyle(theme.textPrimary)
                .help(model.abbreviatedPath)
                .frame(maxWidth: .infinity, alignment: .leading)

            if model.isRemote, model.usesSharedSignIn {
                Image(systemName: "link")
                    .font(.system(size: 10))
                    .help("Signed in through a terminal tab. Closing that tab closes this connection.")
            }
        }
    }

    private func actions(theme: Theme) -> some View {
        HStack(spacing: PanelMetrics.iconGap) {
            if model.isLoading && !smallToolbar {
                ProgressView()
                    .controlSize(.small)
            }

            if !model.isRemote {
                Button {
                    // Read the shell's directory now rather than trusting the
                    // last value: without an OSC 7 hook the cached one is
                    // whatever the session launched in, which is what made
                    // this button look broken.
                    guard let session = store.focusedSession else { return }
                    session.refreshDirectoryFromProcess()
                    model.navigate(to: session.currentDirectory)
                } label: {
                    Image(systemName: "terminal").font(.system(size: 12))
                }
                .buttonStyle(PanelIconStyle(size: PanelMetrics.denseTarget))
                .focusEffectDisabled()
                .accessibilityLabel("Go to the focused terminal's directory")
                .help("Go to the focused terminal's directory")
                .disabled(store.focusedSession == nil)
            }

            if model.isRemote {
                Button(action: model.promptUpload) {
                    Image(systemName: "arrow.up.doc").font(.system(size: 12))
                }
                .buttonStyle(PanelIconStyle(size: PanelMetrics.denseTarget))
                .focusEffectDisabled()
                .accessibilityLabel("Upload files here")
                .help("Upload files here")
            }

            Button(action: model.reload) {
                Image(systemName: "arrow.clockwise").font(.system(size: 12))
            }
            .buttonStyle(PanelIconStyle(size: PanelMetrics.denseTarget))
            .focusEffectDisabled()
            .accessibilityLabel("Refresh")
            .help("Refresh")

            if !model.isRemote {
                Button(action: model.revealInFinder) {
                    Image(systemName: "arrow.up.forward.app").font(.system(size: 12))
                }
                .buttonStyle(PanelIconStyle(size: PanelMetrics.denseTarget))
                .focusEffectDisabled()
                .accessibilityLabel("Reveal in Finder")
                .help("Reveal in Finder")
            }

            if compactToolbar {
                Spacer(minLength: 0)
            } else {
                Rectangle()
                    .fill(theme.surfaceBorder)
                    .frame(width: 1, height: 14)
            }

            if smallToolbar {
                Menu {
                    Toggle("Show Preview", isOn: $model.showPreview)
                    Toggle("Show File Tree", isOn: $model.showTree)
                    Toggle("Wrap Long Lines", isOn: $model.wordWrap)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(PanelIconStyle(size: PanelMetrics.denseTarget))
                .accessibilityLabel("File view options")
                .help("File view options")
            } else {
                optionToggle("eye", isOn: $model.showPreview, theme: theme,
                             help: "Preview the selected file")
                optionToggle("list.bullet", isOn: $model.showTree, theme: theme,
                             help: "Show or hide the file tree")
                optionToggle("text.justify.left", isOn: $model.wordWrap, theme: theme,
                             help: "Wrap long lines in the preview")
            }

            PopOutButton()
        }
    }

    private func optionToggle(_ icon: String, isOn: Binding<Bool>, theme: Theme, help: String) -> some View {
        Button { isOn.wrappedValue.toggle() } label: {
            Image(systemName: icon)
                .foregroundStyle(isOn.wrappedValue ? theme.textPrimary : theme.textSecondary)
                .frame(width: 24, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isOn.wrappedValue ? theme.surface : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
        .accessibilityAddTraits(isOn.wrappedValue ? .isSelected : [])
    }

    /// The listing and the preview, side by side as in Claude Code's file
    /// view: the preview on the left, the tree on the right.
    @ViewBuilder
    private func content(theme: Theme) -> some View {
        let previewing = model.showPreview && !isPreviewEmpty
        if model.showTree {
            GeometryReader { space in
                let narrow = space.size.width < Self.previewMinimum + Self.listMinimum + 1
                let split = previewing && !narrow
                let showsPreview = split || (previewing && !listInFront)
                let showsList = split || !showsPreview
                VStack(spacing: 0) {
                    // There whatever is chosen: coming and going with the
                    // selection, it would move the list between two clicks.
                    if narrow && model.showPreview {
                        narrowBar(theme: theme, canPreview: previewing)
                        FadedDivider()
                    }
                    // One list at every width and for every selection, so its
                    // place, its focus and a double-click in progress survive a
                    // file that can be previewed being chosen.
                    PreviewAndList(split: split, previewMinimum: Self.previewMinimum,
                                   listMinimum: Self.listMinimum, listMaximum: Self.listMaximum) {
                        // Gone, not only unseen: its text could still take the keyboard.
                        ZStack { if showsPreview { FilePreviewView(model: model, theme: theme) } }
                        Rectangle().fill(theme.surfaceBorder)
                            .opacity(split ? 1 : 0)
                        listing(theme: theme)
                            .opacity(showsList ? 1 : 0)
                            .allowsHitTesting(showsList)
                            .disabled(!showsList)
                            .accessibilityHidden(!showsList)
                    }
                }
            }
            // Nothing left to preview, so the next file chosen is chosen in the list.
            .onChange(of: previewing) { _, now in if !now { listInFront = true } }
        } else if previewing {
            FilePreviewView(model: model, theme: theme)
        } else {
            VStack {
                Spacer()
                Text(model.showPreview ? "Select a file to preview" : "Tree and preview are hidden")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textSecondary)
                Spacer()
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func narrowBar(theme: Theme, canPreview: Bool) -> some View {
        HStack {
            Button {
                listInFront.toggle()
                // Back on the list, the arrows go on from where they were.
                if listInFront { DispatchQueue.main.async { listFocused = true } }
            } label: {
                Label(listInFront ? "Show Preview" : "Back to Files",
                      systemImage: listInFront ? "eye" : "chevron.left")
            }
            .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 8))
            .disabled(!canPreview)
            .help(canPreview ? "" : "Select a file to preview it")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, PanelMetrics.inset)
        .padding(.vertical, PanelMetrics.iconGap)
    }

    private var isPreviewEmpty: Bool {
        if case .none = model.preview { return true }
        return false
    }

    @ViewBuilder
    private func listing(theme: Theme) -> some View {
        if let problem = model.listingProblem, !model.isLoading {
            // Not "Empty folder": the folder was never read.
            RemoteProblemView(problem: problem, theme: theme, perform: perform)
        } else if model.items.isEmpty {
            VStack {
                Spacer()
                Text(model.isLoading ? "Loading…" : "Empty folder")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textSecondary)
                Spacer()
            }
            .frame(maxWidth: .infinity)
        } else {
            List(model.items, selection: $model.selection) { item in
                FileRowView(item: item, dateFormatter: Self.dateFormatter)
                    .tag(item.path)
                    .contentShape(Rectangle())
                    .gesture(TapGesture(count: 2).onEnded { model.open(item) })
                    .simultaneousGesture(TapGesture().onEnded { model.selection = item.path })
                    .contextMenu {
                        Button("Open") { model.open(item) }
                        if !item.isDirectory {
                            Button("Quick Look") { model.quickLook(item) }
                        }
                        // A file on this Mac: a remote one would have to be
                        // fetched first, and a log can be large.
                        if !item.isDirectory && !model.isRemote {
                            Button("Analyze Log…") { store.analyzeLog(at: item.path) }
                        }
                        // A collection is a folder on this Mac; a remote file
                        // would have to come down first.
                        if !item.isDirectory && !model.isRemote,
                           HTTPCollections.fileExtensions.contains((item.name as NSString).pathExtension.lowercased()) {
                            Button("Open in \(RailItem.http.title)") { store.openHTTPFile(at: item.path) }
                        }
                        if !item.isDirectory && !model.isRemote,
                           DataFormat.fileExtensions.contains((item.name as NSString).pathExtension.lowercased()) {
                            Button("Open in Data") { store.openDataFile(at: item.path) }
                        }
                        if !item.isDirectory && MarkdownHTML.isMarkdownFile(named: item.name) {
                            Button("Preview Markdown") { model.previewMarkdown(item) }
                        }
                        // Local files only, for the same reason as the log:
                        // a remote file would have to come down first. The
                        // #HEX panel reads a window at a time, so any size
                        // opens; Bytes holds every byte, so only a small
                        // file is offered.
                        if !item.isDirectory && !model.isRemote {
                            Button("Open in #HEX") { store.openInBytes(path: item.path) }
                            if let size = item.size, WorkspaceStore.fitsByteTools(byteCount: Int(clamping: size)) {
                                Button("Send to Bytes") {
                                    if let problem = store.sendFileToByteTools(path: item.path) {
                                        model.say(problem)
                                    }
                                }
                            }
                        }
                        if model.isRemote {
                            Button("Download to Downloads") { model.download(item) }
                        } else {
                            // A file opens its containing directory: `cd` to a
                            // file is not a thing, and the directory is what
                            // you actually wanted to be in.
                            Button("Open in Terminal") {
                                store.newTab(directory: item.isDirectory
                                    ? item.path
                                    : (item.path as NSString).deletingLastPathComponent)
                            }
                            if !item.isDirectory {
                                Button("Edit in Terminal") {
                                    if let problem = store.editFile(at: item.path) {
                                        model.say(problem)
                                    }
                                }
                            }
                            Button("Reveal in Finder") {
                                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.path)])
                            }
                        }
                        Divider()
                        // The file itself, so Paste in Finder (or a mail
                        // message) makes a copy; a remote file is not here to
                        // copy.
                        if !model.isRemote {
                            Button("Copy File") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.writeObjects([URL(fileURLWithPath: item.path) as NSURL])
                            }
                        }
                        Button("Copy Name") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(item.name, forType: .string)
                        }
                        Button("Copy Path") { model.copyPath(item) }
                        Divider()
                        Button(model.isRemote ? "Delete" : "Move to Trash", role: .destructive) {
                            model.delete(item)
                        }
                    }
            }
            .focused($listFocused)
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
            // Space, as in Finder. A folder is left alone, so the key does
            // nothing there rather than complain.
            .onKeyPress(.space) {
                guard let path = model.selection,
                      let item = model.items.first(where: { $0.path == path }),
                      !item.isDirectory else { return .ignored }
                model.quickLook(item)
                return .handled
            }
        }
    }

    private var dismissProblem: some View {
        Button { model.dismissError() } label: { Image(systemName: "xmark") }
            .buttonStyle(PanelIconStyle())
            .accessibilityLabel("Dismiss file error")
            .help("Dismiss file error")
    }

    private func statusStrip(text: String, theme: Theme, isError: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: isError ? "exclamationmark.triangle" : "arrow.left.arrow.right")
                .font(.system(size: 10))
            Text(text)
                .font(.system(size: 11))
                .lineLimit(2)
                .help(text)
                .textSelection(.enabled)
            Spacer(minLength: 0)
            if isError {
                dismissProblem
            }
        }
        .foregroundStyle(isError ? Color.ink(.danger) : theme.textSecondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(theme.surface)
    }

    /// A remote transfer or change that failed: the one line, and the rest —
    /// what happened, what to do, what `sftp` said — a click away. The line
    /// used to be `sftp`'s own text cut off after two rows.
    private func problemStrip(_ problem: RemoteProblem, theme: Theme) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 10))
            Text(problem.title)
                .font(.system(size: 11))
                .lineLimit(2)
                .help(problem.title)
            Spacer(minLength: 0)
            Button("Details") { showingProblemDetails = true }
                .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 6, fontSize: 11))
                .accessibilityLabel("Show file error details")
                .popover(isPresented: $showingProblemDetails, arrowEdge: .top) {
                    RemoteProblemView(problem: problem, theme: theme) { action in
                        showingProblemDetails = false
                        perform(action)
                    }
                    .frame(width: 380, height: 440)
                }
            dismissProblem
        }
        .foregroundStyle(Color.ink(.danger))
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(theme.surface)
    }

    private func perform(_ action: RemoteAction) {
        if action == .editConnection {
            SettingsNavigator.request(.connections)
            openSettings()
        } else {
            model.perform(action)
        }
    }

    private func loadDroppedFiles(_ providers: [NSItemProvider]) {
        // loadObject calls back on an arbitrary queue, so the shared array
        // needs a lock — appending from several at once would corrupt it.
        let collected = DroppedURLs()
        let group = DispatchGroup()
        for provider in providers {
            group.enter()
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url { collected.append(url) }
                group.leave()
            }
        }
        group.notify(queue: .main) {
            model.upload(collected.urls)
        }
    }
}

enum FilePreviewState {
    case none
    case loading
    case message(String)
    case text(name: String, text: String, truncated: Bool)
}

/// The selected file's text with line numbers, wrapping or scrolling sideways
/// according to the pane's word-wrap toggle. The text itself is
/// `FilePreviewTextView`.
private struct FilePreviewView: View {
    @ObservedObject var model: FileBrowserModel
    let theme: Theme

    var body: some View {
        switch model.preview {
        case .none:
            EmptyView()
        case .loading:
            note("Loading…")
        case .message(let text):
            note(text)
        case .text(let name, let text, let truncated):
            VStack(alignment: .leading, spacing: 0) {
                Text(name)
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                FadedDivider()
                FilePreviewTextView(
                    text: text,
                    wrap: model.wordWrap,
                    textColor: NSColor(theme.textPrimary),
                    numberColor: NSColor(theme.textSecondary).withAlphaComponent(0.6)
                )
                if truncated {
                    Text("Preview cut off — open the file to see the rest.")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func note(_ text: String) -> some View {
        VStack {
            Spacer()
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

/// Lock-guarded accumulator for drag-and-drop, whose callbacks arrive on
/// whatever queue the item provider chooses.
private final class DroppedURLs {
    private let lock = NSLock()
    private var storage: [URL] = []

    func append(_ url: URL) {
        lock.lock()
        storage.append(url)
        lock.unlock()
    }

    var urls: [URL] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}

private struct FileRowView: View {
    let item: FileItem
    let dateFormatter: DateFormatter

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    /// Increased on the selected row of a focused list, which sits on the
    /// accent-coloured highlight.
    @Environment(\.backgroundProminence) private var prominence

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        // On the highlight, the system's own styles, which turn light to read
        // against it. The theme's colours stay as they are, so its greys and
        // an accent folder would sink into an accent highlight.
        let onHighlight = prominence == .increased
        let primary = onHighlight ? AnyShapeStyle(.primary) : AnyShapeStyle(theme.textPrimary)
        let secondary = onHighlight ? AnyShapeStyle(.secondary) : AnyShapeStyle(theme.textSecondary)
        HStack(spacing: 8) {
            Image(systemName: item.isDirectory ? "folder.fill" : "doc")
                .font(.system(size: 12))
                // `.tint`, not `Color.accentColor`: the app's accent is applied
                // as a tint on the window's content, and `Color.accentColor`
                // is the system's.
                .foregroundStyle(item.isDirectory ? (onHighlight ? primary : AnyShapeStyle(.tint)) : secondary)
                .frame(width: 16)
            // The name comes first. The date takes what room is left: in
            // full, then the day alone, then a line of its own (item 25).
            if let modified = item.modified {
                ViewThatFits(in: .horizontal) {
                    line(date: dateFormatter.string(from: modified), primary: primary, secondary: secondary)
                    line(date: Self.day.string(from: modified), primary: primary, secondary: secondary)
                    VStack(alignment: .leading, spacing: 1) {
                        name(primary)
                        Text(Self.day.string(from: modified))
                            .font(.system(size: 10))
                            .foregroundStyle(secondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                name(primary)
                Spacer(minLength: 0)
            }
        }
        .help(spoken)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .padding(.vertical, 1)
    }

    private static let day: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .none
        return formatter
    }()

    private var spoken: String {
        [item.name, item.isDirectory ? "folder" : nil,
         item.modified.map { "modified " + dateFormatter.string(from: $0) }]
            .compactMap { $0 }.joined(separator: ", ")
    }

    /// Cut in the middle, so a long name keeps its extension.
    private func name(_ style: AnyShapeStyle) -> some View {
        Text(item.name)
            .font(.system(size: 12))
            .foregroundStyle(style)
            .lineLimit(1)
            .truncationMode(.middle)
    }

    private func line(date: String, primary: AnyShapeStyle, secondary: AnyShapeStyle) -> some View {
        HStack(spacing: 8) {
            name(primary)
            Spacer(minLength: 0)
            Text(date)
                .font(.system(size: 10))
                .foregroundStyle(secondary)
                .lineLimit(1)
        }
    }
}

/// The preview on the left of the list, or, where they do not both fit, each
/// filling the space with the other kept behind it.
private struct PreviewAndList: Layout {
    let split: Bool
    let previewMinimum: CGFloat
    let listMinimum: CGFloat
    let listMaximum: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        let list = min(listMaximum, max(listMinimum, bounds.width - 1 - previewMinimum * 1.5))
        let preview = bounds.width - 1 - list
        let widths: [CGFloat] = split ? [preview, 1, list] : [bounds.width, 1, bounds.width]
        let starts: [CGFloat] = split ? [0, preview, preview + 1] : [0, 0, 0]
        for (index, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: bounds.minX + starts[index], y: bounds.minY),
                          proposal: ProposedViewSize(width: widths[index], height: bounds.height))
        }
    }
}
