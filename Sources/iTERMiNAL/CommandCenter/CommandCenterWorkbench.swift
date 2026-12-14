import SwiftUI
import AppKit

/// The Workbench under the Command Center page: type or build a command and see it explained, piece by
/// piece, with what it would print on a made-up folder. Nothing is run.
@MainActor
final class WorkbenchModel: ObservableObject {
    /// What the dock shows the first time it is opened.
    nonisolated static let sample = "ls -lth | head -3"

    @Published var text: String {
        didSet {
            guard text != oldValue else { return }
            let previous = oldValue
            draftUndo.registerUndo(withTarget: self) { model in model.text = previous }
            refresh()
        }
    }
    let draftUndo = UndoManager()
    @Published var section = StudioSection.reference
    @Published var inspectorMode = StudioWorkbenchMode.build
    @Published var buildMode = StudioWorkbenchMode.build
    @Published var lessonAnswers: [StudioLesson: String] = [:]
    @Published var editorFocus: StudioEditorFocus?
    @Published var editorFocusRequest = 0
    @Published private(set) var explanation: CommandExplainer.Explanation
    @Published private(set) var pipelines: [CommandSimulator.Pipeline]
    /// The line as structured data, read from the same explanation.
    @Published private(set) var draft: CommandDraft
    /// The dock fills the Command Center's content area.
    @Published var expanded = false
    /// The blueprint row under the pointer, to light up its words in the command.
    @Published var hotRow: String?
    /// The token selected in Build or Explain, until the draft changes.
    @Published var selectedTokenRange: Range<Int>?
    /// The `{{placeholder}}` being filled in, by position.
    @Published var fillIndex: Int?

    private static func context() -> CommandExplainer.Context {
        CommandExplainer.Context(
            summary: { CommandCenterCurated.library.program(named: $0)?.summary },
            file: { CommandSimulator.fileFacts($0) })
    }

    init(text: String = WorkbenchModel.sample) {
        let e = CommandExplainer.explain(text, context: WorkbenchModel.context())
        self.text = text
        self.explanation = e
        self.draft = CommandDraft(e)
        self.pipelines = CommandSimulator.simulate(e)
        draftUndo.levelsOfUndo = 100
    }

    private func refresh() {
        let e = CommandExplainer.explain(text, context: Self.context())
        explanation = e
        draft = CommandDraft(e)
        pipelines = CommandSimulator.simulate(e)
        if case .argument(let id) = editorFocus {
            selectedTokenRange = forms.lazy.flatMap(\.arguments).first { $0.id == id }?.argumentRange
        } else {
            selectedTokenRange = nil
        }
        if let i = fillIndex, i >= e.placeholders.count { fillIndex = nil }
    }

    /// Named for the panel's old name, and kept so the saved choice survives.
    static let collapsedKey = "cheatsheet.workbench.collapsed"

    func set(_ newText: String) {
        // Opens the dock if it was folded away; it reads this same stored setting.
        UserDefaults.standard.set(false, forKey: Self.collapsedKey)
        fillIndex = nil
        text = newText
    }

    func toggle(program: String, flag: SpecEntry, subcommand: String?) {
        text = CommandExplainer.toggleFlag(in: text, program: program, flag: flag, subcommand: subcommand, context: Self.context())
    }

    func useSubcommand(program: String, subcommand: String) {
        text = CommandExplainer.useSubcommand(in: text, program: program, subcommand: subcommand, context: Self.context())
    }

    func isActive(program: String, flag: SpecEntry, subcommand: String?) -> Bool {
        explanation.stages.contains { st in
            st.command == program
                && (subcommand == nil || st.subcommand?.names[0] == subcommand)
                && st.uses.contains { u in u.entry.names.contains { flag.names.contains($0) } }
        }
    }

    /// Whether the command runs `program` with this subcommand.
    func isActive(program: String, subcommand: String) -> Bool {
        explanation.stages.contains { $0.command == program && $0.subcommand?.names[0] == subcommand }
    }

    func fill(_ value: String) {
        guard let i = fillIndex, let t = CommandExplainer.fillPlaceholder(in: text, index: i, with: value) else { return }
        fillIndex = nil
        text = t
    }

    // MARK: Builder edits

    typealias Issue = CommandExplainer.Issue

    /// The command checked: unclosed quotes, a line that stops at an operator, flags the program does not
    /// list, flags missing their value, values of the wrong kind, and what is still to be filled in.
    /// The checks are in `CommandExplainer`, where they are tested without a window.
    var issues: [Issue] { explanation.issues }

    /// `value` as one shell word. See `CommandExplainer.shellQuote`.
    static func quote(_ value: String) -> String { CommandExplainer.shellQuote(value) }

    func replace(_ range: Range<Int>, with s: String) {
        let ns = text as NSString
        guard range.lowerBound >= 0, range.upperBound <= ns.length, range.lowerBound <= range.upperBound else { return }
        text = ns.replacingCharacters(in: NSRange(location: range.lowerBound, length: range.count), with: s)
    }

    /// Takes `range` out, with the spaces before it.
    func cut(_ range: Range<Int>) {
        let ns = text as NSString
        guard range.lowerBound >= 0, range.upperBound <= ns.length, range.lowerBound <= range.upperBound else { return }
        var lo = range.lowerBound
        while lo > 0, ns.character(at: lo - 1) == 0x20 { lo -= 1 }
        text = ns.replacingCharacters(in: NSRange(location: lo, length: range.upperBound - lo), with: "")
    }

    /// Takes the flag a Blueprint row stands for out of the command.
    func removeFlag(_ row: CommandExplainer.Row) {
        guard let st = explanation.stages.first(where: { $0.index == row.stage }) else { cut(row.range); return }
        let use = st.uses.first { $0.start < row.range.upperBound && $0.end > row.range.lowerBound && !$0.synthetic }
        if let use, let program = st.command {
            toggle(program: program, flag: use.entry, subcommand: st.subcommand?.names[0])
        } else {
            cut(row.range)
        }
    }

    func start(_ program: String) { text = CommandDraft.starter(for: program) }

    // MARK: Form edits

    var forms: [CommandDraft.Form] { draft.forms(context: Self.context()) }

    func toggle(_ field: CommandDraft.Field) {
        text = draft.toggling(field, context: Self.context()).text
    }

    func set(_ field: CommandDraft.Field, to value: String, expand: Bool) {
        text = draft.setting(field, to: value, expand: expand, context: Self.context()).text
    }

    func rename(_ stage: CommandExplainer.Stage, to name: String) {
        guard let w = stage.commandWord else { return }
        replace(w.start..<w.end, with: name)
    }

    func setValue(of use: CommandExplainer.Use, to value: String, expand: Bool = false) {
        text = CommandExplainer.setValue(in: text, of: use, to: value, expand: expand)
    }

    /// A new argument after the last thing the step already has.
    func addArgument(to stage: CommandExplainer.Stage) {
        var ends: [Int] = []
        if let c = stage.commandWord { ends.append(c.end) }
        if let s = stage.subWord { ends.append(s.end) }
        ends += stage.uses.map { max($0.end, $0.valueWord?.end ?? 0) }
        ends += stage.positional.map { $0.end }
        guard let end = ends.max() else { return }
        // A flag that goes after the arguments (`find`'s tests) has to stay after this one.
        if let flag = stage.uses.first(where: { !$0.synthetic && $0.entry.place != nil }) {
            replace(flag.start..<flag.start, with: "{{argument}} ")
        } else {
            replace(end..<end, with: " {{argument}}")
        }
    }

    func setLink(_ index: Int, to op: String) {
        guard index >= 0, index < explanation.links.count else { return }
        replace(explanation.links[index].range, with: op)
    }

    func addStage(joinedBy op: String) {
        let base = text.trimmingCharacters(in: .whitespaces)
        text = base.isEmpty ? "{{command}}" : base + " \(op) {{command}}"
    }

    func addRedirect(_ op: String) {
        let base = text.trimmingCharacters(in: .whitespaces)
        text = base + " " + op + (op == "2>&1" ? "" : " {{file}}")
    }

    func removeStage(_ stage: CommandExplainer.Stage) {
        // The only step is the whole line, redirects included.
        if explanation.stages.count <= 1 {
            text = ""
            return
        }
        var lo = stage.range.lowerBound, hi = stage.range.upperBound
        let links = explanation.links
        if stage.index >= 1, stage.index - 1 < links.count {
            lo = links[stage.index - 1].range.lowerBound
        } else if stage.index < links.count {
            hi = links[stage.index].range.upperBound
        }
        let ns = text as NSString
        guard lo >= 0, hi <= ns.length, lo <= hi else { return }
        text = ns.replacingCharacters(in: NSRange(location: lo, length: hi - lo), with: "")
            .trimmingCharacters(in: .whitespaces)
    }
}

enum StudioWorkbenchMode: Hashable { case build, explain, preview }

struct WorkbenchDock: View {
    @ObservedObject var model: WorkbenchModel
    let theme: Theme
    let accent: Color
    let width: CGFloat
    /// The Blueprint has a column of its own. When not, it is one of the dock's modes.
    let showsBlueprint: Bool
    /// What the page can spare for the whole dock; nil when the dock fills it.
    let room: CGFloat?
    let standaloneBuild: Bool
    let onInsert: (String) -> Void

    private typealias Mode = StudioWorkbenchMode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(WorkbenchModel.collapsedKey) private var collapsed = false
    @AppStorage("cheatsheet.workbench.height") private var height = 380.0
    @State private var dragStart: Double?
    /// The command bar's height while it is open, in one row and in two. Never
    /// the folded bar's: a fold decided by the bar it produces would undo itself.
    @State private var rowBar: CGFloat = 40
    @State private var stackedBar: CGFloat = 72
    @State private var fillsHeight: CGFloat = 0
    @State private var fillValue = ""

    private var x: CommandExplainer.Explanation { model.explanation }

    private var sideBySide: Bool { width >= 720 }
    private var narrow: Bool { width < 560 }
    private var fillsPage: Bool { standaloneBuild || model.expanded }
    private var isCollapsed: Bool { !standaloneBuild && collapsed }

    /// The body's height; nil when the dock fills the page.
    private var bodyHeight: Double? {
        guard !fillsPage, let room else { return nil }
        // The grip and the divider under the fill-in row.
        let bar = narrow ? stackedBar : rowBar
        let fills = x.placeholders.isEmpty ? 0 : fillsHeight
        return PanelFit.draftBody(available: Double(room - bar - fills) - 8, preferred: height)
    }
    /// Too little room for a body: only the command, and a way to open it up.
    private var folded: Bool { !fillsPage && room != nil && bodyHeight == nil }

    /// The modes on offer where only one pane fits, or where Explain has no column.
    private var modes: [(value: Mode, label: String)] {
        var out: [(value: Mode, label: String)] = [(.build, "Editor")]
        if !showsBlueprint, !standaloneBuild { out.append((.explain, "Details")) }
        if !sideBySide { out.append((.preview, "Preview")) }
        return out
    }

    /// The pane the picker is on; a mode no longer on offer falls back to Build.
    private var shown: Mode {
        let selected = standaloneBuild ? model.buildMode : model.inspectorMode
        return modes.contains { $0.value == selected } ? selected : .build
    }

    private var picker: some View {
        PanelChoice(title: "Draft view",
                    options: modes.map { PanelChoiceOption(value: $0.value, label: $0.label) },
                    selection: Binding(get: { shown }, set: { newMode in
                        if standaloneBuild { model.buildMode = newMode } else { model.inspectorMode = newMode }
                    }))
    }

    private var headerHeight: CGFloat { showsBlueprint && sideBySide ? 14 : 24 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !fillsPage, !folded { grip }
            StudioCommandBar(model: model, theme: theme, collapsed: $collapsed, narrow: narrow,
                             showsLayoutControls: !standaloneBuild, folded: folded, roomy: sideBySide,
                             onInsert: onInsert)
                .padding(.top, fillsPage || folded ? 8 : 0)
                .focusSection()
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { measured in
                    guard !folded, !isCollapsed, !fillsPage else { return }
                    if narrow { stackedBar = measured } else { rowBar = measured }
                }
            if !isCollapsed, !folded {
                VStack(alignment: .leading, spacing: 0) { fills }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fillsHeight = $0 }
                FadedDivider()
                panes
                    .frame(height: bodyHeight.map { CGFloat($0) })
                    .frame(maxHeight: fillsPage ? .infinity : nil)
            }
        }
        .buttonStyle(StudioButtonStyle(theme: theme))
        .background(theme.sidebar)
        .environment(\.studioCompact, !sideBySide)
        // Escape gives the page back.
        .onExitCommand(perform: standaloneBuild ? nil : { model.expanded = false })
    }

    @ViewBuilder
    private var panes: some View {
        if sideBySide {
            HStack(alignment: .top, spacing: 0) {
                VStack(spacing: 0) {
                    builderHeader
                    if shown == .explain { explainPane } else { buildPane }
                }
                .focusSection()
                FadedDivider(axis: .vertical)
                VStack(spacing: 0) {
                    previewHeader
                    previewPane
                }
                .focusSection()
            }
        } else {
            VStack(spacing: 0) {
                compactHeader
                switch shown {
                case .build: buildPane
                case .explain: explainPane
                case .preview: previewPane
                }
            }
            .focusSection()
        }
    }

    private var buildPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if standaloneBuild, !model.text.isEmpty {
                    HStack(alignment: .top, spacing: 8) {
                        CommandTokenLine(model: model, theme: theme, accent: accent)
                        StudioDepthPicker()
                    }
                }
                CommandBuilder(model: model, theme: theme, accent: accent)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var explainPane: some View {
        ScrollView { BlueprintPanel(model: model, theme: theme, accent: accent).padding(16).frame(maxWidth: .infinity, alignment: .leading) }
    }

    private var previewPane: some View {
        ScrollView { preview.padding(16).frame(maxWidth: .infinity, alignment: .leading) }
    }

    // MARK: Chrome

    /// A taller draft than the page has room for is already what is saved, so
    /// asking for more there leaves the saved height alone.
    private func resize(to wanted: Double) {
        if let shown = bodyHeight, shown < height, wanted >= shown { return }
        height = max(180, min(620, wanted))
    }

    private var grip: some View {
        Rectangle()
            .fill(Color.clear)
            .frame(height: 7)
            .overlay(Capsule().fill(theme.surfaceBorder).frame(width: 36, height: 3))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 1)
                .onChanged { value in
                    let start = dragStart ?? bodyHeight ?? height
                    dragStart = start
                    resize(to: start - Double(value.translation.height))
                }
                .onEnded { _ in dragStart = nil })
            .help("Drag to resize the draft")
            .opacity(collapsed ? 0 : 1)
            .accessibilityElement()
            .accessibilityLabel("Draft height")
            .accessibilityValue("\(Int(bodyHeight ?? height)) points")
            .accessibilityAdjustableAction { direction in
                resize(to: (bodyHeight ?? height) + (direction == .increment ? 40 : -40))
            }
            .accessibilityHidden(collapsed)
    }

    @ViewBuilder
    private var fills: some View {
        let phs = x.placeholders
        if !phs.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) {
                Text("Fill in").font(.system(size: 11)).foregroundStyle(theme.textSecondary)
                if let i = model.fillIndex, i < phs.count {
                    Text("{{\(phs[i].name)}}").font(.system(size: 12, design: .monospaced)).italic().foregroundStyle(Color.ink(.caution))
                    TextField("value", text: $fillValue)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 140)
                        .accessibilityLabel("Value for \(phs[i].name)")
                        .onSubmit { commitFill(fillValue) }
                    ForEach(CommandDraft.suggestions(forPlaceholder: i, in: x), id: \.self) { s in
                        Button(s) { commitFill(s) }.controlSize(.small)
                    }
                    Button("Cancel") { model.fillIndex = nil }.controlSize(.small)
                } else {
                    ForEach(Array(phs.enumerated()), id: \.offset) { i, p in
                        Button { fillValue = ""; model.fillIndex = i } label: {
                            Text("{{\(p.name)}}").font(.system(size: 12, design: .monospaced)).italic().foregroundStyle(Color.ink(.caution))
                                .padding(.horizontal, 8).padding(.vertical, 1)
                                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.ink(.caution)))
                        }
                        .buttonStyle(.plain)
                        .help("Give \(p.name) a value")
                    }
                }
            }
            .padding(.horizontal, 16) }
            .padding(.bottom, 10)
        }
    }

    private func commitFill(_ value: String) {
        let v = value.trimmingCharacters(in: .whitespaces)
        if v.isEmpty { return }
        model.fill(v)
        fillValue = ""
    }

    // MARK: The command, coloured

    static func color(_ kind: CommandExplainer.RowKind, placeholder: Bool, quoted: Bool) -> Color {
        switch kind {
        case .command, .prefix: return .ink(.command)
        case .flag, .sub, .unknown: return .ink(.flag)
        case .assign: return .ink(.assign)
        case .redirect: return .ink(.redirect)
        case .arg: return placeholder ? .ink(.caution) : (quoted ? .ink(.quoted) : Color.primary)
        }
    }

    // MARK: Shared bits

    private func slice(_ range: Range<Int>) -> String { wbSlice(model.text, range) }

    private func numberBadge(_ n: Int) -> some View { wbNumberBadge(n, theme: theme) }

    // MARK: Preview

    // The two headers stay put while their panes scroll.
    private var builderHeader: some View {
        HStack(spacing: 8) {
            if showsBlueprint || standaloneBuild {
                Text("EDITOR").font(.system(size: 10, weight: .semibold)).tracking(0.6)
                    .foregroundStyle(theme.textSecondary).lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
            } else {
                picker
            }
            Spacer(minLength: 0)
            StudioCheck(model: model, theme: theme).font(.system(size: 11))
        }
        .frame(height: headerHeight)
        .padding(.horizontal, 16).padding(.top, 10)
    }

    /// One pane's header: the picker, with both readings beside it or, short of room, under it.
    private var compactHeader: some View {
        let readings = HStack(spacing: 10) {
            StudioRisk(model: model, theme: theme)
            StudioCheck(model: model, theme: theme)
        }
        .font(.system(size: 11, weight: .medium))
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { picker; Spacer(minLength: 0); readings }
            VStack(alignment: .leading, spacing: 6) { picker; readings }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16).padding(.top, 10)
    }

    private var previewHeader: some View {
        HStack(spacing: 8) {
            StudioRisk(model: model, theme: theme)
                .textCase(.uppercase)
            Spacer(minLength: 0)
            Text(x.lens != nil ? "PREVIEW · DIAGRAM" : "PREVIEW")
                .foregroundStyle(theme.textSecondary).lineLimit(1)
                .help("Worked out on made-up files and processes, or shown as example output. Nothing is run.")
                .accessibilityAddTraits(.isHeader)
        }
        .font(.system(size: 10, weight: .semibold)).tracking(0.6)
        .frame(height: headerHeight)
        .padding(.horizontal, 16).padding(.top, 10)
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let lens = x.lens {
                lensView(lens)
                // The diagram says what the mode means; the trees say which files get it.
                if case .chmod = lens, model.pipelines.contains(where: { $0.stages.contains { $0.change != nil } }) {
                    ForEach(Array(model.pipelines.enumerated()), id: \.offset) { _, pl in pipelineView(pl) }
                } else if x.stages.contains(where: { !$0.redirects.isEmpty }) {
                    StudioStreams(explanation: x, theme: theme)
                }
            } else if !model.pipelines.contains(where: { $0.stages.contains { $0.stage.command != nil } }) {
                if x.stages.contains(where: { !$0.redirects.isEmpty }) { StudioStreams(explanation: x, theme: theme) }
            } else {
                ForEach(Array(model.pipelines.enumerated()), id: \.offset) { _, pl in pipelineView(pl) }
            }
        }
    }

    private func pipelineView(_ pl: CommandSimulator.Pipeline) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let link = pl.linkBefore {
                Text(link == "&&" ? "then, if that worked" : link == "||" ? "then, if that failed" : link == "&" ? "meanwhile" : "then")
                    .font(.system(size: 11)).foregroundStyle(theme.textSecondary)
            }
            ForEach(Array(pl.stages.enumerated()), id: \.offset) { k, r in
                if k > 0 { Image(systemName: "arrow.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.ink(.redirect)).padding(.leading, 12) }
                panel(r, number: pl.stages.count > 1 ? k + 1 : nil, last: k == pl.stages.count - 1,
                      next: k + 1 < pl.stages.count ? pl.stages[k + 1] : nil, pipeline: pl)
            }
        }
    }

    private func panel(_ r: CommandSimulator.StageResult, number: Int?, last: Bool, next: CommandSimulator.StageResult?, pipeline: CommandSimulator.Pipeline) -> some View {
        let src = r.stage.range
        let lines = r.out.count + r.err.count
        // `change` draws trees; `effect` is the plainer before and after of git, docker, brew, rsync and scp.
        let changes = r.change != nil || !r.effect.isEmpty
        let count = r.status != .ok ? "" : r.sample != nil ? "example output"
            : changes && lines == 0 ? "before and after" : "\(lines) line\(lines == 1 ? "" : "s")"
        // A command that only changes things prints nothing, so the change stands alone.
        let showsText = !changes || lines > 0
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                if let number { numberBadge(number) }
                Text(slice(src)).font(.system(size: 12, design: .monospaced)).foregroundStyle(theme.textPrimary).lineLimit(1)
                Spacer(minLength: 0)
                Text(count).font(.system(size: 11)).foregroundStyle(theme.textSecondary)
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            Divider()
            if r.status == .ok {
                if showsText {
                ScrollView([.horizontal, .vertical]) {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(r.out.enumerated()), id: \.offset) { i, line in
                            Text(line.isEmpty ? " " : line)
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(theme.textPrimary)
                                .opacity((r.dropped?[safe: i] ?? false) ? 0.3 : 1)
                                .animation(reduceMotion ? nil : Motion.dropped, value: r.dropped?[safe: i] ?? false)
                                .fixedSize()
                                // Fading is all that shows it, so it is said as well.
                                .accessibilityValue((r.dropped?[safe: i] ?? false) ? "left out by the next step" : "")
                        }
                        ForEach(Array(r.err.enumerated()), id: \.offset) { _, line in
                            Text(line).font(.system(size: 11.5, design: .monospaced)).foregroundStyle(Color.ink(.danger)).fixedSize()
                        }
                        if r.out.isEmpty && r.err.isEmpty {
                            Text(r.sink ?? "(no output)").font(.system(size: 11.5)).italic().foregroundStyle(theme.textSecondary)
                        }
                    }
                    .padding(.horizontal, 10).padding(.vertical, 6)
                }
                .frame(maxHeight: 190)
                }
                if let change = r.change {
                    if showsText { Divider() }
                    ScrollView(.vertical) { CommandChangeView(change: change, theme: theme) }
                        .frame(maxHeight: 320)
                        .fixedSize(horizontal: false, vertical: change.before.count <= 14)
                }
                if !r.effect.isEmpty {
                    if showsText { Divider() }
                    ScrollView(.horizontal, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 1) {
                            ForEach(Array(r.effect.enumerated()), id: \.offset) { _, line in
                                Text(line.text.isEmpty ? " " : line.text)
                                    .font(.system(size: 11.5, weight: line.kind == .heading ? .semibold : .regular, design: .monospaced))
                                    .foregroundStyle(effectColor(line.kind))
                                    .fixedSize()
                            }
                        }
                        .padding(.horizontal, 10).padding(.vertical, 6)
                    }
                }
            } else {
                Text(r.message ?? "").font(.system(size: 12)).foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(10)
            }
            if r.status == .ok, !r.unshown.isEmpty {
                Divider()
                skippedFlags(r)
            }
            Divider()
            footerBar(r, note: footer(r, next: next, pipeline: pipeline, last: last), count: pipeline.stages.count, step: number ?? 1)
        }
        .background(last ? theme.surface : theme.background)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(theme.surfaceBorder))
    }

    /// The foot of a step's box: what happens to its output on the left, where
    /// its streams go on the right, or under it when the box is narrow.
    private func footerBar(_ r: CommandSimulator.StageResult, note: String?, count: Int, step: Int) -> some View {
        let offset = r.stage.index - (step - 1)
        let line = StreamRouteLine(routes: StreamRoutes(explanation: x, stage: r.stage, count: offset + count, offset: offset),
                                   theme: theme)
        let caveat = x.effects.coverage == .checked ? "Where this step reads from and writes to"
            : "Routing shown for recognized syntax. Other routing may be unresolved."
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: PanelMetrics.section) {
                if let note { Text(note).lineLimit(1).fixedSize() }
                Spacer(minLength: 0)
                line.fixedSize().help(caveat)
            }
            VStack(alignment: .leading, spacing: PanelMetrics.iconGap) {
                if let note { Text(note).fixedSize(horizontal: false, vertical: true) }
                line.help(caveat)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(size: 11)).foregroundStyle(theme.textSecondary)
        .padding(.horizontal, 10).padding(.vertical, 5)
    }

    /// The flags the output above does not reflect, each with what it would do.
    private func skippedFlags(_ r: CommandSimulator.StageResult) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Color.ink(.caution)).accessibilityHidden(true)
                Text("Not reflected in this output:").foregroundStyle(theme.textPrimary)
            }
            ForEach(r.unshown, id: \.self) { flag in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(flag).font(.system(size: 11, weight: .semibold, design: .monospaced)).foregroundStyle(theme.textPrimary)
                    Text(r.meanings[flag] ?? "").foregroundStyle(theme.textSecondary).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.leading, 17)
                .accessibilityElement(children: .combine)
            }
        }
        .font(.system(size: 11)).padding(.horizontal, 10).padding(.vertical, 5)
    }

    /// Colour is only a second signal: every changed line also says so in words.
    private func effectColor(_ kind: CommandSimulator.EffectLine.Kind) -> Color {
        switch kind {
        case .heading: return theme.textSecondary
        case .plain: return theme.textPrimary
        case .added: return .ink(.good)
        case .removed: return .ink(.danger)
        case .changed: return .ink(.caution)
        }
    }

    private func footer(_ r: CommandSimulator.StageResult, next: CommandSimulator.StageResult?, pipeline: CommandSimulator.Pipeline, last: Bool) -> String? {
        guard r.status == .ok else { return nil }
        if last, let red = pipeline.redirect {
            return "Written to \(red.file)" + (red.op.contains(">>") ? " (added to the end)" : " (replacing what is there)") + ". Nothing prints."
        }
        if let sample = r.sample {
            return [r.note, "Made-up output of “\(sample)”. Yours will differ."].compactMap { $0 }.joined(separator: " ")
        }
        if let next, next.status == .ok, next.sample == nil, let nm = next.stage.command {
            let total = r.out.count
            let dropped = r.dropped?.filter { $0 }.count ?? 0
            if next.reorders { return "\(nm) reorders these" + (dropped > 0 ? " and drops \(dropped)" : "") }
            if next.consumesAll { return "\(nm) reads all \(total) line\(total == 1 ? "" : "s")" }
            if r.dropped != nil { return "\(nm) keeps \(total - dropped) of \(total)" }
            return "\(nm) reshapes each line"
        }
        return r.note
    }

    // MARK: Diagrams

    @ViewBuilder
    private func lensView(_ lens: CommandExplainer.Lens) -> some View {
        switch lens {
        case .chmod(let l): chmodView(l)
        case .gitReset(let l): resetView(l)
        }
    }

    /// The nine permissions in words, with what changes, since colour is all that shows it.
    private func spoken(_ b: [Bool], against other: [Bool]?) -> String {
        ["owner", "group", "everyone else"].enumerated().map { g, who in
            let words = ["read", "change", "run"].enumerated().compactMap { k, what -> String? in
                let i = g * 3 + k
                let changed = other.map { $0[i] != b[i] } ?? false
                if b[i] { return changed ? "\(what), added" : what }
                return changed ? "\(what), removed" : nil
            }
            return "\(who): \(words.isEmpty ? "nothing" : words.joined(separator: ", "))"
        }.joined(separator: ". ")
    }

    private func bits(_ b: [Bool], against other: [Bool]?) -> some View {
        HStack(spacing: 14) {
            ForEach(0..<3, id: \.self) { g in
                HStack(spacing: 3) {
                    ForEach(0..<3, id: \.self) { k in
                        let i = g * 3 + k
                        let changed = other.map { $0[i] != b[i] } ?? false
                        Text(String(Array("rwx")[k]))
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .frame(width: 24, height: 22)
                            .foregroundStyle(b[i] ? (changed ? Color.white : theme.background) : theme.textSecondary)
                            .background(RoundedRectangle(cornerRadius: 5).fill(b[i] ? (changed ? accent : theme.textPrimary.opacity(0.85)) : theme.surface))
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(b, against: other))
    }

    private func chmodView(_ l: CommandExplainer.ChmodLens) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                ForEach(["owner", "group", "everyone else"], id: \.self) { Text($0).font(.system(size: 11)).foregroundStyle(theme.textSecondary).frame(width: 84) }
            }
            .padding(.leading, 44)
            HStack(spacing: 8) { Text("Now").font(.system(size: 11)).foregroundStyle(theme.textSecondary).frame(width: 36, alignment: .leading); bits(l.before, against: nil) }
            HStack(spacing: 8) { Text("After").font(.system(size: 11, weight: .semibold)).foregroundStyle(accent).frame(width: 36, alignment: .leading); bits(l.after, against: l.before) }
            Text("\(l.beforeText) → \(l.afterText)   octal \(l.octal)   \(l.file ?? "no file named yet")")
                .font(.system(size: 12, design: .monospaced)).foregroundStyle(theme.textPrimary)
            if !l.known, l.file != nil { Text("That file is not in the made-up folder, so this starts from rw-r--r--.").font(.system(size: 11)).foregroundStyle(theme.textSecondary) }
            if l.same { Text("This file already has those permissions, so nothing changes.").font(.system(size: 12)).foregroundStyle(theme.textSecondary) }
            Text("r read   w change   x \(l.isDirectory ? "open a folder" : "run as a program")").font(.system(size: 11)).foregroundStyle(theme.textSecondary)
        }
    }

    private func resetView(_ l: CommandExplainer.ResetLens) -> some View {
        let commits = ["start", "parser", "fix tests", "tweak ui"]
        let files = [["readme.md"], ["parser.swift"], ["tests.swift"], ["ui.swift"]]
        let n = min(l.back, commits.count - 1)
        let undone = files.suffix(n).flatMap { $0 }
        var staged = ["theme.swift"], working = ["notes.md"], lost: [String] = []
        switch l.mode {
        case .soft: staged = undone + staged
        case .mixed: working = undone + staged + working; staged = []
        case .hard: lost = staged + working; staged = []; working = []
        }
        func chain(head: Int, ghostFrom: Int?) -> some View {
            HStack(spacing: 14) {
                ForEach(Array(commits.enumerated()), id: \.offset) { i, c in
                    VStack(spacing: 2) {
                        Text(i == head ? "HEAD" : " ").font(.system(size: 9, weight: .bold)).foregroundStyle(accent)
                        Circle().fill(i == head ? accent : theme.textSecondary).frame(width: 9, height: 9)
                            .opacity(ghostFrom.map { i >= $0 } == true ? 0.3 : 1)
                        Text(c).font(.system(size: 10)).foregroundStyle(theme.textSecondary)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Commit \(c)" + (i == head ? ", HEAD" : "") + (ghostFrom.map { i >= $0 } == true ? ", set aside" : ""))
                }
            }
        }
        func lane(_ title: String, _ items: [String], empty: String, struck: Bool = false) -> some View {
            VStack(alignment: .leading, spacing: 4) {
                Text(title.uppercased()).font(.system(size: 9, weight: .semibold)).foregroundStyle(theme.textSecondary)
                if items.isEmpty { Text(empty).font(.system(size: 11)).italic().foregroundStyle(theme.textSecondary) }
                ForEach(items, id: \.self) {
                    Text($0).font(.system(size: 11, design: .monospaced)).strikethrough(struck)
                        .foregroundStyle(struck ? Color.ink(.danger) : theme.textPrimary)
                }
            }
            .padding(8).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(theme.background))
        }
        return VStack(alignment: .leading, spacing: 10) {
            Text("Before: a sample repository").font(.system(size: 11, weight: .semibold)).foregroundStyle(theme.textSecondary)
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading) { Text("COMMITS").font(.system(size: 9, weight: .semibold)).foregroundStyle(theme.textSecondary); chain(head: commits.count - 1, ghostFrom: nil) }
                    .padding(8).background(RoundedRectangle(cornerRadius: 8).fill(theme.background))
                lane("Staged", ["theme.swift"], empty: "nothing")
                lane("Working copy", ["notes.md"], empty: "clean")
            }
            Text("After git reset --\(l.mode.rawValue) \(l.target)").font(.system(size: 11, weight: .semibold)).foregroundStyle(accent)
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading) {
                    Text("COMMITS").font(.system(size: 9, weight: .semibold)).foregroundStyle(theme.textSecondary)
                    chain(head: commits.count - 1 - n, ghostFrom: n > 0 ? commits.count - n : nil)
                    if n > 0 { Text("\(n) commit\(n == 1 ? "" : "s") set aside, not deleted. They stay reachable through the reflog for a while.").font(.system(size: 10)).foregroundStyle(theme.textSecondary) }
                }
                .padding(8).background(RoundedRectangle(cornerRadius: 8).fill(theme.background))
                lane("Staged", staged, empty: "nothing")
                if lost.isEmpty { lane("Working copy", working, empty: "clean") } else { lane("Working copy", lost, empty: "", struck: true) }
            }
            if l.fileReset { Text("With a file name, git reset only unstages that file. The diagram shows the commit form.").font(.system(size: 11)).foregroundStyle(theme.textSecondary) }
        }
    }
}

/// The Blueprint: the command taken apart, one piece to a row, in the Command Center's right-hand column.
/// A flag's row ends in an X that takes the flag out of the command.
struct BlueprintPanel: View {
    @Environment(\.studioDepth) private var depth
    @ObservedObject var model: WorkbenchModel
    let theme: Theme
    let accent: Color

    private var x: CommandExplainer.Explanation { model.explanation }

    private func paneTitle(_ s: String, trailing: String? = nil) -> some View {
        wbPaneTitle(s, trailing: trailing, theme: theme)
    }

    private func slice(_ range: Range<Int>) -> String { wbSlice(model.text, range) }

    private func numberBadge(_ n: Int) -> some View { wbNumberBadge(n, theme: theme) }

    private var visibleStages: [CommandExplainer.Stage] { x.stages.filter { !$0.rows.isEmpty } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                paneTitle("Blueprint")
                StudioDepthPicker()
            }
            if !model.text.isEmpty { highlighted }
            if x.sentence.isEmpty {
                Text("Type a command and it is explained here, one piece at a time.")
                    .font(.system(size: 12)).foregroundStyle(theme.textSecondary)
            } else {
                Text(x.sentence).font(.system(size: 14)).foregroundStyle(theme.textPrimary).fixedSize(horizontal: false, vertical: true)
            }
            if depth != .concise, let p = x.pattern {
                Text(p).font(.system(size: 12)).foregroundStyle(accent)
            }
            StudioRiskBanner(model: model, theme: theme)
            if depth != .concise {
                let stages = visibleStages
                ForEach(Array(stages.enumerated()), id: \.offset) { k, st in
                    if k > 0 { pipeCaption(before: st.index, step: k) }
                    stageCard(st, number: stages.count > 1 ? k + 1 : nil)
                }
            }
            if depth == .detailed { StudioStreams(explanation: x, theme: theme) }
            StudioChecks(model: model, theme: theme)
            // Warnings are in the checks and risks in the banner; what is left is worth knowing.
            let remarks = x.notes.filter { $0.level == .info && $0.risk == .normal }
            if !remarks.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(remarks.enumerated()), id: \.offset) { _, n in noteRow(n) }
                }
                .padding(.top, 4)
            }
        }
    }

    // MARK: Live syntax highlighting

    /// The line coloured by what each word is, with the key to the colours.
    private var highlighted: some View {
        VStack(alignment: .leading, spacing: 6) {
            CommandTokenLine(model: model, theme: theme, accent: accent)
                .padding(.horizontal, 10).padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.background))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(theme.surfaceBorder))
            // A key to colours, which a screen reader has no use for.
            HStack(spacing: 10) {
                legend("program", .ink(.command))
                legend("flag", .ink(.flag))
                legend("text", .ink(.quoted))
                legend("pipe", .ink(.redirect))
                legend("{{fill in}}", .ink(.caution))
            }
            .accessibilityHidden(true)
        }
    }

    private func legend(_ word: String, _ color: Color) -> some View {
        Text(word).font(.system(size: 10, design: .monospaced)).foregroundStyle(color)
    }

    private func pipeCaption(before index: Int, step: Int) -> some View {
        let op = index - 1 < x.links.count && index >= 1 ? x.links[index - 1].op : "|"
        let words: String
        switch op {
        case "|": words = "step \(step) prints, step \(step + 1) reads it"
        case "&&": words = "step \(step + 1) runs only if step \(step) worked"
        case "||": words = "step \(step + 1) runs only if step \(step) failed"
        case ";": words = "then step \(step + 1), whatever happened"
        default: words = "step \(step) runs in the background"
        }
        return HStack(spacing: 8) {
            Text(op).font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundStyle(Color.ink(.redirect))
            Text(words).font(.system(size: 11)).foregroundStyle(theme.textSecondary)
        }
        .padding(.leading, 14)
    }

    private func stageCard(_ st: CommandExplainer.Stage, number: Int?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                if let number { numberBadge(number) }
                Text(slice(st.range)).font(.system(size: 12, design: .monospaced)).foregroundStyle(theme.textPrimary).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(theme.surface)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(st.rows, id: \.id) { row in rowView(row) }
            }
            .padding(4)
        }
        .background(theme.background)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .strokeBorder(model.hotRow.map { $0.hasPrefix("s\(st.index)r") } == true ? accent : theme.surfaceBorder))
    }

    private func rowView(_ row: CommandExplainer.Row) -> some View {
        let hot = model.hotRow == row.id
        let removable = row.kind == .flag || (row.kind == .unknown && row.text.hasPrefix("-"))
        return HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(row.text)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(WorkbenchDock.color(row.kind, placeholder: row.placeholder != nil, quoted: row.text.hasPrefix("'") || row.text.hasPrefix("\"")))
                .frame(width: 84, alignment: .leading)
                .lineLimit(1)
                .truncationMode(.middle)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.label + (row.missingValue ? " (needs a value)" : ""))
                    .font(.system(size: 12))
                    .foregroundStyle(row.unknownTool || row.kind == .unknown ? theme.textSecondary : theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if removable {
                Button { model.removeFlag(row) } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Take \(row.text) out of the command")
                .accessibilityLabel("Remove \(row.text)")
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 6).fill(hot ? accent.opacity(0.18) : Color.clear))
        .contentShape(Rectangle())
        .onHover { inside in
            if inside { model.hotRow = row.id } else if model.hotRow == row.id { model.hotRow = nil }
        }
    }

    private func noteRow(_ n: CommandExplainer.Note) -> some View {
        let tint: Color = n.level == .danger ? .ink(.danger) : (n.level == .warn ? .ink(.caution) : theme.textSecondary)
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(n.level == .danger ? "Careful" : (n.level == .warn ? "Heads up" : "Note"))
                .font(.system(size: 10, weight: .semibold)).textCase(.uppercase).foregroundStyle(tint)
                .frame(width: 64, alignment: .leading)
            Text(n.text).font(.system(size: 12)).foregroundStyle(theme.textPrimary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8).fill(n.level == .info ? theme.surface : tint.opacity(0.12)))
    }
}

fileprivate func wbPaneTitle(_ s: String, trailing: String? = nil, theme: Theme) -> some View {
    HStack(spacing: 8) {
        Text(s.uppercased()).font(.system(size: 10, weight: .semibold)).tracking(0.6)
            .accessibilityAddTraits(.isHeader)
        Spacer(minLength: 0)
        if let trailing { Text(trailing).font(.system(size: 11)).lineLimit(1) }
    }
    .foregroundStyle(theme.textSecondary)
    .frame(height: 14)
}

fileprivate func wbSlice(_ text: String, _ range: Range<Int>) -> String {
    let ns = text as NSString
    guard range.lowerBound >= 0, range.upperBound <= ns.length, range.lowerBound <= range.upperBound else { return "" }
    return ns.substring(with: NSRange(location: range.lowerBound, length: range.count))
}

func wbNumberBadge(_ n: Int, theme: Theme) -> some View {
    Text("\(n)")
        .font(.system(size: 10, weight: .semibold, design: .monospaced))
        .foregroundStyle(theme.background)
        .frame(width: 18, height: 18)
        .background(Circle().fill(theme.textSecondary))
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
