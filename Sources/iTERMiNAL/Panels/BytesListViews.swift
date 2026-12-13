import SwiftUI

/// The Strings outlook: every run of readable text in the file, as `strings` would print it, with where it is.
/// Type to cut the list down; click a run to select its bytes in the dump.
struct StringsListView: View {
    @ObservedObject var model: BytesViewerModel
    let theme: Theme
    let accent: Color
    /// The most lines drawn: a filter finds the rest.
    private static let shown = 5000

    var body: some View {
        VStack(spacing: 0) {
            switch model.strings {
            case .idle:
                BytesListNotice(text: "Looking for text…", theme: theme)
            case .scanning(let fraction):
                BytesListProgress(fraction: fraction, text: "Looking for text…", theme: theme)
            case .ready(let scan):
                ready(scan)
            }
        }
        .background(theme.background)
    }

    @ViewBuilder
    private func ready(_ scan: StringScan) -> some View {
        let matching = StringScanner.filter(scan.strings, query: model.stringsFilter)
        HStack(spacing: 8) {
            TextField("Filter", text: $model.stringsFilter)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 5).fill(theme.background))
            Stepper(value: $model.stringsMinLength, in: 2...64) {
                Text("At least \(model.stringsMinLength)")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
            }
            .fixedSize()
            .help("The fewest characters a run of text must have to be listed")
            Text(countText(matching.count, of: scan.strings.count))
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
                .fixedSize()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(theme.surface)
        if let why = scan.stoppedEarly {
            Text(why)
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .background(theme.surface)
        }
        FadedDivider()
        if matching.isEmpty {
            BytesListNotice(text: scan.strings.isEmpty ? "No runs of text of \(model.stringsMinLength) characters or more." : "None of the text has that in it.", theme: theme)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(matching.prefix(StringsListView.shown).enumerated()), id: \.offset) { _, found in
                        line(found)
                    }
                    if matching.count > StringsListView.shown {
                        Text("\(matching.count - StringsListView.shown) more not listed: filter to find them.")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.textSecondary)
                            .padding(10)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func countText(_ matching: Int, of total: Int) -> String {
        matching == total ? "\(total.formatted())" : "\(matching.formatted()) of \(total.formatted())"
    }

    private func line(_ found: FoundString) -> some View {
        let isSelected = model.selection.map { $0.lowerBound == found.offset && $0.count == found.length } ?? false
        return Button {
            model.selectRange(offset: found.offset, length: found.length)
        } label: {
            HStack(spacing: 8) {
                Text("0x" + String(found.offset, radix: 16, uppercase: true))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(theme.textSecondary.opacity(0.8))
                    .frame(width: 84, alignment: .leading)
                Text(found.text.replacingOccurrences(of: "\t", with: "→"))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 6)
                if found.encoding != .ascii {
                    Text(found.encoding.title)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                        .fixedSize()
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 2)
            .background(isSelected ? accent.opacity(0.22) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Copy the text") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(found.text, forType: .string)
            }
        }
        .help(found.characters > found.text.count ? "\(found.characters) characters; the first \(found.text.count) are shown" : "\(found.characters) characters, \(found.length) bytes")
    }
}

/// The Compare outlook: the open file against another, byte for byte at the same offsets. The bytes that differ
/// are coloured in the dump, and listed here with what the other file has.
struct CompareView: View {
    @ObservedObject var model: BytesViewerModel
    let theme: Theme
    let accent: Color
    private static let shown = 5000

    var body: some View {
        VStack(spacing: 0) {
            header
            FadedDivider()
            if let url = model.compareURL {
                HStack {
                    Text("Left · \(model.fileName)")
                    Spacer()
                    Text("Right · \(url.lastPathComponent)")
                }
                .lineLimit(1)
                .font(.caption)
                .padding(.horizontal, 10)
                Text("Red · different bytes     Orange / -- · unmatched tail     ?? · unreadable")
                    .font(.caption2)
                    .foregroundStyle(theme.textSecondary)
            }
            switch model.comparison {
            case .idle:
                if model.compareURL == nil {
                    BytesListNotice(text: "Choose a file to compare this one with. The paired hex grids share the same offset and scroll position.", theme: theme)
                } else {
                    BytesListNotice(text: "Comparing…", theme: theme)
                }
            case .comparing(let fraction):
                BytesListProgress(fraction: fraction, text: "Comparing…", theme: theme)
            case .failed(let why):
                BytesListNotice(text: why, theme: theme)
            case .ready(let result):
                ready(result)
            }
        }
        .background(theme.background)
    }

    private var header: some View {
        HStack(spacing: 8) {
            if let url = model.compareURL {
                Text("With \(url.lastPathComponent)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(url.path)
            }
            Spacer(minLength: 0)
            Button(model.compareURL == nil ? "Choose a File…" : "Another File…") { model.chooseCompareFile() }
            if model.compareURL != nil {
                Button(action: model.previousDifference) { Image(systemName: "chevron.up") }
                    .help("The difference before the cursor")
                    .accessibilityLabel("The previous difference")
                Button(action: model.nextDifference) { Image(systemName: "chevron.down") }
                    .help("The difference after the cursor")
                    .accessibilityLabel("The next difference")
                Button(action: model.stopComparing) { Image(systemName: "xmark") }
                    .help("Stop comparing")
                    .accessibilityLabel("Stop comparing")
            }
        }
        .buttonStyle(.plain)
        .font(.system(size: 11))
        .foregroundStyle(accent)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(theme.surface)
    }

    @ViewBuilder
    private func ready(_ result: ByteComparison) -> some View {
        Text(summary(result))
            .font(.system(size: 11))
            .foregroundStyle(theme.textSecondary)
            .lineLimit(3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
        let stops = result.stops
        if !stops.isEmpty {
            FadedDivider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(stops.prefix(CompareView.shown).enumerated()), id: \.offset) { _, run in
                        line(run, isExtra: run == result.extra)
                    }
                    if stops.count > CompareView.shown {
                        Text("\(stops.count - CompareView.shown) more runs: step to them with the arrows.")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.textSecondary)
                            .padding(10)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func summary(_ result: ByteComparison) -> String {
        if let why = result.stoppedEarly { return why }
        if result.isIdentical { return "The two files are the same, byte for byte (\(FieldText.bytes(result.lengthA)))." }
        var words: [String] = []
        if result.differing > 0 {
            words.append("\(FieldText.bytes(result.differing)) differ, in \(result.runs.count.formatted())\(result.runsCapped ? "+" : "") \(result.runs.count == 1 ? "run" : "runs")")
        } else {
            words.append("Every byte both files have is the same")
        }
        if result.lengthA != result.lengthB {
            words.append(result.lengthA > result.lengthB
                         ? "this file is \(FieldText.bytes(result.lengthA - result.lengthB)) longer"
                         : "the other file is \(FieldText.bytes(result.lengthB - result.lengthA)) longer")
        }
        return words.joined(separator: "; ") + "."
    }

    private func line(_ run: Range<Int64>, isExtra: Bool) -> some View {
        let shownLength = min(run.upperBound - run.lowerBound, 8)
        let mine = isExtra ? [] : model.inspectedRange(run.lowerBound..<(run.lowerBound + shownLength))
        let theirs = isExtra ? [] : model.comparedBytes(run.lowerBound..<(run.lowerBound + shownLength))
        let more = run.upperBound - run.lowerBound > shownLength ? " …" : ""
        return Button {
            model.showDifference(run)
        } label: {
            HStack(spacing: 8) {
                Text("0x" + String(run.lowerBound, radix: 16, uppercase: true))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(theme.textSecondary.opacity(0.8))
                    .frame(width: 84, alignment: .leading)
                if isExtra {
                    Text("Only in the longer file: \(FieldText.bytes(run.upperBound - run.lowerBound))")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textPrimary)
                } else {
                    Text(hex(mine) + more)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                    Text("→")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textSecondary)
                    Text(hex(theirs) + more)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color(hex: 0xFF453A))
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                Text(FieldText.bytes(run.upperBound - run.lowerBound))
                    .font(.system(size: 10))
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func hex(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
    }
}

/// The Bookmarks outlook: the runs of bytes marked in this file, each named and coloured, and coloured so in the dump.
struct BookmarksView: View {
    @ObservedObject var model: BytesViewerModel
    let theme: Theme
    let accent: Color
    @State private var editing: UUID?
    @State private var draft = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button("Bookmark the Selection", action: model.addBookmark)
                    .disabled(model.selection == nil)
                Spacer(minLength: 0)
                Button(action: model.previousBookmark) { Image(systemName: "chevron.up") }
                    .disabled(model.bookmarks.isEmpty)
                    .help("The bookmark before the cursor")
                    .accessibilityLabel("The previous bookmark")
                Button(action: model.nextBookmark) { Image(systemName: "chevron.down") }
                    .disabled(model.bookmarks.isEmpty)
                    .help("The bookmark after the cursor")
                    .accessibilityLabel("The next bookmark")
            }
            .buttonStyle(.plain)
            .font(.system(size: 11))
            .foregroundStyle(accent)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(theme.surface)
            FadedDivider()
            if model.bookmarks.isEmpty {
                BytesListNotice(text: "No bookmarks in this file. Select some bytes and bookmark them, here or with the bookmark at the foot of the panel. They are kept with the file's path, by offset.", theme: theme)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(ByteBookmarks.sorted(model.bookmarks)) { mark in
                            line(mark)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .background(theme.background)
    }

    private func line(_ mark: ByteBookmark) -> some View {
        let color = Color(hex: ByteBookmarks.palette[mark.color % ByteBookmarks.palette.count])
        let beyond = mark.offset >= model.length
        return HStack(spacing: 8) {
            Menu {
                ForEach(ByteBookmarks.palette.indices, id: \.self) { index in
                    Button(ByteBookmarks.paletteNames[index]) { model.recolorBookmark(mark.id, to: index) }
                }
            } label: {
                Circle().fill(color).frame(width: 10, height: 10)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("The bookmark's colour")
            if editing == mark.id {
                TextField("Name", text: $draft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .onSubmit {
                        model.renameBookmark(mark.id, to: draft)
                        editing = nil
                    }
                    .onExitCommand { editing = nil }
            } else {
                Button {
                    model.showBookmark(mark)
                } label: {
                    HStack(spacing: 6) {
                        Text(mark.name)
                            .font(.system(size: 12))
                            .foregroundStyle(beyond ? theme.textSecondary : theme.textPrimary)
                            .lineLimit(1)
                        Spacer(minLength: 6)
                        Text("0x" + String(mark.offset, radix: 16, uppercase: true) + " · " + FieldText.bytes(mark.length))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(theme.textSecondary.opacity(0.8))
                            .fixedSize()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(beyond)
                .help(beyond ? "Past the end of the file as it is now" : "Select these bytes")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 3)
        .contextMenu {
            Button("Rename…") {
                draft = mark.name
                editing = mark.id
            }
            Button("Delete") { model.removeBookmark(mark.id) }
        }
    }
}

/// A line in the middle of a list that has nothing to list yet, or nothing at all.
struct BytesListNotice: View {
    let text: String
    let theme: Theme

    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(theme.textSecondary)
            .multilineTextAlignment(.center)
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct BytesListProgress: View {
    let fraction: Double
    let text: String
    let theme: Theme

    var body: some View {
        VStack(spacing: 8) {
            ProgressView(value: min(max(fraction, 0), 1))
                .progressViewStyle(.linear)
                .frame(maxWidth: 220)
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
