import SwiftUI
import AppKit

/// The Cheatsheet page: programs on the left, and for the one chosen its flags
/// and the commands people reach for.
///
/// Typing in the search field narrows the list to the programs that match, best
/// first, as fzf does; the commands that matched are listed first on the page
/// with their matching letters emphasised. Insert takes a command back to the
/// terminal and puts it in the composer's input, no further — it is not run, and
/// any `{{placeholder}}` in it is left for you to fill in.
struct CheatsheetView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var workspace: WorkspaceStore
    @ObservedObject private var cheats = CheatsheetStore.shared
    @StateObject private var workbench = WorkbenchModel()
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @Environment(\.openSettings) private var openSettings

    @FocusState private var searchFocused: Bool
    @State private var copiedKey: String?
    @State private var showAllExamples = false
    @State private var expandedSubcommands: Set<String> = []
    @State private var manualOpen: Set<String> = []
    /// The width the page has: a side panel can be much narrower than a window.
    @State private var width: CGFloat = 1200

    private static let blueprintWidth: CGFloat = 320

    /// Wide enough for the Blueprint to have a column. When not, the workbench offers it as a mode.
    private var showsBlueprint: Bool { width >= 880 }
    private var programWidth: CGFloat { width >= 640 ? 250 : 210 }
    /// A program's page is too narrow to keep things side by side.
    private var narrowDetail: Bool { width - programWidth - (showsBlueprint ? Self.blueprintWidth : 0) < 480 }

    var body: some View {
        GeometryReader { space in
            page
                .frame(width: space.size.width, height: space.size.height, alignment: .topLeading)
                .onAppear { width = space.size.width }
                .onChange(of: space.size.width) { _, new in width = new }
        }
    }

    private var page: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        return VStack(alignment: .leading, spacing: 0) {
            // Expanded, the workbench has the page to itself.
            if !workbench.expanded {
                header(theme: theme)
                FadedDivider()
                askPanel(theme: theme)
                HStack(spacing: 0) {
                    programColumn(theme: theme)
                        .frame(width: programWidth)
                        .focusSection()
                    FadedDivider(axis: .vertical)
                    detail(theme: theme)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .focusSection()
                    if showsBlueprint {
                        FadedDivider(axis: .vertical)
                        blueprintColumn(theme: theme)
                    }
                }
                FadedDivider()
            }
            HStack(alignment: .top, spacing: 0) {
                WorkbenchDock(model: workbench, theme: theme, accent: settings.accentColor,
                              width: width - (workbench.expanded && showsBlueprint ? Self.blueprintWidth + 1 : 0),
                              showsBlueprint: showsBlueprint) { text in
                    workspace.insertIntoComposer(text)
                }
                // The Blueprint stays beside the workbench when the page above it is put away.
                if workbench.expanded, showsBlueprint {
                    FadedDivider(axis: .vertical)
                    blueprintColumn(theme: theme)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // Before the sheet, which keeps the system's buttons.
        .buttonStyle(StudioButtonStyle(theme: theme))
        .onAppear {
            searchFocused = true
            cheats.loadMoreIfNeeded()
        }
        .onChange(of: cheats.selectedProgram) { _, _ in
            showAllExamples = false
            expandedSubcommands = []
        }
        // Shown before anything is sent: where it goes, and every character of it.
        .sheet(isPresented: Binding(
            get: { isConfirming },
            set: { shown in
                if !shown && isConfirming { cheats.cancelAsk() }
            }
        )) {
            CheatsheetAskSheet(cheats: cheats)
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

    private var isConfirming: Bool {
        if case .confirming = cheats.ask { return true }
        return false
    }

    // MARK: Header and search

    private func header(theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Cheatsheet")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Text("Pick a program for its flags and the commands people reach for, or type to narrow the list. Insert takes a command back to the terminal, in the composer's input; you press Return to run it.")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 26)
        .padding(.bottom, 16)
    }

    /// Mode and Ask AI, in one narrow row under the search field.
    private func modeRow(theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                StudioSegments(title: "Search by",
                               options: CheatSearchMode.allCases.map { (value: $0, label: $0.title) },
                               selection: $cheats.mode,
                               theme: theme)
                .help("Letters finds what contains them in order, as fzf does: gitcm finds git commit -m. Words finds what a sentence means: undo my last commit. Auto decides from what you typed.")
                Button {
                    cheats.beginAsk(baseURL: settings.assistantBaseURL)
                } label: {
                    Image(systemName: "sparkles")
                }
                .controlSize(.small)
                .disabled(!cheats.isSearching)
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
        guard cheats.mode == .auto, cheats.isSearching else { return nil }
        return cheats.resolvedMode == .natural ? "Matching by meaning" : "Matching letters"
    }

    /// What to say about tldr-pages' examples while they are not all there.
    private var statusLine: String? {
        switch cheats.tldr {
        case .notLoaded, .loaded:
            return nil
        case .loading:
            return "Loading more programs…"
        case .missing:
            return "This build does not include the tldr-pages examples, so only the programs written for the app are here."
        case .failed(let message):
            return "The tldr-pages examples could not be loaded: \(message)."
        }
    }

    private func searchField(theme: Theme) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12))
                .foregroundStyle(theme.textSecondary)
            TextField("Search or describe a task", text: $cheats.query)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($searchFocused)
                .autocorrectionDisabled()
                // Return takes the best match, as in fzf; ↑ ↓ move down the list
                // of programs, and Esc clears what is typed.
                .onSubmit {
                    if let example = cheats.bestExampleInSelection { insert(example) }
                }
                .onKeyPress(.upArrow) {
                    cheats.moveSelection(by: -1)
                    return .handled
                }
                .onKeyPress(.downArrow) {
                    cheats.moveSelection(by: 1)
                    return .handled
                }
                .onKeyPress(.escape) {
                    if cheats.query.isEmpty { return .ignored }
                    cheats.query = ""
                    return .handled
                }
            if !cheats.query.isEmpty {
                Button {
                    cheats.query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(theme.surface)
        )
    }

    // MARK: The assistant

    /// The assistant's part, between the search and the list: working, its picks, or why
    /// there are none. It is about the words typed, so it goes when they change.
    @ViewBuilder
    private func askPanel(theme: Theme) -> some View {
        switch cheats.ask {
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
                Button("Cancel") { cheats.cancelAsk() }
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
                    Text(picks.isEmpty ? "The assistant found nothing in the cheatsheet that answers that." : "Picked by the assistant")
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
                                    Button(pick.program) { cheats.selectedProgram = pick.program }
                                        .buttonStyle(.link)
                                        .font(.system(size: 11, design: .monospaced))
                                        .help("Open this program")
                                    exampleCard(
                                        CheatExample(description: pick.description, command: pick.command),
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
            cheats.cancelAsk()
        } label: {
            Image(systemName: "xmark")
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Dismiss")
    }

    // MARK: Programs

    /// The search sits at the top of the list it narrows, just above "Essentials".
    private func programColumn(theme: Theme) -> some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                searchField(theme: theme)
                modeRow(theme: theme)
                if let status = statusLine {
                    Text(status)
                        .font(.system(size: 10))
                        .foregroundStyle(theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 10)
            .padding(.bottom, 2)
            programList(theme: theme)
        }
    }

    private func programList(theme: Theme) -> some View {
        Group {
            if cheats.rows.isEmpty {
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
                            ForEach(Array(cheats.rows.enumerated()), id: \.element.id) { position, row in
                                if let heading = listHeading(before: position) {
                                    listHeadingView(heading, theme: theme)
                                }
                                programRow(row, theme: theme)
                                    .id(row.name)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                    }
                    .onChange(of: cheats.selectedProgram) { _, name in
                        if let name { proxy.scrollTo(name) }
                    }
                }
            }
        }
    }

    /// A heading above the row at `position` when the list is the whole library,
    /// split into the programs written for the app and the rest. While searching
    /// the order is the ranking, and nothing interrupts it.
    private func listHeading(before position: Int) -> String? {
        guard !cheats.isSearching else { return nil }
        let rows = cheats.rows
        let row = rows[position]
        let hasOthers = rows.last.map { !$0.isCurated } ?? false
        guard hasOthers else { return nil }
        if position == 0 { return row.isCurated ? "Essentials" : "All programs" }
        if rows[position - 1].isCurated && !row.isCurated { return "All programs" }
        return nil
    }

    private func listHeadingView(_ title: String, theme: Theme) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(theme.textSecondary)
            .textCase(.uppercase)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.top, 10)
            .padding(.bottom, 4)
    }

    private func programRow(_ row: CheatsheetStore.Row, theme: Theme) -> some View {
        let selected = cheats.selectedProgram == row.name
        return Button {
            cheats.selectedProgram = row.name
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
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: A program's page

    @ViewBuilder
    private func detail(theme: Theme) -> some View {
        if let program = cheats.selection {
            ScrollView {
                // Lazy, because a page can have hundreds of examples (git has
                // more than eight hundred) and only the ones on screen need building.
                LazyVStack(alignment: .leading, spacing: 24) {
                    programHeader(program, theme: theme)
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
        } else {
            VStack(spacing: 8) {
                Spacer()
                Image(systemName: "text.book.closed")
                    .font(.system(size: 26, weight: .light))
                    .foregroundStyle(theme.textSecondary)
                if cheats.isSearching {
                    Text("Nothing matches “\(cheats.trimmedQuery)”")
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

    private func programHeader(_ program: CheatProgram, theme: Theme) -> some View {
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
            if !spec.options.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(spec.options, id: \.display) { entry in
                        flagRow(entry, theme: theme, program: spec.name)
                    }
                }
            }
            if spec.hasSubcommands {
                VStack(alignment: .leading, spacing: 4) {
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
    private func flagRow(_ entry: SpecEntry, theme: Theme, program: String? = nil, subcommand: String? = nil) -> some View {
        if let program {
            let active = workbench.isActive(program: program, flag: entry, subcommand: subcommand)
            Button {
                workbench.toggle(program: program, flag: entry, subcommand: subcommand)
            } label: {
                flagRowBody(entry, theme: theme)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(active ? settings.accentColor.opacity(0.18) : Color.clear))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(active ? "Take this out of the Workbench command" : "Add this to the Workbench command")
        } else {
            flagRowBody(entry, theme: theme)
        }
    }

    private func flagRowBody(_ entry: SpecEntry, theme: Theme) -> some View {
        let layout = narrowDetail
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 1))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 16))
        return layout {
            Text(entry.display)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(theme.textPrimary)
                .textSelection(.enabled)
                .frame(width: narrowDetail ? nil : 240, alignment: .leading)
            Text(entry.detail)
                .font(.system(size: 12))
                .foregroundStyle(theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func subcommandRow(_ subcommand: SpecEntry, of spec: CommandSpec, theme: Theme) -> some View {
        let key = subcommand.names[0]
        let options = spec.subcommandOptions[key] ?? []
        if options.isEmpty {
            subcommandLabel(subcommand, of: spec, theme: theme)
        } else {
            DisclosureGroup(isExpanded: Binding(
                get: { expandedSubcommands.contains(key) },
                set: { setExpanded(key, $0) }
            )) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(options, id: \.display) { entry in
                        flagRow(entry, theme: theme, program: spec.name, subcommand: key)
                    }
                }
                .padding(.leading, 4)
                .padding(.vertical, 6)
            } label: {
                subcommandLabel(subcommand, of: spec, theme: theme)
            }
        }
    }

    private func subcommandLabel(_ subcommand: SpecEntry, of spec: CommandSpec, theme: Theme) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            flagRowBody(subcommand, theme: theme)
            Button("Use") { workbench.useSubcommand(program: spec.name, subcommand: subcommand.names[0]) }
                .controlSize(.small)
                .help("Put this subcommand in the Workbench command")
        }
    }

    // MARK: Manual

    /// The program's own manual page, as installed on this Mac: the original text, not a copy
    /// of it. Closed until opened, and only then is it read, so moving down the list of
    /// programs reads nothing.
    @ViewBuilder
    private func manual(of program: CheatProgram, theme: Theme) -> some View {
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
        .onChange(of: cheats.selectedProgram) { _, _ in
            // A program already opened shows its page at once when it is chosen again.
            if manualOpen.contains(name) { cheats.loadManual(name) }
        }
    }

    @ViewBuilder
    private func manualBody(name: String, theme: Theme) -> some View {
        switch cheats.manuals[name] {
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
                    Button("Try again") { cheats.loadManual(name) }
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
            cheats.loadManual(name)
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
            case card(index: Int, hit: CheatHit?)
        }

        let id: String
        let kind: Kind
    }

    private func exampleItems(of program: CheatProgram) -> [ExampleItem] {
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

        let hits = cheats.hitsInSelection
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
    private func examples(of program: CheatProgram, theme: Theme) -> some View {
        let hits = cheats.hitsInSelection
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

    private func exampleCard(_ example: CheatExample, key: String, hit: CheatHit?, theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                styled(example.description, matched: hit?.descriptionIndices ?? [], placeholders: false, base: theme.textPrimary)
                    .font(.system(size: 13))
                if example.source == .tldr {
                    Text("tldr")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .strokeBorder(theme.surfaceBorder)
                        )
                        .help("From tldr-pages, licensed CC BY 4.0")
                }
            }
            // Narrow, the buttons go under the command so that it keeps the width.
            (narrowDetail ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                          : AnyLayout(HStackLayout(alignment: .top, spacing: 10))) {
                styled(example.command, matched: hit?.commandIndices ?? [], placeholders: true, base: theme.textPrimary)
                    .font(.system(size: 12, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 10) {
                    Button("Build") { workbench.set(example.command) }
                        .controlSize(.small)
                        .help("Open this in the Workbench to see it explained")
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
    private func footer(for program: CheatProgram, theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Written by hand for the versions of these tools that macOS ships. Other systems' versions can differ. The lists of flags and subcommands were written from Apple's manual pages; the Manual section shows the page installed on this Mac.")
            if program.examples.contains(where: { $0.source == .tldr }) {
                // CC BY 4.0 asks for credit, a link to the licence, and a note that it was changed.
                Text("Examples marked tldr are from [tldr-pages](https://github.com/tldr-pages/tldr), licensed [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Only a selection of its programs is included, and they are reformatted here: where tldr offers a short or a long option, the long one is used; descriptions are tidied; and a subcommand's examples are filed under its program.")
            }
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

    private func insert(_ example: CheatExample) {
        workspace.insertIntoComposer(example.command)
    }

    private func copy(_ example: CheatExample, key: String) {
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
        CheatCommand.runs(text, matched: matched).reduce(Text("")) { partial, run in
            var piece = Text(run.text)
            if placeholders && run.isPlaceholder {
                piece = piece.italic().foregroundStyle(Color.orange)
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
private struct CheatsheetAskSheet: View {
    @ObservedObject var cheats: CheatsheetStore
    @EnvironmentObject private var settings: AppSettings
    @State private var showing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Ask the assistant")
                .font(.headline)

            Text("It is given your question and the commands this cheatsheet found closest, and chooses among them. It is not asked to write a command. Nothing is sent until you press Ask.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if case .confirming(let request) = cheats.ask {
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
                Button("Cancel") { cheats.cancelAsk() }
                    .keyboardShortcut(.cancelAction)
                Button("Ask") { cheats.confirmAsk() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 520)
        .tint(settings.accentColor)
    }
}
