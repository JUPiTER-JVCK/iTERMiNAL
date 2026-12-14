import CryptoKit
import SwiftUI

enum StudioSection: String, CaseIterable {
    case reference = "Reference", build = "Build", explain = "Explain", validate = "Validate"
    case learn = "Learn", history = "History", saved = "Saved"
}

enum StudioDepth: String, CaseIterable {
    case guided = "Guided", concise = "Concise", detailed = "Detailed"
}

enum StudioEditorFocus: Equatable {
    case search, command, argument(String)
}

/// How much detail explanations show. It sits with what it changes: the
/// Blueprint's title, and the command line above the Build form.
struct StudioDepthPicker: View {
    @AppStorage("studio.explanationDepth") private var depth = StudioDepth.guided

    var body: some View {
        Picker("Explanation depth", selection: $depth) {
            ForEach(StudioDepth.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .labelsHidden()
        .controlSize(.small)
        .fixedSize()
        .help("Choose how much detail explanations show")
    }
}

extension EnvironmentValues {
    @Entry var studioDepth = StudioDepth.guided
}

struct StudioSavedExample: Codable, Identifiable {
    let id: String
    var collection = ""
    var note = ""

    init(example: CommandCenterExample) {
        id = Self.key(example)
    }

    private static func key(_ example: CommandCenterExample) -> String {
        // Independent of list order and editable headings. The command template is the reference.
        SHA256.hash(data: Data(example.command.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    var example: CommandCenterExample? { Self.references[id] }

    static func read(_ data: Data) -> [Self] {
        (try? JSONDecoder().decode([Self].self, from: data)) ?? []
    }

    static func write(_ items: [Self]) -> Data? {
        try? JSONEncoder().encode(items)
    }

    private static let references: [String: CommandCenterExample] = {
        var result: [String: CommandCenterExample] = [:]
        for program in CommandCenterCurated.library.programs {
            for example in program.examples {
                let id = key(example)
                if result[id] == nil { result[id] = example }
            }
        }
        return result
    }()
}

struct StudioFavoriteButton: View {
    @Binding var data: Data
    let example: CommandCenterExample
    let theme: Theme

    var body: some View {
        let item = StudioSavedExample(example: example)
        let items = StudioSavedExample.read(data)
        let saved = items.contains { $0.id == item.id }
        Button {
            var updated = StudioSavedExample.read(data)
            if !updated.contains(where: { $0.id == item.id }) { updated.append(item) }
            if let encoded = StudioSavedExample.write(updated) { data = encoded }
        } label: {
            Image(systemName: saved ? "star.fill" : "star")
                .foregroundStyle(theme.textPrimary)
        }
        .disabled(saved)
        .accessibilityLabel(saved ? "Favorited" : "Add to Favorites")
        .help(saved ? "Edit this favorite in Saved" : "Add to Favorites")
    }
}

struct StudioFavorites: View {
    @Binding var data: Data
    let theme: Theme
    let build: (CommandCenterExample) -> Void
    @State private var collection: String?
    @State private var editing: StudioSavedExample?

    var body: some View {
        let items = StudioSavedExample.read(data)
        let collections = Set(items.map(\.collection).filter { !$0.isEmpty }).sorted()
        VStack(alignment: .leading, spacing: 8) {
            Picker("Collection", selection: $collection) {
                Text("All Favorites").tag(nil as String?)
                ForEach(collections, id: \.self) { Text($0).tag(Optional($0)) }
            }
            .onChange(of: collections) { _, updated in
                if let collection, !updated.contains(collection) { self.collection = nil }
            }
            if items.isEmpty {
                Text("Star an example in Reference to save it here.")
                    .foregroundStyle(theme.textSecondary)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(items.filter { collection == nil || $0.collection == collection }) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(item.example?.description ?? "Reference example unavailable").font(.headline)
                            if let example = item.example {
                                Text(example.command).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                            }
                            if !item.note.isEmpty { Text(item.note).textSelection(.enabled) }
                            HStack {
                                if let example = item.example { Button("Build") { build(example) } }
                                Button("Edit") { editing = item }
                            }
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(theme.surface, in: RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        }
        .padding(12)
        .foregroundStyle(theme.textPrimary)
        .sheet(item: $editing) { item in
            StudioFavoriteEditor(item: item) { replacement in
                var latest = StudioSavedExample.read(data)
                guard let index = latest.firstIndex(where: { $0.id == item.id }) else { return }
                if let replacement { latest[index] = replacement }
                else { latest.remove(at: index) }
                if let encoded = StudioSavedExample.write(latest) { data = encoded }
                editing = nil
            } cancel: { editing = nil }
        }
    }
}

private struct StudioFavoriteEditor: View {
    @State var item: StudioSavedExample
    let save: (StudioSavedExample?) -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(item.example?.description ?? "Edit favorite").font(.headline)
            TextField("Collection", text: $item.collection, prompt: Text("Enter a new or existing collection name"))
            Text("Notes")
            TextEditor(text: $item.note).frame(minHeight: 80)
            HStack {
                Button("Remove Favorite", role: .destructive) { save(nil) }
                Spacer()
                Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
                Button("Save") {
                    item.collection = item.collection.trimmingCharacters(in: .whitespacesAndNewlines)
                    save(item)
                }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 400)
    }
}
