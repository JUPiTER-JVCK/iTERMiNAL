import SwiftUI

// The coloured command as pieces that can be pressed. Pressing one says what it is and offers its
// edits, which splice the line like every other edit.

/// The line, coloured by what each word is.
struct CommandTokenLine: View {
    @ObservedObject var model: WorkbenchModel
    let theme: Theme
    let accent: Color
    var selectedRange: Range<Int>? = nil

    /// The piece being inspected: where it starts, so that editing its value keeps it open and
    /// taking it out does not hand the popover to its neighbour.
    @State private var inspected: Spot?
    @FocusState private var focusedToken: Int?

    private struct Spot: Equatable {
        var start: Int
        var kind: CommandExplainer.RowKind?
    }

    var body: some View {
        TokenFlow(space: 8, lineSpacing: 4) {
            ForEach(CommandDraft.tokens(for: model.explanation)) { token in
                view(token).layoutValue(key: SpaceBefore.self, value: token.spaceBefore)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: focusedToken) { _, id in
            if let token = CommandDraft.tokens(for: model.explanation).first(where: { $0.id == id }) {
                model.selectedTokenRange = token.range
            }
        }
    }

    @ViewBuilder
    private func view(_ token: CommandDraft.Token) -> some View {
        if token.row == nil, token.link == nil {
            word(token, tint: theme.textSecondary)
        } else {
            let spot = Spot(start: token.range.lowerBound, kind: token.row?.kind)
            Button {
                model.selectedTokenRange = token.range
                inspected = spot
            } label: { word(token, tint: tint(token)) }
                .buttonStyle(.plain)
                .focused($focusedToken, equals: token.id)
                .onHover { inside in
                    guard let id = token.row?.id else { return }
                    if inside { model.hotRow = id } else if model.hotRow == id { model.hotRow = nil }
                }
                .help(token.row?.label ?? "What joins these two steps")
                .accessibilityLabel(token.text)
                .accessibilityHint(token.row?.label ?? "What joins these two steps")
                .accessibilityAddTraits(isSelected(token) ? .isSelected : [])
                .popover(isPresented: Binding(
                    get: { inspected == spot },
                    set: { if !$0, inspected == spot { inspected = nil } }
                ), arrowEdge: .bottom) {
                    TokenInspector(model: model, theme: theme, token: token) { inspected = nil }
                }
        }
    }

    private func word(_ token: CommandDraft.Token, tint: Color) -> some View {
        let lit = isSelected(token) || (token.row != nil && model.hotRow == token.row?.id)
        return Text(token.text)
            .font(.system(size: 13, design: .monospaced))
            .foregroundStyle(tint)
            .underline(token.row?.kind == .unknown)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .background(RoundedRectangle(cornerRadius: 3).fill(lit ? accent.opacity(0.28) : Color.clear))
            .contentShape(Rectangle())
    }

    private func isSelected(_ token: CommandDraft.Token) -> Bool {
        (selectedRange ?? model.selectedTokenRange)?.overlaps(token.range) == true
    }

    private func tint(_ token: CommandDraft.Token) -> Color {
        guard let row = token.row else { return .ink(.redirect) }
        let quoted = row.text.hasPrefix("'") || row.text.hasPrefix("\"")
        return WorkbenchDock.color(row.kind, placeholder: row.placeholder != nil, quoted: quoted)
    }
}

/// What one piece of the line is, and the edits it takes.
private struct TokenInspector: View {
    @ObservedObject var model: WorkbenchModel
    let theme: Theme
    let token: CommandDraft.Token
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(token.text)
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(2).truncationMode(.middle)
                Spacer(minLength: 0)
                Text(name).font(.system(size: 10, weight: .semibold)).textCase(.uppercase)
                    .foregroundStyle(theme.textSecondary)
            }
            if let row = token.row {
                details(row)
            } else if let link = token.link {
                joining(link)
            }
        }
        .padding(12)
        .frame(width: 340, alignment: .leading)
        .background(theme.background)
        .buttonStyle(StudioButtonStyle(theme: theme))
    }

    private var name: String {
        guard let row = token.row else { return "Between steps" }
        switch row.kind {
        case .assign: return "Variable"
        case .prefix: return "Before the program"
        case .command: return "Program"
        case .sub: return "Subcommand"
        case .flag: return "Flag"
        case .unknown: return "Not recognised"
        case .arg: return "Argument"
        case .redirect: return "Redirect"
        }
    }

    @ViewBuilder
    private func details(_ row: CommandExplainer.Row) -> some View {
        let field = model.draft.field(for: row)
        say(row.label + (row.missingValue ? " (needs a value)" : ""), theme.textPrimary)
        if let program = model.explanation.stages.first(where: { $0.index == row.stage })?.command, row.kind != .command {
            say(context(row, program: program), theme.textSecondary)
        }
        if let field {
            if field.risk > .normal {
                say(field.risk == .destructive ? "Using it is destructive." : "Use it with care.",
                    field.risk == .destructive ? .ink(.danger) : .ink(.caution))
            }
            if let kind = field.kind {
                say("Takes \(accepted(kind)).", theme.textSecondary)
                StudioValue(model: model, theme: theme, field: field)
                examples(field, kind)
            }
        }
        if let remove = removal(row, field) {
            Button("Take it out") { close(); remove() }
                .controlSize(.small)
        }
    }

    /// Why the piece is there: whose it is, and in which step.
    private func context(_ row: CommandExplainer.Row, program: String) -> String {
        let steps = model.explanation.stages.count
        let place = steps > 1 ? " in step \(row.stage + 1) of \(steps)" : ""
        switch row.kind {
        case .flag: return "A flag given to \(program)\(place)."
        case .arg: return "Handed to \(program)\(place)."
        case .sub: return "Says what \(program) is to do\(place)."
        default: return "Part of the \(program) command\(place)."
        }
    }

    private func accepted(_ kind: ValueKind) -> String {
        switch kind {
        case .text: return "any text"
        case .number: return "a whole number"
        case .signedNumber: return "a whole number, which may start with + or -"
        case .file: return "a file or path"
        case .folder: return "a folder"
        case .glob: return "a wildcard pattern"
        case .regex: return "a regular expression"
        case .choice(let choices): return "one of \(choices.map(\.value).joined(separator: ", "))"
        }
    }

    @ViewBuilder
    private func examples(_ field: CommandDraft.Field, _ kind: ValueKind) -> some View {
        // A choice's values are already all on its control.
        if case .choice = kind {} else {
            let offered = Array(CommandDraft.suggestions(kind: kind).prefix(3))
            if !offered.isEmpty {
                HStack(spacing: 6) {
                    Text("Such as").font(.system(size: 11)).foregroundStyle(theme.textSecondary)
                    ForEach(offered, id: \.self) { value in
                        Button(value) { model.set(field, to: value, expand: false) }
                            .controlSize(.small)
                    }
                }
            }
        }
    }

    private func removal(_ row: CommandExplainer.Row, _ field: CommandDraft.Field?) -> (() -> Void)? {
        switch row.kind {
        case .flag: return { model.removeFlag(row) }
        case .unknown, .redirect: return { model.cut(row.range) }
        case .arg:
            if let field { return { model.set(field, to: "", expand: false) } }
            return { model.cut(row.range) }
        case .assign, .prefix, .command, .sub: return nil
        }
    }

    @ViewBuilder
    private func joining(_ link: Int) -> some View {
        say(CommandBuilder.connectors.first { $0.op == token.text }.map { "Here, \($0.words)." } ?? "Joins two steps.", theme.textPrimary)
        VStack(alignment: .leading, spacing: 4) {
            ForEach(CommandBuilder.connectors.filter { $0.op != token.text }, id: \.op) { c in
                Button("\(c.op)   \(c.words)") { close(); model.setLink(link, to: c.op) }
                    .controlSize(.small)
            }
        }
    }

    private func say(_ words: String, _ tint: Color) -> some View {
        Text(words).font(.system(size: 12)).foregroundStyle(tint).fixedSize(horizontal: false, vertical: true)
    }
}

/// Whether the line has a space before a piece.
private struct SpaceBefore: LayoutValueKey {
    static let defaultValue = false
}

/// Pieces in reading order, wrapping at the width, spaced as the line is.
private struct TokenFlow: Layout {
    var space: CGFloat
    var lineSpacing: CGFloat

    private func frames(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
        var out: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, height: CGFloat = 0
        for view in subviews {
            var size = view.sizeThatFits(.unspecified)
            // A piece wider than the line wraps within itself.
            if size.width > width { size = view.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            var gap = x > 0 && view[SpaceBefore.self] ? space : 0
            if x > 0, x + gap + size.width > width {
                x = 0
                y += height + lineSpacing
                height = 0
                gap = 0
            }
            out.append(CGRect(origin: CGPoint(x: x + gap, y: y), size: size))
            x += gap + size.width
            height = max(height, size.height)
        }
        return out
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let all = frames(subviews, width: proposal.width ?? .greatestFiniteMagnitude)
        return CGSize(width: all.map(\.maxX).max() ?? 0, height: all.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, frames(subviews, width: bounds.width)) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                       proposal: ProposedViewSize(frame.size))
        }
    }
}
