import SwiftUI
import AppKit

/// The Workbench under the Cheatsheet page: type or build a command and see it explained, piece by
/// piece, with what it would print on a made-up folder. Nothing is run.
@MainActor
final class WorkbenchModel: ObservableObject {
    static let tries = [
        "ls -lth | head -3", "sort names.txt | uniq -c | sort -rn", "grep -i error server.log | wc -l",
        "find . -name '*.swift' -type f", "chmod +x notes.txt", "git reset --soft HEAD~1",
    ]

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

    init(text: String = WorkbenchModel.tries[0]) {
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
    @AppStorage("cheatsheet.workbench.height") private var height = 330.0
    @State private var dragStart: Double?
    @State private var copied = false
    @State private var fillValue = ""

    private var x: CommandExplainer.Explanation { model.explanation }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            grip
            header
            if !collapsed {
                editor
                fills
                HStack(alignment: .top, spacing: 0) {
                    ScrollView { blueprint.padding(14).frame(maxWidth: .infinity, alignment: .leading) }
                    FadedDivider(axis: .vertical)
                    ScrollView { preview.padding(14).frame(maxWidth: .infinity, alignment: .leading) }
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

    private var header: some View {
        HStack(spacing: 10) {
            Button {
                collapsed.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: collapsed ? "chevron.right" : "chevron.down").font(.system(size: 9, weight: .semibold))
                    Text("Workbench").font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(theme.textPrimary)
            }
            .buttonStyle(.plain)
            .help(collapsed ? "Open the workbench" : "Close the workbench")
            Text("Try").font(.system(size: 11)).foregroundStyle(theme.textSecondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(WorkbenchModel.tries, id: \.self) { t in
                        Button { collapsed = false; model.set(t) } label: {
                            Text(t)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(theme.textSecondary)
                                .padding(.horizontal, 9).padding(.vertical, 2)
                                .overlay(Capsule().strokeBorder(theme.surfaceBorder))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Spacer(minLength: 0)
            Text("Made-up folder ~/projects/atlas · nothing here is run")
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    private var editor: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                TextField("Type a command, or press Build on any example", text: $model.text, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14, weight: .medium, design: .monospaced))
                    .lineLimit(1...4)
                    .autocorrectionDisabled()
                    .onSubmit { onInsert(model.text) }
                if !model.text.isEmpty {
                    Text(Self.colored(model.text, x, hot: model.hotRow, accent: accent))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme.background))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(theme.surfaceBorder))
            Button(copied ? "Copied" : "Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(model.text, forType: .string)
                copied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
            }
            .controlSize(.regular)
            Button("Insert") { onInsert(model.text) }
                .controlSize(.regular)
                .help("Put this in the composer's input. It is not run.")
                .disabled(model.text.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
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
            .padding(.bottom, 6)
        }
    }

    private func commitFill(_ value: String) {
        let v = value.trimmingCharacters(in: .whitespaces)
        if v.isEmpty { return }
        model.fill(v)
        fillValue = ""
    }

    // MARK: The command, coloured

    private static func color(_ kind: CommandExplainer.RowKind, placeholder: Bool, quoted: Bool) -> Color {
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

    // MARK: Blueprint

    private func paneTitle(_ s: String) -> some View {
        Text(s.uppercased()).font(.system(size: 10, weight: .semibold)).tracking(0.6).foregroundStyle(theme.textSecondary)
    }

    private func slice(_ range: Range<Int>) -> String {
        let ns = model.text as NSString
        guard range.lowerBound >= 0, range.upperBound <= ns.length, range.lowerBound <= range.upperBound else { return "" }
        return ns.substring(with: NSRange(location: range.lowerBound, length: range.count))
    }

    private var visibleStages: [CommandExplainer.Stage] { x.stages.filter { !$0.rows.isEmpty } }

    private var blueprint: some View {
        VStack(alignment: .leading, spacing: 8) {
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

    private func numberBadge(_ n: Int) -> some View {
        Text("\(n)")
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .foregroundStyle(theme.background)
            .frame(width: 18, height: 18)
            .background(Circle().fill(theme.textSecondary))
    }

    private func rowView(_ row: CommandExplainer.Row) -> some View {
        let hot = model.hotRow == row.id
        return HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(row.text)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(Self.color(row.kind, placeholder: row.placeholder != nil, quoted: row.text.hasPrefix("'") || row.text.hasPrefix("\"")))
                .frame(minWidth: 84, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.label + (row.missingValue ? " (needs a value)" : ""))
                    .font(.system(size: 12))
                    .foregroundStyle(row.unknownTool || row.kind == .unknown ? theme.textSecondary : theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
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

    // MARK: Preview

    private var preview: some View {
        VStack(alignment: .leading, spacing: 10) {
            paneTitle(x.lens != nil ? "Preview · diagram" : "Preview · made-up folder")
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
        VStack(alignment: .leading, spacing: 8) {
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

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
