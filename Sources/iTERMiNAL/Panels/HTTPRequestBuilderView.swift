import AppKit
import SwiftUI

/// Everything that makes up a request besides the method and URL, which
/// live in the pane's own toolbar: headers, and — for a method that takes
/// one — a body.
struct HTTPRequestBuilderView: View {
    @ObservedObject var model: HTTPClientModel
    /// Told what the rows need, so the pane can give the builder just that.
    var naturalHeight: (CGFloat) -> Void = { _ in }
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    /// What is wrong with a JSON body, once it has been still for a moment.
    @State private var jsonProblem: JSONBodyTools.Problem?

    private var bodyKind: HTTPBodyKind? { HTTPBodyKind.detect(in: model.headerFields) }

    /// Switching only changes which rows are drawn; nothing is sent.
    private var sectionPicker: some View {
        PanelChoice(title: "Request section", options: HTTPBuilderSection.allCases.map {
            PanelChoiceOption(value: $0, label: $0.rawValue)
        }, selection: $model.builderSection)
        .padding(.horizontal, PanelMetrics.inset)
        .padding(.top, 6)
    }

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                requestHeading(theme: theme)
                sectionPicker
                switch model.builderSection {
                case .headers: headersSection(theme: theme)
                case .params: HTTPParamsEditorView(model: model, theme: theme)
                }
                FadedDivider()
                HTTPAuthEditorView(model: model, theme: theme)
                if !HTTPMethod.bodylessByConvention.contains(model.method) {
                    FadedDivider()
                    bodySection(theme: theme)
                }
            }
            .padding(.bottom, PanelMetrics.compact)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { naturalHeight($0) }
        }
        .background(theme.background)
    }

    // MARK: Request

    /// Names the editor as the Request, apart from the Library beside it and the
    /// Response under it. Method and URL stay in the toolbar above.
    private func requestHeading(theme: Theme) -> some View {
        let sent = model.headerFields.filter { $0.isEnabled && !$0.name.isEmpty }.count
        return HStack(spacing: PanelMetrics.iconGap) {
            Text("Request")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text("\(model.method.rawValue) · \(sent == 1 ? "1 header" : "\(sent) headers")")
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, PanelMetrics.inset)
        .padding(.top, 8)
    }

    // MARK: Headers

    private func headersSection(theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Headers")
                .accessibilityLabel("Request Headers")
                .accessibilityAddTraits(.isHeader)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(theme.textSecondary)
                .padding(.horizontal, PanelMetrics.inset)
                .padding(.top, 8)

            // Iterates by value and binds by id on purpose; see
            // `Binding.element(matching:)` for why.
            ForEach(model.headerFields) { field in
                let binding = $model.headerFields.element(matching: field)
                HStack(spacing: 4) {
                    Toggle("Send", isOn: binding.isEnabled)
                        .toggleStyle(.checkbox)
                        .labelsHidden()
                        .help(field.isEnabled ? "Sent with the request. Switch off to keep the row without sending it." : "Not sent")
                    HStack(spacing: 2) {
                        TextField("Name", text: binding.name)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12, design: .monospaced))
                            .frame(maxWidth: .infinity)
                        suggestionMenu(HTTPHeaderCatalog.names, help: "Common header names") { binding.name.wrappedValue = $0 }
                        // Share the name column with the separator so a 360 pt
                        // pane can display Content-Type and application/json together.
                        Text(":")
                            .foregroundStyle(theme.textSecondary)
                            .padding(.leading, 2)
                    }
                    HStack(spacing: 2) {
                        TextField("Value", text: binding.value)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12, design: .monospaced))
                            .frame(maxWidth: .infinity)
                        let values = HTTPHeaderCatalog.values(for: field.name)
                        if !values.isEmpty {
                            suggestionMenu(values, help: "Common values for \(field.name)") { binding.value.wrappedValue = $0 }
                        }
                    }
                    Button {
                        model.headerFields.removeAll { $0.id == field.id }
                        if model.headerFields.isEmpty {
                            model.headerFields.append(HTTPHeaderField(name: "", value: ""))
                        }
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(PanelIconStyle())
                    .focusEffectDisabled()
                    .accessibilityLabel("Remove header")
                }
                // A row that is off reads as off.
                .opacity(field.isEnabled ? 1 : 0.5)
                .padding(.horizontal, PanelMetrics.inset)
                .padding(.vertical, 3)
            }

            Button {
                model.headerFields.append(HTTPHeaderField(name: "", value: ""))
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "plus.circle")
                    Text("Add Header")
                }
                .font(.system(size: 11))
                .frame(minHeight: PanelMetrics.iconTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(PanelPressStyle())
            .foregroundStyle(theme.textSecondary)
            .padding(.horizontal, PanelMetrics.inset)
            .padding(.vertical, 4)
        }
    }

    /// A small menu of words to put in a field. It fills the field; it never
    /// sends anything.
    private func suggestionMenu(_ items: [String], help: String, choose: @escaping (String) -> Void) -> some View {
        Menu {
            ForEach(items, id: \.self) { item in
                Button(item) { choose(item) }
            }
        } label: {
            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .semibold))
                .frame(width: PanelMetrics.iconTarget, height: PanelMetrics.iconTarget)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(PanelPressStyle())
        .menuIndicator(.hidden)
        .fixedSize()
        .help(help)
        .accessibilityLabel(help)
    }

    // MARK: Body

    private func bodySection(theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text("Body")
                    .accessibilityLabel("Request Body")
                    .accessibilityAddTraits(.isHeader)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                Menu {
                    ForEach(HTTPBodyKind.allCases) { kind in
                        Button(kind.title) {
                            model.headerFields = HTTPBodyKind.applying(kind, to: model.headerFields)
                        }
                    }
                } label: {
                    Text(bodyKindLabel)
                        .font(.system(size: 11))
                }
                .menuStyle(.button)
                .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 6, fontSize: 11))
                .lineLimit(1)
                .help("Sets the Content-Type header to match the body")
                Spacer(minLength: 0)
                if bodyKind == .json {
                    Button("Format JSON", action: formatJSON)
                        .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 6, fontSize: 11))
                        .fixedSize()
                        .disabled(model.bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .help("Indent the body. Keys stay in the order typed.")
                }
            }
            .padding(.horizontal, PanelMetrics.inset)
            .padding(.top, 8)

            HTTPBodyEditor(model: model, foreground: theme.textPrimary)
                .id(model.id)
                .padding(.horizontal, 6)
                .frame(minHeight: 80)

            if bodyKind == .json, let jsonProblem {
                Label(jsonProblem.summary, systemImage: "exclamationmark.triangle")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.ink(.caution))
                    .padding(.horizontal, PanelMetrics.inset)
                    .padding(.bottom, 6)
                    .textSelection(.enabled)
            }
        }
        // Looked at once the body has been still for a moment, off the main
        // thread, and not at all unless it is JSON: a long body is not parsed
        // at every key.
        .task(id: bodyKind == .json ? model.bodyText : "") {
            guard bodyKind == .json else {
                jsonProblem = nil
                return
            }
            try? await Task.sleep(nanoseconds: 300_000_000)
            if Task.isCancelled { return }
            let text = model.bodyText
            let problem = await Task.detached(priority: .utility) { JSONBodyTools.problem(in: text) }.value
            if !Task.isCancelled { jsonProblem = problem }
        }
    }

    private var bodyKindLabel: String {
        if let kind = bodyKind { return "Content-Type: \(kind.title)" }
        if let type = HTTPBodyKind.contentType(in: model.headerFields) {
            return "Content-Type: \(HTTPAddress.mediaType(fromContentType: type) ?? type)"
        }
        return "Content-Type: none"
    }

    private func formatJSON() {
        switch JSONBodyTools.formatted(model.bodyText) {
        case .success(let tidy):
            model.bodyText = tidy
            jsonProblem = nil
        case .failure(let problem):
            jsonProblem = problem
        }
    }
}

/// Keep the draft in sync with native typing, Undo and Redo, even when
/// resizing the pane changes the presentation of its library.
private struct HTTPBodyEditor: NSViewRepresentable {
    @ObservedObject var model: HTTPClientModel
    let foreground: Color
    @Environment(\.isEnabled) private var isEnabled

    final class Coordinator: NSObject, NSTextViewDelegate {
        let model: HTTPClientModel
        weak var editor: NSTextView?
        let undo = UndoManager()

        init(_ model: HTTPClientModel) {
            self.model = model
            super.init()
            // A native undo group can finish without another typing callback.
            for name: Notification.Name in [.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
                NotificationCenter.default.addObserver(self, selector: #selector(syncDraft(_:)), name: name, object: undo)
            }
        }

        func undoManager(for view: NSTextView) -> UndoManager? { undo }

        func textDidChange(_ notification: Notification) { syncDraft(notification) }

        @objc private func syncDraft(_ notification: Notification) {
            guard let editor, editor.string != model.bodyText else { return }
            model.bodyText = editor.string
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(model) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.drawsBackground = false
        guard let editor = scroll.documentView as? NSTextView else { return scroll }
        editor.drawsBackground = false
        editor.isRichText = false
        editor.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.allowsUndo = true
        context.coordinator.editor = editor
        editor.delegate = context.coordinator
        editor.setAccessibilityLabel("Request body")
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let editor = scroll.documentView as? NSTextView else { return }
        let text = model.bodyText
        editor.isEditable = isEnabled
        let color = NSColor(foreground)
        if editor.textColor != color { editor.textColor = color }
        if editor.string != text && !editor.hasMarkedText() {
            // Loading a different draft invalidates the old edit ranges.
            context.coordinator.undo.removeAllActions()
            editor.string = text
        }
    }
}
