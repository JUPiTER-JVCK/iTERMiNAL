import SwiftUI
import AppKit

/// Command Studio: programs on the left, and for the one chosen its flags
/// and the commands people reach for.
///
/// Typing in the search field narrows the list to the programs that match, best
/// first, as fzf does; the commands that matched are listed first on the page
/// with their matching letters emphasised. Insert takes a command back to the
/// terminal and puts it in the composer's input, no further — it is not run, and
/// any `{{placeholder}}` in it is left for you to fill in.
struct CommandCenterView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var workspace: WorkspaceStore
    @ObservedObject private var commandCenter = CommandCenterStore.shared
    @ObservedObject var workbench: WorkbenchModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @Environment(\.openSettings) private var openSettings

    @FocusState private var searchFocused: Bool
    @AppStorage("studio.explanationDepth") private var depth = StudioDepth.guided
    @AppStorage("studio.savedExamples") private var savedExampleData = Data()
    @State private var savedTab = false
    private var section: StudioSection {
        get { workbench.section }
        nonmutating set { workbench.section = newValue }
    }
    @State private var copiedKey: String?
    @State private var showAllExamples = false
    @State private var expandedSubcommands: Set<String> = []
    @State private var manualOpen: Set<String> = []
    /// The width the page has: a side panel can be much narrower than a window.
    /// Zero until measured, so the page is not built once for a guess and again for the truth.
    @State private var width: CGFloat = 0
    @State private var pageHeight: CGFloat = 0
    /// Measured, to work out what is left for the draft under them.
    @State private var headerHeight: CGFloat = 0
    @State private var askHeight: CGFloat = 0
    @State private var searchHeight: CGFloat = 0
    @State private var rowHeight: CGFloat = 28
    /// With room for one column: the program's page rather than the list.
    @State private var reading = false

    /// The flag's own column, and the arrow's: the descriptions and the subcommands line up on them.
    private static let flagColumn: CGFloat = 190
    private static let chevronColumn: CGFloat = 16
    private static let blueprintWidth: CGFloat = 380
    private static let detailTop = "command-center-detail-top"

    private var fit: PanelFit.Studio { PanelFit.studio(width: Double(width)) }
    /// Wide enough for the Blueprint to have a column. When not, the draft offers it as a mode.
    private var showsBlueprint: Bool { fit.sideBlueprint }
    private var programWidth: CGFloat { CGFloat(fit.programs) }
    /// A program's page is too narrow to keep things side by side.
    private var narrowDetail: Bool {
        (fit.oneColumn ? width : width - programWidth - (showsBlueprint ? Self.blueprintWidth : 0)) < 480
    }

    /// What the draft may take: the page less its controls, the assistant's
    /// part, and the search with three whole programs under it.
    private var draftRoom: CGFloat {
        let list = searchHeight + rowHeight * 3 + 2 * 2 + 16
        return pageHeight - headerHeight - askHeight - list - 1
    }

    var body: some View {
        GeometryReader { space in
            ZStack(alignment: .topLeading) {
                if width > 0 { page }
            }
                .frame(width: space.size.width, height: space.size.height, alignment: .topLeading)
                .onAppear { width = space.size.width; pageHeight = space.size.height }
                .onChange(of: space.size.width) { _, new in width = new }
                .onChange(of: space.size.height) { _, new in pageHeight = new }
        }
    }

    private var page: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    layoutControls
                    Spacer(minLength: 0)
                    Picker("Explanation depth", selection: $depth) {
                        ForEach(StudioDepth.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                    .help("Choose how much detail explanations show")
                }
                .padding(.horizontal, 12)
                .padding(.top, 6)
                PanelChoice(title: "Command Studio view",
                            options: StudioSection.allCases.map { PanelChoiceOption(value: $0, label: $0.rawValue) },
                            selection: $workbench.section)
                .padding(.horizontal, PanelMetrics.inset)
                .padding(.vertical, 8)
                FadedDivider()
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
            sectionContent(theme: theme)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // Before the sheet, which keeps the system's buttons.
        .buttonStyle(StudioButtonStyle(theme: theme))
        .environment(\.studioDepth, depth)
        .onAppear {
            // Asked for before the Studio was open, when nothing heard it.
            if commandCenter.pageAsked {
                commandCenter.pageAsked = false
                reading = true
            }
            searchFocused = section == .reference && !workbench.expanded
                && (workbench.editorFocus == nil || workbench.editorFocus == .search)
        }
        .onChange(of: workbench.editorFocusRequest) { _, _ in
            if workbench.editorFocus == .search, section == .reference, !workbench.expanded {
                searchFocused = true
            }
        }
        .onChange(of: searchFocused) { _, focused in
            if focused { workbench.editorFocus = .search }
        }
        .onChange(of: section) { _, newSection in
            searchFocused = newSection == .reference && !workbench.expanded
        }
        .onChange(of: commandCenter.referenceRequest) { _, _ in
            workbench.expanded = false
            section = .reference
            reading = true
            commandCenter.pageAsked = false
            searchFocused = !fit.oneColumn
        }
        .onChange(of: commandCenter.selectedProgram) { _, _ in
            showAllExamples = false
            expandedSubcommands = []
        }
        // Shown before anything is sent: where it goes, and every character of it.
        .sheet(isPresented: Binding(
            get: { isConfirming },
            set: { shown in
                if !shown && isConfirming { commandCenter.cancelAsk() }
            }
        )) {
            CommandCenterAskSheet(commandCenter: commandCenter)
        }
    }

    private var layoutControls: some View {
        let full = workspace.arrangement(of: .commandCenter) == .fillWindow
        return Button(full ? "Return to Inspector" : "Open Full Workspace",
                      systemImage: full ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") {
            if full {
                workspace.setArrangement(workbench.priorArrangement, for: .commandCenter)
            } else {
                workbench.priorArrangement = workspace.arrangement(of: .commandCenter)
                workspace.setArrangement(.fillWindow, for: .commandCenter)
            }
            workbench.editorFocusRequest += 1
        }
        .controlSize(.small)
    }

    @ViewBuilder
    private func sectionContent(theme: Theme) -> some View {
        switch section {
        case .reference, .build:
            let standaloneBuild = section == .build
            let fillsPage = standaloneBuild || workbench.expanded
            let showsSideBlueprint = !standaloneBuild && showsBlueprint
            if !fillsPage {
                VStack(spacing: 0) { askPanel(theme: theme) }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { askHeight = $0 }
                HStack(spacing: 0) {
                    programsAndPage(theme: theme)
                    if showsSideBlueprint {
                        FadedDivider(axis: .vertical)
                        blueprintColumn(theme: theme)
                    }
                }
                FadedDivider()
            }
            HStack(alignment: .top, spacing: 0) {
                WorkbenchDock(model: workbench, theme: theme, accent: settings.accentColor,
                              width: width - (fillsPage && showsSideBlueprint ? Self.blueprintWidth + 1 : 0),
                              showsBlueprint: showsSideBlueprint, room: fillsPage ? nil : draftRoom,
                              standaloneBuild: standaloneBuild, onInsert: workspace.insertIntoComposer)
                if fillsPage, showsSideBlueprint {
                    FadedDivider(axis: .vertical)
                    blueprintColumn(theme: theme)
                }
            }
        case .explain, .validate:
            StudioCommandBar(model: workbench, theme: theme, collapsed: .constant(false),
                             showsLayoutControls: false, onInsert: workspace.insertIntoComposer)
                .padding(.top, 8)
                .focusSection()
            FadedDivider()
            if section == .explain {
                ScrollView {
                    BlueprintPanel(model: workbench, theme: theme, accent: settings.accentColor)
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .focusSection()
            } else {
                StudioValidation(model: workbench, theme: theme, accent: settings.accentColor, session: workspace.focusedSession)
                    .focusSection()
            }
        case .learn:
            StudioLearn(model: workbench, theme: theme)
        case .history:
            if let session = workspace.focusedSession {
                TerminalBlockList(session: session)
            } else {
                Text("Focus a terminal to see its command history.")
                    .foregroundStyle(theme.textSecondary)
                    .padding(16)
            }
        case .saved:
            PanelChoice(title: "Saved view",
                        options: [PanelChoiceOption(value: false, label: "Skills"),
                                  PanelChoiceOption(value: true, label: "Favorites")],
                        selection: $savedTab)
            .padding(PanelMetrics.inset)
            if savedTab {
                StudioFavorites(data: $savedExampleData, theme: theme) { item in
                    workbench.set(item.command)
                    section = .build
                }
            } else {
                SkillsView(studio: .init(draft: workbench.text, openReference: commandCenter.showReference))
            }
        }
    }

    private func blueprintColumn(theme: Theme) -> some View {
        ScrollView {
            BlueprintPanel(model: workbench, theme: theme, accent: settings.accentColor)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: Self.blueprintWidth)
        .focusSection()
    }

    /// The same list and the same page whether they share the width or take
    /// turns, so both scroll positions and the search keep through a resize.
    /// With room for one, the other takes no clicks or keys.
    private func programsAndPage(theme: Theme) -> some View {
        let hidesList = fit.oneColumn && reading
        let hidesPage = fit.oneColumn && !reading
        return ProgramsAndPage(programs: fit.oneColumn ? nil : programWidth) {
            programColumn(theme: theme)
                .opacity(hidesList ? 0 : 1)
                .disabled(hidesList)
                .accessibilityHidden(hidesList)
                .focusSection()
            FadedDivider(axis: .vertical)
                .opacity(fit.oneColumn ? 0 : 1)
            VStack(alignment: .leading, spacing: 0) {
                if fit.oneColumn {
                    Button("Programs", systemImage: "chevron.left") {
                        reading = false
                        searchFocused = true
                    }
                    .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget))
                    .padding(.horizontal, PanelMetrics.inset)
                    .padding(.top, PanelMetrics.compact)
                }
                detail(theme: theme)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .opacity(hidesPage ? 0 : 1)
            .disabled(hidesPage)
            .accessibilityHidden(hidesPage)
            .focusSection()
        }
    }

    private var isConfirming: Bool {
        if case .confirming = commandCenter.ask { return true }
        return false
    }

    // MARK: Header and search

    /// Mode and Ask AI, in one narrow row under the search field.
    private func modeRow(theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                PanelChoice(title: "Search by",
                            options: CommandCenterSearchMode.allCases.map { PanelChoiceOption(value: $0, label: $0.title) },
                            selection: $commandCenter.mode)
                .help("Letters finds what contains them in order, as fzf does: gitcm finds git commit -m. Words finds what a sentence means: undo my last commit. Auto decides from what you typed.")
                Button {
                    commandCenter.beginAsk(workspaceID: workspace.currentWorkspace?.id)
                } label: {
                    Image(systemName: "sparkles")
                }
                .controlSize(.small)
                .disabled(!commandCenter.isSearching)
                .accessibilityLabel("Ask AI")
                .help("Ask the AI assistant to pick from the commands closest to what you typed. You see exactly what would be sent, and where, before anything is.")
            }
            if let caption = modeCaption {
                Text(caption)
                    .font(.system(size: 10))
                    .foregroundStyle(theme.textSecondary)
            }
        }
    }

    /// Which way an Auto search went, so it is never a mystery why a result is there.
    private var modeCaption: String? {
        guard commandCenter.mode == .auto, commandCenter.isSearching else { return nil }
        return commandCenter.resolvedMode == .natural ? "Matching by meaning" : "Matching letters"
    }

    private func searchField(theme: Theme) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12))
                .foregroundStyle(theme.textSecondary)
            TextField("Search or describe a task", text: $commandCenter.query)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($searchFocused)
                .autocorrectionDisabled()
                // Return takes the best match, as in fzf; ↑ ↓ move down the list
                // of programs, and Esc clears what is typed.
                .onSubmit {
                    if let example = commandCenter.bestExampleInSelection { insert(example) }
                }
                .onKeyPress(.upArrow) {
                    commandCenter.moveSelection(by: -1)
                    return .handled
                }
                .onKeyPress(.downArrow, phases: [.down, .repeat]) { press in
                    guard !press.modifiers.contains(.command) || !fit.oneColumn else { return .ignored }
                    commandCenter.moveSelection(by: 1)
                    return .handled
                }
                // One column at a time: the key, beside the button, that turns to the page.
                .onKeyPress(keys: [.downArrow]) { press in
                    guard press.modifiers.contains(.command), fit.oneColumn, commandCenter.selectedProgram != nil else { return .ignored }
                    openPage()
                    return .handled
                }
                .onKeyPress(.escape) {
                    if commandCenter.query.isEmpty { return .ignored }
                    commandCenter.query = ""
                    return .handled
                }
            if !commandCenter.query.isEmpty {
                Button {
                    commandCenter.query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
            if fit.oneColumn, let program = commandCenter.selectedProgram {
                Button(action: openPage) { Image(systemName: "chevron.right") }
                    .buttonStyle(PanelIconStyle(size: PanelMetrics.denseTarget))
                    .focusEffectDisabled()
                    .help("Open \(program) (⌘↓)")
                    .accessibilityLabel("Open \(program)")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(theme.surface)
        )
    }

    private func openPage() {
        reading = true
        searchFocused = false
    }

    // MARK: The assistant

    /// The assistant's part, between the search and the list: working, its picks, or why
    /// there are none. It is about the words typed, so it goes when they change.
    @ViewBuilder
    private func askPanel(theme: Theme) -> some View {
        switch commandCenter.ask {
        case .idle, .confirming:
            EmptyView()
        case .preparing:
            askBanner(theme: theme) {
                ProgressView().controlSize(.small)
                Text("Choosing what to ask about…")
            }
        case .asking:
            askBanner(theme: theme) {
                ProgressView().controlSize(.small)
                Text("Asking \(AssistantDestination.describe(baseURL: settings.assistantBaseURL).name)…")
                Spacer(minLength: 0)
                Button("Cancel") { commandCenter.cancelAsk() }
                    .controlSize(.small)
            }
        case .notConfigured:
            askBanner(theme: theme) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Text("The AI assistant isn't set up yet.")
                Button("Open Settings → AI") {
                    SettingsNavigator.request(.ai)
                    openSettings()
                }
                .controlSize(.small)
                Spacer(minLength: 0)
                dismissButton
            }
        case .failed(let message):
            askBanner(theme: theme) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Text(message)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                dismissButton
            }
        case .answered(let question, let picks):
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .foregroundStyle(theme.textSecondary)
                    Text(picks.isEmpty ? "The assistant found nothing in Command Studio that answers that." : "Picked by the assistant")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                    Spacer(minLength: 0)
                    if picks.isEmpty {
                        Button("Ask @ai in the terminal") {
                            workspace.insertIntoComposer("@ai " + question)
                        }
                        .controlSize(.small)
                        .help("Put your question in the composer as an @ai request. Nothing is sent until you press Return.")
                    }
                    dismissButton
                }
                if !picks.isEmpty {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(picks, id: \.number) { pick in
                                VStack(alignment: .leading, spacing: 4) {
                                    Button(pick.program) {
                                        commandCenter.selectedProgram = pick.program
                                        reading = true
                                    }
                                        .buttonStyle(.link)
                                        .font(.system(size: 11, design: .monospaced))
                                        .help("Open this program")
                                    exampleCard(
                                        CommandCenterExample(description: pick.description, command: pick.command),
                                        key: "pick#\(pick.number)",
                                        hit: nil,
                                        theme: theme
                                    )
                                }
                            }
                        }
                    }
                    .frame(maxHeight: 220)
                    Text("Chosen by a model from the list it was sent. It can be wrong; nothing here is run until you insert it and press Return.")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textSecondary)
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 12)
            .background(theme.surface.opacity(0.5))
            FadedDivider()
        }
    }

    private func askBanner<Content: View>(theme: Theme, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8, content: content)
                .font(.system(size: 12))
                .foregroundStyle(theme.textPrimary)
                .padding(.horizontal, 28)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.surface.opacity(0.5))
            FadedDivider()
        }
    }

    private var dismissButton: some View {
        Button {
            commandCenter.cancelAsk()
        } label: {
            Image(systemName: "xmark")
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Dismiss")
    }

    // MARK: Programs

    /// The search sits at the top of the list it narrows.
    private func programColumn(theme: Theme) -> some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                searchField(theme: theme)
                modeRow(theme: theme)
            }
            .padding(.horizontal, 10)
            .padding(.top, 10)
            .padding(.bottom, 2)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { measured in
                // Without the line that says how an Auto search went, or the
                // first letter typed would fold the draft away.
                if searchHeight == 0 || !commandCenter.isSearching { searchHeight = measured }
            }
            programList(theme: theme)
        }
    }

    private func programList(theme: Theme) -> some View {
        Group {
            if commandCenter.rows.isEmpty {
                VStack(spacing: 6) {
                    Spacer()
                    Text("No program matches")
                        .font(.system(size: 13))
                        .foregroundStyle(theme.textSecondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(commandCenter.rows) { row in
                                programRow(row, theme: theme)
                                    .id(row.name)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                    }
                    .onChange(of: commandCenter.selectedProgram) { _, name in
                        if let name { proxy.scrollTo(name) }
                    }
                }
            }
        }
    }

    private func programRow(_ row: CommandCenterStore.Row, theme: Theme) -> some View {
        let selected = commandCenter.selectedProgram == row.name
        return Button {
            commandCenter.selectedProgram = row.name
            if fit.oneColumn { openPage() }
        } label: {
            HStack(spacing: 8) {
                styled(row.name, matched: row.nameIndices, placeholders: false, base: theme.textPrimary)
                    .font(.system(size: 13, design: .monospaced))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if row.matchCount > 0 {
                    Text("\(row.matchCount)")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textSecondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(selected ? theme.surface : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowHeight = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: A program's page

    @ViewBuilder
    private func detail(theme: Theme) -> some View {
        if let program = commandCenter.selection {
            ScrollViewReader { proxy in
                ScrollView {
                    // Lazy, because a page can have hundreds of examples (git has
                    // more than eight hundred) and only the ones on screen need building.
                    LazyVStack(alignment: .leading, spacing: 24) {
                        programHeader(program, theme: theme)
                            .id(Self.detailTop)
                        if let spec = CommandSpecs.spec(named: program.name) {
                            flags(spec, theme: theme)
                        }
                        manual(of: program, theme: theme)
                        examples(of: program, theme: theme)
                        footer(for: program, theme: theme)
                    }
                    .padding(.horizontal, 28)
                    .padding(.vertical, 22)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                // Another program's page starts at its top, not wherever the last one was left.
                .onChange(of: commandCenter.selectedProgram) { _, _ in
                    proxy.scrollTo(Self.detailTop, anchor: .top)
                }
            }
        } else {
            VStack(spacing: 8) {
                Spacer()
                Image(systemName: "text.book.closed")
                    .font(.system(size: 26, weight: .light))
                    .foregroundStyle(theme.textSecondary)
                if commandCenter.isSearching {
                    Text("Nothing matches “\(commandCenter.trimmedQuery)”")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(theme.textPrimary)
                    Text("Try fewer letters, or part of a program's name.")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.textSecondary)
                } else {
                    Text("Choose a program")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(theme.textPrimary)
                }
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func programHeader(_ program: CommandCenterProgram, theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(program.name)
                .font(.system(size: 22, weight: .semibold, design: .monospaced))
                .foregroundStyle(theme.textPrimary)
            Text(program.summary)
                .font(.system(size: 13))
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let address = program.url, let url = URL(string: address) {
                Link("More information", destination: url)
                    .font(.system(size: 12))
            }
            if !program.syntax.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(program.syntax, id: \.self) { line in
                        Text(line)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(theme.textPrimary)
                            .textSelection(.enabled)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(theme.surface)
                )
            }
        }
    }

    // MARK: Flags

    private func sectionTitle(_ title: String, theme: Theme) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(theme.textSecondary)
            .textCase(.uppercase)
    }

    private func flags(_ spec: CommandSpec, theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(spec.hasSubcommands ? "Flags and subcommands" : "Flags", theme: theme)
            Text("The same table the composer completes from when you press Tab.")
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
            // Lazy: some programs have a hundred flags, and building them all holds up
            // the panel as it opens.
            if !spec.options.isEmpty {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(spec.options, id: \.display) { entry in
                        flagRow(entry, theme: theme, program: spec.name, inset: spec.hasSubcommands ? Self.chevronColumn : 0)
                    }
                }
            }
            if spec.hasSubcommands {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(spec.subcommands, id: \.display) { subcommand in
                        subcommandRow(subcommand, of: spec, theme: theme)
                    }
                }
            }
        }
    }

    /// A flag's row. With a `program` it is a button: pressing it adds the flag to the Workbench's
    /// command, or takes it out again, and a flag already in the command is lit.
    @ViewBuilder
    private func flagRow(_ entry: SpecEntry, theme: Theme, program: String? = nil, subcommand: String? = nil, inset: CGFloat = 0) -> some View {
        if let program {
            let active = workbench.isActive(program: program, flag: entry, subcommand: subcommand)
            Button {
                workbench.toggle(program: program, flag: entry, subcommand: subcommand)
            } label: {
                flagRowBody(entry, theme: theme)
                    .padding(.leading, inset)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(active ? settings.accentColor.opacity(0.18) : Color.clear))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(active ? "Take this out of the draft" : "Add this to the draft")
        } else {
            flagRowBody(entry, theme: theme)
        }
    }

    /// A flag and what it does, side by side. A flag too long for its column (`sips -z <height> <width>,
    /// --resampleHeightWidth <height> <width>`) has the row to itself, and what it does goes on a second
    /// row, still in the descriptions' column, rather than being squeezed into several lines of the
    /// flag's column. Narrow, the two are always stacked.
    private func flagRowBody(_ entry: SpecEntry, theme: Theme) -> some View {
        let stacked = narrowDetail || !Self.fitsFlagColumn(entry.display)
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 1))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        return layout {
            Text(entry.display)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: stacked ? nil : Self.flagColumn, alignment: .leading)
            Text(entry.detail)
                .font(.system(size: 12))
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, stacked && !narrowDetail ? Self.flagColumn + 8 : 0)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private static let flagFont = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
    private static var flagFits: [String: Bool] = [:]

    /// Whether `display` fits on one line of the flag's column, in the font it is shown in.
    private static func fitsFlagColumn(_ display: String) -> Bool {
        if let known = flagFits[display] { return known }
        let width = (display as NSString).size(withAttributes: [.font: flagFont]).width
        let fits = width.rounded(.up) <= flagColumn
        flagFits[display] = fits
        return fits
    }

    /// A subcommand is one row, all of it a button, like a flag's. One with flags of its own opens
    /// and closes on a click, and is put in the Workbench command as it opens; one without
    /// is put in by the click. Either takes the place of any subcommand the command had, and
    /// the one the command has is lit, as a flag is.
    @ViewBuilder
    private func subcommandRow(_ subcommand: SpecEntry, of spec: CommandSpec, theme: Theme) -> some View {
        let key = subcommand.names[0]
        let options = spec.subcommandOptions[key] ?? []
        let open = expandedSubcommands.contains(key)
        let active = workbench.isActive(program: spec.name, subcommand: key)
        VStack(alignment: .leading, spacing: 2) {
            Button {
                if options.isEmpty {
                    workbench.useSubcommand(program: spec.name, subcommand: key)
                } else {
                    setExpanded(key, !open)
                    if !open { workbench.useSubcommand(program: spec.name, subcommand: key) }
                }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(theme.textSecondary)
                        .rotationEffect(.degrees(open ? 90 : 0))
                        .frame(width: Self.chevronColumn, alignment: .leading)
                        .opacity(options.isEmpty ? 0 : 1)
                    flagRowBody(subcommand, theme: theme)
                }
                .padding(.horizontal, 6).padding(.vertical, 3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(active ? settings.accentColor.opacity(0.18) : Color.clear))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(options.isEmpty ? "Put this subcommand in the draft"
                                  : (open ? "Hide this subcommand's flags" : "Show this subcommand's flags, and put it in the draft"))
            .accessibilityAddTraits(options.isEmpty ? [] : .isButton)
            .accessibilityValue(options.isEmpty ? "" : (open ? "expanded" : "collapsed"))
            if open, !options.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(options, id: \.display) { entry in
                        flagRow(entry, theme: theme, program: spec.name, subcommand: key, inset: Self.chevronColumn + 8)
                    }
                }
                .padding(.bottom, 4)
            }
        }
    }

    // MARK: Manual

    /// The program's own manual page, as installed on this Mac: the original text, not a copy
    /// of it. Closed until opened, and only then is it read, so moving down the list of
    /// programs reads nothing.
    @ViewBuilder
    private func manual(of program: CommandCenterProgram, theme: Theme) -> some View {
        let name = program.name
        VStack(alignment: .leading, spacing: 10) {
            DisclosureGroup(isExpanded: Binding(
                get: { manualOpen.contains(name) },
                set: { setManualOpen(name, $0) }
            )) {
                manualBody(name: name, theme: theme)
                    .padding(.top, 8)
            } label: {
                sectionTitle("Manual (from this Mac)", theme: theme)
            }
        }
        .onChange(of: commandCenter.selectedProgram) { _, _ in
            // A program already opened shows its page at once when it is chosen again.
            if manualOpen.contains(name) { commandCenter.loadManual(name) }
        }
    }

    @ViewBuilder
    private func manualBody(name: String, theme: Theme) -> some View {
        switch commandCenter.manuals[name] {
        case nil, .loading?:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Reading the manual page…")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textSecondary)
            }
        case .found(let excerpt)?:
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(excerpt.sections.enumerated()), id: \.offset) { _, section in
                    VStack(alignment: .leading, spacing: 4) {
                        if !section.title.isEmpty {
                            Text(section.title)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(theme.textSecondary)
                        }
                        Text(section.text)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(theme.textPrimary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(theme.surface)
                    )
                }
                HStack(spacing: 8) {
                    if excerpt.isTruncated {
                        Text("Shortened.")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.textSecondary)
                    }
                    openInTerminalButton(name: name)
                }
            }
        case .missing?:
            VStack(alignment: .leading, spacing: 8) {
                Text("There is no manual page called \(name) on this Mac. If it is installed some other way, the terminal may still find one.")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                openInTerminalButton(name: name)
            }
        case .failed(let message)?:
            VStack(alignment: .leading, spacing: 8) {
                Text("The manual page could not be read: \(message).")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textSecondary)
                HStack(spacing: 8) {
                    Button("Try again") { commandCenter.loadManual(name) }
                        .controlSize(.small)
                    openInTerminalButton(name: name)
                }
            }
        }
    }

    /// `man <name>` in the composer's input, as Insert does for a command: not run, and
    /// with the terminal's own environment, so it finds pages this app's cannot.
    @ViewBuilder
    private func openInTerminalButton(name: String) -> some View {
        if ManPage.isSafeName(name) {
            Button("Open in terminal") { workspace.insertIntoComposer("man " + name) }
                .controlSize(.small)
                .help("Go back to the terminal with man \(name) in the composer's input. It is not run.")
        }
    }

    private func setManualOpen(_ name: String, _ open: Bool) {
        if open {
            manualOpen.insert(name)
            commandCenter.loadManual(name)
        } else {
            manualOpen.remove(name)
        }
    }

    // MARK: Examples

    /// One line of the examples list. The whole page is a flat list of these, so
    /// that a page with hundreds of examples is built a screenful at a time.
    private struct ExampleItem: Identifiable {
        enum Kind {
            case title(String)
            case heading(String)
            case card(index: Int, hit: CommandCenterHit?)
        }

        let id: String
        let kind: Kind
    }

    private func exampleItems(of program: CommandCenterProgram) -> [ExampleItem] {
        var items: [ExampleItem] = []
        func addAll(title: String) {
            items.append(ExampleItem(id: "title:\(title)", kind: .title(title)))
            for (offset, group) in program.groups().enumerated() {
                if let section = group.section {
                    items.append(ExampleItem(id: "heading:\(offset)", kind: .heading(section)))
                }
                for item in group.items {
                    items.append(ExampleItem(id: "all:\(item.index)", kind: .card(index: item.index, hit: nil)))
                }
            }
        }

        let hits = commandCenter.hitsInSelection
        if hits.isEmpty {
            addAll(title: "Examples")
        } else {
            items.append(ExampleItem(id: "title:Matches", kind: .title("Matches")))
            for hit in hits {
                items.append(ExampleItem(id: "match:\(hit.example)", kind: .card(index: hit.example, hit: hit)))
            }
            if showAllExamples { addAll(title: "All examples") }
        }
        return items
    }

    @ViewBuilder
    private func examples(of program: CommandCenterProgram, theme: Theme) -> some View {
        let hits = commandCenter.hitsInSelection
        LazyVStack(alignment: .leading, spacing: 12) {
            ForEach(exampleItems(of: program)) { item in
                switch item.kind {
                case .title(let title):
                    sectionTitle(title, theme: theme)
                case .heading(let section):
                    Text(section)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .padding(.top, 6)
                case .card(let index, let hit):
                    exampleCard(program.examples[index], key: "\(program.name)#\(index)", hit: hit, theme: theme)
                }
            }
            if !hits.isEmpty && !showAllExamples && program.examples.count > hits.count {
                Button("Show all \(program.examples.count) examples") { showAllExamples = true }
            }
        }
    }

    private func exampleCard(_ example: CommandCenterExample, key: String, hit: CommandCenterHit?, theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                styled(example.description, matched: hit?.descriptionIndices ?? [], placeholders: false, base: theme.textPrimary)
                    .font(.system(size: 13))
            }
            // Narrow, the buttons go under the command so that it keeps the width.
            (narrowDetail ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                          : AnyLayout(HStackLayout(alignment: .top, spacing: 10))) {
                styled(example.command, matched: hit?.commandIndices ?? [], placeholders: true, base: theme.textPrimary)
                    .font(.system(size: 12, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 10) {
                    StudioFavoriteButton(data: $savedExampleData, example: example, theme: theme)
                    Button("Build") { workbench.set(example.command) }
                        .controlSize(.small)
                        .help("Open this as the draft to see it explained")
                    Button("Insert") { insert(example) }
                        .controlSize(.small)
                        .help("Go back to the terminal with this in the composer's input. It is not run.")
                    Button(copiedKey == key ? "Copied" : "Copy") { copy(example, key: key) }
                        .controlSize(.small)
                        .help("Copy this to the clipboard")
                }
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(theme.surface)
            )
        }
    }

    // MARK: Footer

    @ViewBuilder
    private func footer(for program: CommandCenterProgram, theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Written by hand for the versions of these tools that macOS ships. Other systems' versions can differ. The lists of flags and subcommands were written from Apple's manual pages; the Manual section shows the page installed on this Mac.")
        }
        .font(.system(size: 11))
        .foregroundStyle(theme.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Actions

    private func setExpanded(_ subcommand: String, _ open: Bool) {
        if open {
            expandedSubcommands.insert(subcommand)
        } else {
            expandedSubcommands.remove(subcommand)
        }
    }

    private func insert(_ example: CommandCenterExample) {
        workspace.insertIntoComposer(example.command)
    }

    private func copy(_ example: CommandCenterExample, key: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(example.command, forType: .string)
        copiedKey = key
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            if copiedKey == key { copiedKey = nil }
        }
    }

    // MARK: Text

    /// `text` with the characters a search matched in the accent colour and
    /// bold, and — in a command — each `{{placeholder}}` in italics, in orange,
    /// so what is yours to fill in stands out.
    private func styled(_ text: String, matched: [Int], placeholders: Bool, base: Color) -> Text {
        CommandCenterCommand.runs(text, matched: matched).reduce(Text("")) { partial, run in
            var piece = Text(run.text)
            if placeholders && run.isPlaceholder {
                piece = piece.italic().foregroundStyle(Color.ink(.caution))
            } else {
                piece = piece.foregroundStyle(run.isMatch ? settings.accentColor : base)
            }
            if run.isMatch { piece = piece.bold() }
            return partial + piece
        }
    }
}

/// Shown before a question goes to the assistant: what is asked, where it goes, and
/// — one click away — every character of it.
private struct CommandCenterAskSheet: View {
    @ObservedObject var commandCenter: CommandCenterStore
    @EnvironmentObject private var settings: AppSettings
    @State private var showing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Ask the assistant")
                .font(.headline)

            Text("It is given your question and the commands Command Studio found closest, and chooses among them. It is not asked to write a command. Nothing is sent until you press Ask.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if case .confirming(let request, _) = commandCenter.ask {
                Text(request.consentMessage)
                    .font(.system(size: 12))
                    .fixedSize(horizontal: false, vertical: true)

                DisclosureGroup("What will be sent", isExpanded: $showing) {
                    ScrollView {
                        Text(request.preview)
                            .font(.system(size: 10, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: 200)
                    .padding(6)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.primary.opacity(0.06)))
                }
                .font(.system(size: 12))
            }

            Text("The answer is a pick from that list, shown to you. It can be wrong, and nothing in it is run.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Spacer()
                Button("Cancel") { commandCenter.cancelAsk() }
                    .keyboardShortcut(.cancelAction)
                Button("Review Request") { commandCenter.confirmAsk() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 520)
        .tint(settings.accentColor)
    }
}

/// The program list, a divider and the program's page: side by side, or both
/// filling the space when there is room for one (`programs` is nil).
private struct ProgramsAndPage: Layout {
    let programs: CGFloat?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 640, height: 400))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let divider = programs == nil ? 0 : subviews[1].sizeThatFits(ProposedViewSize(width: nil, height: bounds.height)).width
        let list = programs ?? bounds.width
        let page = programs == nil ? bounds.width : max(0, bounds.width - list - divider)
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: list, height: bounds.height))
        subviews[1].place(at: CGPoint(x: bounds.minX + list, y: bounds.minY), proposal: ProposedViewSize(width: divider, height: bounds.height))
        subviews[2].place(at: CGPoint(x: bounds.maxX - page, y: bounds.minY), proposal: ProposedViewSize(width: page, height: bounds.height))
    }
}
