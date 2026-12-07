import SwiftUI

/// The Files outlook: the files found inside the open one — a picture in a document, an archive
/// appended to an image, a program inside a firmware dump — each with where it starts and how
/// long it is. Click one and its bytes are selected in the dump below; save it, or open it here
/// on its own.
///
/// What is found, and how long each is, is `EmbeddedFileScanner`'s, worked out and checked away
/// from the view; what is here is listing it.
struct EmbeddedFilesView: View {
    @ObservedObject var model: BytesViewerModel
    let theme: Theme
    let accent: Color
    @State private var chosen: Int?

    var body: some View {
        VStack(spacing: 0) {
            switch model.embedded {
            case .idle:
                notice("Looking for files inside this one…")
            case .scanning(let fraction):
                progress(fraction)
            case .ready(let scan):
                ready(scan)
            }
        }
        .background(theme.background)
        .onChange(of: model.fileURL) { _, _ in chosen = nil }
    }

    // MARK: Waiting

    private func notice(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(theme.textSecondary)
            .multilineTextAlignment(.center)
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func progress(_ fraction: Double) -> some View {
        VStack(spacing: 8) {
            ProgressView(value: min(max(fraction, 0), 1))
                .progressViewStyle(.linear)
                .frame(maxWidth: 220)
            Text("Looking for files inside this one…")
                .font(.system(size: 11))
                .foregroundStyle(theme.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Found

    @ViewBuilder
    private func ready(_ scan: EmbeddedScan) -> some View {
        summary(scan)
        FadedDivider()
        if scan.files.isEmpty {
            notice("No files were found inside this one. Only formats with a signature at their start, and a length that can be read from them, are looked for.")
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(scan.files.enumerated()), id: \.offset) { index, file in
                        line(index, file, depth: depth(of: index, in: scan.files))
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func summary(_ scan: EmbeddedScan) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(headline(scan))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(2)
            if let after = scan.afterEnd {
                Button {
                    model.selectRange(offset: after.lowerBound, length: after.upperBound - after.lowerBound)
                } label: {
                    Text("The file's own format ends at \(hex(after.lowerBound)): \(FieldText.bytes(after.upperBound - after.lowerBound)) follow it. Select them")
                        .font(.system(size: 11))
                        .foregroundStyle(accent)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                .buttonStyle(.plain)
            }
            if let why = scan.stoppedEarly {
                Text(why)
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(theme.surface)
    }

    private func headline(_ scan: EmbeddedScan) -> String {
        let inside = scan.files.filter { $0.offset > 0 || $0.length < model.length }.count
        switch scan.files.count {
        case 0: return "Nothing found"
        case 1 where inside == 0: return "Nothing inside: only the file itself, \(scan.files[0].name)"
        case 1: return "1 file found"
        default: return "\(scan.files.count) files found"
        }
    }

    /// How many finds this one lies inside.
    private func depth(of index: Int, in files: [EmbeddedFile]) -> Int {
        var depth = 0
        var at = files[index].parent
        while let parent = at, depth < 32 {
            depth += 1
            at = files[parent].parent
        }
        return depth
    }

    private func line(_ index: Int, _ file: EmbeddedFile, depth: Int) -> some View {
        let isChosen = chosen == index
        let export = FieldExport(
            suggestedName: "at-\(String(file.offset, radix: 16, uppercase: true)).\(FieldExport.fileExtension(forFormat: file.id))",
            what: "File",
            content: .range(file.offset..<file.end)
        )
        return HStack(spacing: 0) {
            Color.clear.frame(width: CGFloat(depth) * 14 + 8, height: 1)
            Button {
                chosen = index
                model.selectRange(offset: file.offset, length: file.length)
            } label: {
                HStack(spacing: 6) {
                    Text(file.name)
                        .font(.system(size: 12))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                        .layoutPriority(1)
                    if !file.detail.isEmpty {
                        Text(file.detail)
                            .font(.system(size: 11))
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    Spacer(minLength: 8)
                    Text("\(hex(file.offset)) · \(FieldText.bytes(file.length))")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(theme.textSecondary.opacity(0.8))
                        .lineLimit(1)
                        .fixedSize()
                }
                .padding(.vertical, 3)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if isChosen {
                HStack(spacing: 10) {
                    Button("Save As…") { model.export(export, to: .saveAs) }
                        .help("Write this file's bytes to a file of their own")
                    Button("Open in #HEX") { model.export(export, to: .openHere) }
                        .help("Open this file's bytes in this panel, in place of the file it was found in")
                }
                .buttonStyle(.plain)
                .font(.system(size: 11))
                .foregroundStyle(accent)
                .disabled(model.isExporting)
                .padding(.leading, 10)
            }
        }
        .padding(.trailing, 8)
        .background(isChosen ? accent.opacity(0.22) : Color.clear)
        .contextMenu {
            Button("Save As…") { model.export(export, to: .saveAs) }
            Button("Open in #HEX") { model.export(export, to: .openHere) }
        }
    }

    private func hex(_ value: Int64) -> String {
        "0x" + String(value, radix: 16, uppercase: true)
    }
}
