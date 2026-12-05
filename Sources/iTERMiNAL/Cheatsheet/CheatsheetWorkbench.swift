import SwiftUI
import AppKit

/// The Workbench under the Cheatsheet page: type or build a command and see it explained, piece by
/// piece, with what it would print on a made-up folder. Nothing is run.
@MainActor
final class WorkbenchModel: ObservableObject {
    /// What the dock shows the first time it is opened.
    static let sample = "ls -lth | head -3"

    @Published var text: String {
        didSet { if text != oldValue { refresh() } }
    }
    @Published private(set) var explanation: CommandExplainer.Explanation
    @Published private(set) var pipelines: [CommandSimulator.Pipeline]
    /// The blueprint row under the pointer, to light up its words in the command.
    @Published var hotRow: String?
    /// The `{{placeholder}}` being filled in, by position.
    @Published var fillIndex: Int?

    private static func context() -> CommandExplainer.Context {
        CommandExplainer.Context(
            summary: { CheatsheetCurated.library.program(named: $0)?.summary },
            file: { CommandSimulator.fileFacts($0) })
    }

    init(text: String = WorkbenchModel.sample) {
        let e = CommandExplainer.explain(text, context: WorkbenchModel.context())
        self.text = text
        self.explanation = e
        self.pipelines = CommandSimulator.simulate(e)
    }

    private func refresh() {
        let e = CommandExplainer.explain(text, context: Self.context())
        explanation = e
        pipelines = CommandSimulator.simulate(e)
        if let i = fillIndex, i >= e.placeholders.count { fillIndex = nil }
    }

    func set(_ newText: String) {
        // Opens the dock if it was folded away; it reads this same stored setting.
        UserDefaults.standard.set(false, forKey: "cheatsheet.workbench.collapsed")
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

    func fill(_ value: String) {
        guard let i = fillIndex, let t = CommandExplainer.fillPlaceholder(in: text, index: i, with: value) else { return }
        fillIndex = nil
        text = t
    }

    // MARK: Builder edits

    /// One thing wrong, or worth a look, in the command as it stands.
    struct Issue {
        var level: CommandExplainer.NoteLevel
        var text: String
    }

    /// The command checked: unclosed quotes, a line that stops at an operator, flags the program does not
    /// list, flags missing their value, and what is still to be filled in.
    var issues: [Issue] {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return [] }
        var out: [Issue] = []
        if Self.hasOpenQuote(t) { out.append(Issue(level: .danger, text: "A quote is opened and never closed.")) }
        if let op = ["&&", "||", "|"].first(where: { t.hasSuffix($0) }) {
            out.append(Issue(level: .danger, text: "The line ends with \(op), and nothing follows it."))
        }
        var seen = Set<String>()
        func add(_ level: CommandExplainer.NoteLevel, _ s: String) {
            if seen.insert(s).inserted { out.append(Issue(level: level, text: s)) }
        }
        for st in explanation.stages {
            for row in st.rows {
                if row.missingValue { add(.danger, "\(row.text) needs a value.") }
                if row.kind == .unknown && row.text.hasPrefix("-") {
                    add(.warn, "\(row.text) is not a flag \(st.command ?? "this program") lists.")
                }
                if row.unknownTool { add(.info, "\(row.text) is not in the cheatsheet, so its flags cannot be checked.") }
                if let name = row.placeholder { add(.warn, "Fill in {{\(name)}} before running.") }
            }
        }
        for n in explanation.notes where n.level != .info { add(n.level, n.text) }
        return out
    }

    private static func hasOpenQuote(_ s: String) -> Bool {
        var open: Character?
        var escaped = false
        for c in s {
            if escaped { escaped = false; continue }
            if c == "\\" && open != "'" { escaped = true; continue }
            if let q = open { if c == q { open = nil } } else if c == "\"" || c == "'" { open = c }
        }
        return open != nil
    }

    /// `value` as one shell word: left bare when it is plain, otherwise in single quotes.
    static func quote(_ value: String) -> String {
        if value.isEmpty { return "''" }
        let plain = value.allSatisfy { $0.isLetter || $0.isNumber || "-_./:=@%+,~{}".contains($0) }
        if plain { return value }
        return "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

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

    func start(_ program: String) { text = program }

    func rename(_ stage: CommandExplainer.Stage, to name: String) {
        guard let w = stage.commandWord else { return }
        replace(w.start..<w.end, with: name)
    }

    func setValue(of use: CommandExplainer.Use, to value: String) {
        let q = Self.quote(value)
        if let w = use.valueWord {
            replace(w.start..<w.end, with: q)
        } else if use.entry.takesSeparateValue {
            replace(use.end..<use.end, with: " " + q)
        }
    }

    /// A new argument after the last thing the step already has.
    func addArgument(to stage: CommandExplainer.Stage) {
        var ends: [Int] = []
        if let c = stage.commandWord { ends.append(c.end) }
        if let s = stage.subWord { ends.append(s.end) }
        ends += stage.uses.map { max($0.end, $0.valueWord?.end ?? 0) }
        ends += stage.positional.map { $0.end }
        guard let end = ends.max() else { return }
        replace(end..<end, with: " {{argument}}")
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

    /// Values worth offering for a placeholder, from its name.
    static func suggestions(for name: String) -> [String] {
        let n = name.lowercased()
        if Int(n) != nil { return ["3", "5", "10", "20"] }
        if n.contains("file") || n.contains("path") || n.contains("name") { return ["notes.txt", "names.txt", "server.log", "data.csv", "readme.md"] }
        if n.contains("folder") || n.contains("dir") { return [".", "src", "photos"] }
        if n.contains("text") || n.contains("pattern") || n.contains("query") || n.contains("string") { return ["error", "warn", "TODO"] }
        if n.contains("branch") { return ["main", "dev"] }
        if n.contains("count") || n == "n" || n.contains("number") { return ["3", "5", "10"] }
        return []
    }
}

struct WorkbenchDock: View {
    @ObservedObject var model: WorkbenchModel
    let theme: Theme
    let accent: Color
    let onInsert: (String) -> Void

    @AppStorage("cheatsheet.workbench.collapsed") private var collapsed = false
    @AppStorage("cheatsheet.workbench.height") private var height = 380.0
    @State private var dragStart: Double?
    @State private var copied = false
    @State private var fillValue = ""

    private var x: CommandExplainer.Explanation { model.explanation }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            grip
            header
            if !collapsed {
                fills
                FadedDivider()
                HStack(alignment: .top, spacing: 0) {
                    ScrollView { CommandBuilder(model: model, theme: theme, accent: accent).padding(16).frame(maxWidth: .infinity, alignment: .leading) }
                    FadedDivider(axis: .vertical)
                    ScrollView { preview.padding(16).frame(maxWidth: .infinity, alignment: .leading) }
                }
                .frame(height: CGFloat(height))
            }
        }
        .background(theme.sidebar)
    }

    // MARK: Chrome

    private var grip: some View {
        Rectangle()
            .fill(Color.clear)
            .frame(height: 7)
            .overlay(Capsule().fill(theme.surfaceBorder).frame(width: 36, height: 3))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 1)
                .onChanged { value in
                    let start = dragStart ?? height
                    dragStart = start
                    height = max(180, min(620, start - Double(value.translation.height)))
                }
                .onEnded { _ in dragStart = nil })
            .help("Drag to resize the workbench")
            .opacity(collapsed ? 0 : 1)
    }

    /// One row: the title, the command field, and Copy and Insert at the end.
    private var header: some View {
        HStack(spacing: 10) {
            Button {
                collapsed.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: collapsed ? "chevron.right" : "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .frame(width: 10)
                    Text("Workbench").font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(theme.textPrimary)
                .frame(width: 100, alignment: .leading)
            }
            .buttonStyle(.plain)
            .help(collapsed ? "Open the workbench" : "Close the workbench")
            TextField("Type a command, or press Build on any example", text: $model.text)
                .textFieldStyle(.plain)
                .font(.system(size: 13, weight: .medium, design: .monospaced))
                .autocorrectionDisabled()
                .onSubmit { onInsert(model.text) }
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme.background))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(theme.surfaceBorder))
            Button(copied ? "Copied" : "Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(model.text, forType: .string)
                copied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
            }
            .frame(width: 64)
            .help("Copy this command")
            Button("Insert") { onInsert(model.text) }
                .frame(width: 64)
                .help("Put this in the composer's input. It is not run.")
                .disabled(model.text.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .controlSize(.regular)
        .padding(.horizontal, 16)
        .padding(.top, 2)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var fills: some View {
        let phs = x.placeholders
        if !phs.isEmpty {
            HStack(spacing: 8) {
                Text("Fill in").font(.system(size: 11)).foregroundStyle(theme.textSecondary)
                if let i = model.fillIndex, i < phs.count {
                    Text("{{\(phs[i].name)}}").font(.system(size: 12, design: .monospaced)).italic().foregroundStyle(Color.orange)
                    TextField("value", text: $fillValue)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 140)
                        .onSubmit { commitFill(fillValue) }
                    ForEach(WorkbenchModel.suggestions(for: phs[i].name), id: \.self) { s in
                        Button(s) { commitFill(s) }.controlSize(.small)
                    }
                    Button("Cancel") { model.fillIndex = nil }.controlSize(.small)
                } else {
                    ForEach(Array(phs.enumerated()), id: \.offset) { i, p in
                        Button { fillValue = ""; model.fillIndex = i } label: {
                            Text("{{\(p.name)}}").font(.system(size: 12, design: .monospaced)).italic().foregroundStyle(Color.orange)
                                .padding(.horizontal, 8).padding(.vertical, 1)
                                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.orange.opacity(0.7)))
                        }
                        .buttonStyle(.plain)
                        .help("Give \(p.name) a value")
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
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
        case .command, .prefix: return Color(nsColor: .systemGreen)
        case .flag, .sub, .unknown: return Color(nsColor: .systemTeal)
        case .assign: return Color(nsColor: .systemPurple)
        case .redirect: return Color(nsColor: .systemBlue)
        case .arg: return placeholder ? Color.orange : (quoted ? Color(nsColor: .systemBrown) : Color.primary)
        }
    }

    static func colored(_ text: String, _ x: CommandExplainer.Explanation, hot: String?, accent: Color) -> AttributedString {
        var a = AttributedString(text)
        a.font = .system(size: 13, design: .monospaced)
        func span(_ r: Range<Int>) -> Range<AttributedString.Index>? {
            let units = text.utf16.count
            guard r.lowerBound >= 0, r.upperBound <= units, r.lowerBound < r.upperBound else { return nil }
            let lo = String.Index(utf16Offset: r.lowerBound, in: text)
            let hi = String.Index(utf16Offset: r.upperBound, in: text)
            guard let l = AttributedString.Index(lo, within: a), let h = AttributedString.Index(hi, within: a) else { return nil }
            return l..<h
        }
        for l in x.links { if let s = span(l.range) { a[s].foregroundColor = Color(nsColor: .systemBlue) } }
        for st in x.stages {
            for row in st.rows {
                guard let s = span(row.range) else { continue }
                let quoted = row.text.hasPrefix("'") || row.text.hasPrefix("\"")
                a[s].foregroundColor = color(row.kind, placeholder: row.placeholder != nil, quoted: quoted)
                if row.kind == .unknown { a[s].underlineStyle = .single }
                if row.id == hot { a[s].backgroundColor = accent.opacity(0.28) }
            }
        }
        return a
    }

    // MARK: Shared bits

    private func paneTitle(_ s: String, trailing: String? = nil) -> some View {
        wbPaneTitle(s, trailing: trailing, theme: theme)
    }

    private func slice(_ range: Range<Int>) -> String { wbSlice(model.text, range) }

    private func numberBadge(_ n: Int) -> some View { wbNumberBadge(n, theme: theme) }

    // MARK: Preview

    private var preview: some View {
        VStack(alignment: .leading, spacing: 10) {
            paneTitle(x.lens != nil ? "Preview · diagram" : "Preview", trailing: "Made-up folder ~/projects/atlas · nothing is run")
            if let lens = x.lens {
                lensView(lens)
            } else if !model.pipelines.contains(where: { $0.stages.contains { $0.stage.command != nil } }) {
                Text("Type a command to see what it would print on a made-up folder. Nothing is run.")
                    .font(.system(size: 12)).foregroundStyle(theme.textSecondary)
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
                if k > 0 { Image(systemName: "arrow.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color(nsColor: .systemBlue)).padding(.leading, 12) }
                panel(r, number: pl.stages.count > 1 ? k + 1 : nil, last: k == pl.stages.count - 1,
                      next: k + 1 < pl.stages.count ? pl.stages[k + 1] : nil, pipeline: pl)
            }
        }
    }

    private func panel(_ r: CommandSimulator.StageResult, number: Int?, last: Bool, next: CommandSimulator.StageResult?, pipeline: CommandSimulator.Pipeline) -> some View {
        let src = r.stage.range
        let count = r.status == .ok ? "\(r.out.count + r.err.count) line\(r.out.count + r.err.count == 1 ? "" : "s")" : ""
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
                ScrollView([.horizontal, .vertical]) {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(r.out.enumerated()), id: \.offset) { i, line in
                            Text(line.isEmpty ? " " : line)
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(theme.textPrimary)
                                .opacity((r.dropped?[safe: i] ?? false) ? 0.3 : 1)
                                .animation(.easeInOut(duration: 0.25), value: r.dropped?[safe: i] ?? false)
                                .fixedSize()
                        }
                        ForEach(Array(r.err.enumerated()), id: \.offset) { _, line in
                            Text(line).font(.system(size: 11.5, design: .monospaced)).foregroundStyle(Color.red).fixedSize()
                        }
                        if r.out.isEmpty && r.err.isEmpty {
                            Text(r.sink ?? "(no output)").font(.system(size: 11.5)).italic().foregroundStyle(theme.textSecondary)
                        }
                    }
                    .padding(.horizontal, 10).padding(.vertical, 6)
                }
                .frame(maxHeight: 190)
            } else {
                Text(r.message ?? "").font(.system(size: 12)).foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(10)
            }
            if let foot = footer(r, next: next, pipeline: pipeline, last: last) {
                Divider()
                Text(foot).font(.system(size: 11)).foregroundStyle(theme.textSecondary).padding(.horizontal, 10).padding(.vertical, 5)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .background(last ? theme.surface : theme.background)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(theme.surfaceBorder))
    }

    private func footer(_ r: CommandSimulator.StageResult, next: CommandSimulator.StageResult?, pipeline: CommandSimulator.Pipeline, last: Bool) -> String? {
        guard r.status == .ok else { return nil }
        if last, let red = pipeline.redirect {
            return "Written to \(red.file)" + (red.op.contains(">>") ? " (added to the end)" : " (replacing what is there)") + ". Nothing prints."
        }
        if let next, next.status == .ok, let nm = next.stage.command {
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
                }
            }
        }
        func lane(_ title: String, _ items: [String], empty: String, struck: Bool = false) -> some View {
            VStack(alignment: .leading, spacing: 4) {
                Text(title.uppercased()).font(.system(size: 9, weight: .semibold)).foregroundStyle(theme.textSecondary)
                if items.isEmpty { Text(empty).font(.system(size: 11)).italic().foregroundStyle(theme.textSecondary) }
                ForEach(items, id: \.self) {
                    Text($0).font(.system(size: 11, design: .monospaced)).strikethrough(struck)
                        .foregroundStyle(struck ? Color.red : theme.textPrimary)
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

/// The Blueprint: the command taken apart, one piece to a row, in the Cheatsheet's right-hand column.
/// A flag's row ends in an X that takes the flag out of the command.
struct BlueprintPanel: View {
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
            paneTitle("Blueprint")
            if x.sentence.isEmpty {
                Text("Type a command and it is explained here, one piece at a time.")
                    .font(.system(size: 12)).foregroundStyle(theme.textSecondary)
            } else {
                Text(x.sentence).font(.system(size: 14)).foregroundStyle(theme.textPrimary).fixedSize(horizontal: false, vertical: true)
            }
            if let p = x.pattern { Text(p).font(.system(size: 12)).foregroundStyle(accent) }
            let stages = visibleStages
            ForEach(Array(stages.enumerated()), id: \.offset) { k, st in
                if k > 0 { pipeCaption(before: st.index, step: k) }
                stageCard(st, number: stages.count > 1 ? k + 1 : nil)
            }
            if !x.notes.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(x.notes.enumerated()), id: \.offset) { _, n in noteRow(n) }
                }
                .padding(.top, 4)
            }
        }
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
            Text(op).font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundStyle(Color(nsColor: .systemBlue))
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
        let tint: Color = n.level == .danger ? .red : (n.level == .warn ? .orange : theme.textSecondary)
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

fileprivate func wbNumberBadge(_ n: Int, theme: Theme) -> some View {
    Text("\(n)")
        .font(.system(size: 10, weight: .semibold, design: .monospaced))
        .foregroundStyle(theme.background)
        .frame(width: 18, height: 18)
        .background(Circle().fill(theme.textSecondary))
}

// MARK: - Visual command builder

/// A one-line text field that hands back what was typed as it is typed, and follows the command
/// when something else changes it. An empty field changes nothing.
private struct BuilderField: View {
    let value: String
    let placeholder: String
    let theme: Theme
    let commit: (String) -> Void
    @State private var draft = ""

    var body: some View {
        TextField(placeholder, text: $draft)
            .textFieldStyle(.plain)
            .font(.system(size: 12, design: .monospaced))
            .autocorrectionDisabled()
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(theme.background))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(theme.surfaceBorder))
            .onAppear { draft = value }
            .onChange(of: value) { _, new in
                if new != draft.trimmingCharacters(in: .whitespaces) { draft = new }
            }
            .onChange(of: draft) { _, new in
                let t = new.trimmingCharacters(in: .whitespaces)
                if !t.isEmpty && t != value { commit(t) }
            }
    }
}

/// Builds a command from parts: choose the program and subcommand, switch flags on from a list, edit
/// each value and argument in its own field, join steps with pipes and conditions, and see the line
/// coloured and checked as it grows. It edits the same text as the field above it, so either can be used.
struct CommandBuilder: View {
    @ObservedObject var model: WorkbenchModel
    let theme: Theme
    let accent: Color

    private var x: CommandExplainer.Explanation { model.explanation }
    private var stages: [CommandExplainer.Stage] { x.stages.filter { $0.commandWord != nil } }

    private static let starters = ["ls", "grep", "find", "git", "tar", "curl", "sed", "awk", "chmod", "ssh"]
    private static let connectors: [(op: String, words: String)] = [
        ("|", "feeds the next step"),
        ("&&", "next step only if this worked"),
        ("||", "next step only if this failed"),
        (";", "then the next, whatever happened"),
        ("&", "runs in the background"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            wbPaneTitle("Visual command builder", trailing: "Edits the command above", theme: theme)
            highlighted
            validation
            if stages.isEmpty {
                starter
            } else {
                let list = stages
                ForEach(list, id: \.index) { st in
                    if st.index != list.first?.index { connector(before: st) }
                    stageCard(st, number: list.count > 1 ? (list.firstIndex { $0.index == st.index } ?? 0) + 1 : nil, canRemove: list.count > 1)
                }
                footerControls
            }
        }
    }

    // MARK: Live syntax highlighting

    private var highlighted: some View {
        VStack(alignment: .leading, spacing: 6) {
            Group {
                if model.text.isEmpty {
                    Text("Your command appears here, coloured as you build it.")
                        .font(.system(size: 12)).foregroundStyle(theme.textSecondary)
                } else {
                    Text(WorkbenchDock.colored(model.text, x, hot: model.hotRow, accent: accent))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.background))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(theme.surfaceBorder))
            HStack(spacing: 10) {
                legend("program", Color(nsColor: .systemGreen))
                legend("flag", Color(nsColor: .systemTeal))
                legend("text", Color(nsColor: .systemBrown))
                legend("pipe", Color(nsColor: .systemBlue))
                legend("{{fill in}}", Color.orange)
            }
        }
    }

    private func legend(_ word: String, _ color: Color) -> some View {
        Text(word).font(.system(size: 10, design: .monospaced)).foregroundStyle(color)
    }

    // MARK: Command validation

    @ViewBuilder
    private var validation: some View {
        if !model.text.trimmingCharacters(in: .whitespaces).isEmpty {
            let issues = model.issues
            VStack(alignment: .leading, spacing: 4) {
                if issues.isEmpty {
                    Label("The command checks out", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 12)).foregroundStyle(Color(nsColor: .systemGreen))
                } else {
                    ForEach(Array(issues.enumerated()), id: \.offset) { _, issue in
                        let tint: Color = issue.level == .danger ? .red : (issue.level == .warn ? .orange : theme.textSecondary)
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Image(systemName: issue.level == .danger ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                                .font(.system(size: 10)).foregroundStyle(tint)
                            Text(issue.text).font(.system(size: 12)).foregroundStyle(theme.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.surface))
        }
    }

    // MARK: Starting

    private var starter: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Start with a program")
                .font(.system(size: 12)).foregroundStyle(theme.textSecondary)
            HStack(spacing: 6) {
                ForEach(Self.starters, id: \.self) { name in
                    Button(name) { model.start(name) }
                        .controlSize(.small)
                }
            }
            Text("Or pick any program from the list on the left and press a flag to add it.")
                .font(.system(size: 11)).foregroundStyle(theme.textSecondary)
        }
    }

    // MARK: One step

    private func stageCard(_ st: CommandExplainer.Stage, number: Int?, canRemove: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if let number { wbNumberBadge(number, theme: theme) }
                BuilderField(value: st.commandWord?.value ?? "", placeholder: "program", theme: theme) { model.rename(st, to: $0) }
                    .frame(width: 120)
                subcommandMenu(st)
                flagMenu(st)
                Spacer(minLength: 0)
                if canRemove {
                    Button { model.removeStage(st) } label: {
                        Image(systemName: "trash").font(.system(size: 11)).foregroundStyle(theme.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .help("Remove this step")
                    .accessibilityLabel("Remove this step")
                }
            }
            ForEach(Array(st.uses.enumerated()), id: \.offset) { _, use in
                if !use.synthetic && (use.entry.takesSeparateValue || use.value != nil) { valueEditor(use) }
            }
            ForEach(Array(st.positional.enumerated()), id: \.offset) { i, word in
                HStack(spacing: 8) {
                    Text("argument \(i + 1)")
                        .font(.system(size: 11)).foregroundStyle(theme.textSecondary)
                        .frame(width: 84, alignment: .leading)
                    BuilderField(value: word.value, placeholder: "value", theme: theme) {
                        model.replace(word.start..<word.end, with: WorkbenchModel.quote($0))
                    }
                    Button { model.cut(word.start..<word.end) } label: {
                        Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(theme.textSecondary)
                            .frame(width: 20, height: 20).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Remove this argument")
                    .accessibilityLabel("Remove argument \(i + 1)")
                }
            }
            Button { model.addArgument(to: st) } label: { Label("Add argument", systemImage: "plus") }
                .controlSize(.small)
                .help("Add a file, folder, pattern or other argument to this step")
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.background))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(theme.surfaceBorder))
    }

    /// A flag that takes a value, with a field for it.
    private func valueEditor(_ use: CommandExplainer.Use) -> some View {
        HStack(spacing: 8) {
            Text(use.entry.names[0])
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(Color(nsColor: .systemTeal))
                .frame(width: 84, alignment: .leading)
                .lineLimit(1)
            if use.attached {
                Text(use.value ?? "").font(.system(size: 12, design: .monospaced)).foregroundStyle(theme.textSecondary)
                Spacer(minLength: 0)
            } else {
                BuilderField(value: use.value ?? "", placeholder: "value", theme: theme) { model.setValue(of: use, to: $0) }
            }
        }
    }

    // MARK: Subcommands and flags

    @ViewBuilder
    private func subcommandMenu(_ st: CommandExplainer.Stage) -> some View {
        if let spec = st.spec, spec.hasSubcommands, let program = st.command {
            Menu {
                ForEach(spec.subcommands, id: \.display) { sub in
                    Button(sub.names[0]) { model.useSubcommand(program: program, subcommand: sub.names[0]) }
                }
            } label: {
                Text(st.subcommand?.names[0] ?? "subcommand")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Choose what \(program) should do")
        }
    }

    @ViewBuilder
    private func flagMenu(_ st: CommandExplainer.Stage) -> some View {
        if let spec = st.spec, let program = st.command {
            let sub = st.subcommand?.names[0]
            let options = spec.options(after: st.subcommand)
            Menu {
                ForEach(options, id: \.display) { entry in
                    let on = model.isActive(program: program, flag: entry, subcommand: sub)
                    Button { model.toggle(program: program, flag: entry, subcommand: sub) } label: {
                        if on {
                            Label(entry.display, systemImage: "checkmark")
                        } else {
                            Text(entry.display)
                        }
                    }
                }
            } label: {
                Label("Flags", systemImage: "flag")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .disabled(options.isEmpty)
            .help(options.isEmpty && spec.hasSubcommands && st.subcommand == nil ? "Choose a subcommand first" : "Switch flags on or off")
        }
    }

    // MARK: Conditions between steps

    @ViewBuilder
    private func connector(before st: CommandExplainer.Stage) -> some View {
        let k = st.index - 1
        if k >= 0, k < x.links.count {
            let op = x.links[k].op
            Menu {
                ForEach(Self.connectors, id: \.op) { c in
                    Button("\(c.op)   \(c.words)") { model.setLink(k, to: c.op) }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(op).font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundStyle(Color(nsColor: .systemBlue))
                    Text(Self.connectors.first { $0.op == op }?.words ?? "")
                        .font(.system(size: 11)).foregroundStyle(theme.textSecondary)
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .padding(.leading, 10)
            .help("Change how this step is joined to the one before")
        }
    }

    private var footerControls: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(Self.connectors, id: \.op) { c in
                    Button("\(c.op)   \(c.words)") { model.addStage(joinedBy: c.op) }
                }
            } label: {
                Label("Add step", systemImage: "plus.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Join another program on, as a pipe or a condition")
            Menu {
                Button(">   write to a file, replacing it") { model.addRedirect(">") }
                Button(">>  add to the end of a file") { model.addRedirect(">>") }
                Button("2>&1  send errors the same way") { model.addRedirect("2>&1") }
            } label: {
                Label("Redirect", systemImage: "arrow.right.doc.on.clipboard")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Send the output to a file")
            Spacer(minLength: 0)
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
