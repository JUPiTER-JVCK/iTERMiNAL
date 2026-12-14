import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// A Postman export, read and waiting for the person to say where it goes.
/// Nothing is written until they press Import in the sheet.
enum HTTPPostmanImport: Identifiable {
    case collection(PostmanImport.Collection, source: String)
    case environment(PostmanImport.Environment, source: String)

    var id: String {
        switch self {
        case .collection(let collection, let source): return "c:\(source):\(collection.name)"
        case .environment(let environment, let source): return "e:\(source):\(environment.name)"
        }
    }

    /// Asks for a Postman export and reads it. Nil when the person cancels; an
    /// export that can't be read is said so in an alert, and is nil too.
    static func choose() -> HTTPPostmanImport? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.json]
        panel.prompt = "Import"
        panel.message = "Choose a Postman collection (v2.1) or environment, exported as JSON. Nothing is sent, and nothing is written until you say where it goes."
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        let source = url.lastPathComponent
        guard let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size <= PostmanImport.maxBytes,
              let data = try? Data(contentsOf: url) else {
            fail("“\(source)” couldn't be read, or is over \(PostmanImport.maxBytes / 1_000_000) MB.")
            return nil
        }
        switch PostmanImport.kind(of: data) {
        case .collection?:
            switch PostmanImport.collection(from: data) {
            case .success(let collection): return .collection(collection, source: source)
            case .failure(let problem): fail(problem.message)
            }
        case .environment?:
            switch PostmanImport.environment(from: data) {
            case .success(let environment): return .environment(environment, source: source)
            case .failure(let problem): fail(problem.message)
            }
        case nil:
            fail("“\(source)” isn't a Postman collection or environment export.")
        }
        return nil
    }

    private static func fail(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "Couldn't import from Postman"
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}

/// Where an imported collection's `.http` file goes, or which collection an
/// imported environment joins — with everything that was not carried over.
struct HTTPPostmanImportSheet: View {
    let pending: HTTPPostmanImport
    /// The collection the pane has open, chosen to begin with.
    var preferredCollection: UUID?
    @ObservedObject private var collections = HTTPCollections.shared
    @Environment(\.dismiss) private var dismiss
    @State private var collectionID = HTTPCollections.defaultID
    @State private var fileName = ""
    @State private var environmentName = ""
    @State private var hosts = ""
    @State private var problem: String?

    private var collection: HTTPCollections.Collection? { collections.collection(collectionID) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch pending {
            case .collection(let imported, let source):
                collectionForm(imported, source: source)
            case .environment(let imported, let source):
                environmentForm(imported, source: source)
            }
            if let problem {
                Text(problem).font(.caption).foregroundStyle(Color.ink(.danger))
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Import", action: perform)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canImport)
            }
        }
        .padding(20)
        .frame(width: 520)
        .onAppear {
            if let preferredCollection, collections.collection(preferredCollection) != nil { collectionID = preferredCollection }
            switch pending {
            case .collection(let imported, _):
                fileName = HTTPPostmanImportSheet.fileStem(imported.name)
            case .environment(let imported, _):
                environmentName = imported.suggestedName
                hosts = imported.hosts.joined(separator: ", ")
            }
        }
    }

    // MARK: Collection

    @ViewBuilder
    private func collectionForm(_ imported: PostmanImport.Collection, source: String) -> some View {
        Text("Import Postman Collection").font(.headline)
        Text("“\(imported.name)” from \(source): \(imported.requestCount) request\(imported.requestCount == 1 ? "" : "s"), written as one .http file.")
            .font(.system(size: 12))
            .fixedSize(horizontal: false, vertical: true)
        Form {
            Picker("Collection", selection: $collectionID) {
                ForEach(collections.collections) { collection in
                    Text(collection.name).tag(collection.id)
                }
            }
            TextField("File", text: $fileName, prompt: Text("requests"))
            if let target = collectionTarget {
                LabeledContent("Writes", value: target.lastPathComponent)
            }
        }
        .formStyle(.grouped)
        notesList(imported.notes)
        Text("Requests are written as they are in Postman, {{variables}} and all. Folders become part of each request's name. Nothing is sent.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// A new file in the chosen collection: never one that is there already.
    private var collectionTarget: URL? {
        guard let collection else { return nil }
        return collections.newFileURL(in: collection, named: fileName)
    }

    /// The collection's name as a file name: no `/`, no leading dot.
    static func fileStem(_ name: String) -> String {
        let cleaned = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ".")))
        return cleaned.isEmpty ? "postman" : String(cleaned.prefix(80))
    }

    // MARK: Environment

    @ViewBuilder
    private func environmentForm(_ imported: PostmanImport.Environment, source: String) -> some View {
        let secrets = imported.variables.filter(\.isSecret)
        Text("Import Postman Environment").font(.headline)
        Text("“\(imported.name)” from \(source): \(imported.variables.count) value\(imported.variables.count == 1 ? "" : "s"), \(secrets.count) of them secret.")
            .font(.system(size: 12))
            .fixedSize(horizontal: false, vertical: true)
        Form {
            Picker("Collection", selection: $collectionID) {
                ForEach(collections.collections) { collection in
                    Text(collection.name).tag(collection.id)
                }
            }
            TextField("Environment", text: $environmentName, prompt: Text("staging"))
            if let collection, collections.environmentNames(collection).contains(environmentName) {
                Text("\(collection.name) already has \(environmentName). Values with the same names are replaced; the others stay.")
                    .font(.caption).foregroundStyle(Color.ink(.caution))
            }
            if !secrets.isEmpty {
                TextField("Secrets sent only to", text: $hosts, prompt: Text("api.example.com"))
                    .font(.system(size: 12, design: .monospaced))
            }
        }
        .formStyle(.grouped)
        ScrollView {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(imported.variables, id: \.name) { variable in
                    HStack(spacing: 6) {
                        Image(systemName: variable.isSecret ? "lock.fill" : "circle.fill")
                            .font(.system(size: variable.isSecret ? 10 : 4))
                            .foregroundStyle(.secondary)
                            .frame(width: 12)
                        Text(variable.name).font(.system(size: 12, design: .monospaced))
                        Spacer()
                        Text(variable.isSecret ? "Keychain" : "http-client.env.json")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .frame(maxHeight: 140)
        notesList(imported.notes)
        Text("Values go into http-client.env.json in the collection's folder. A secret's value goes to the Keychain instead, with its name in the file and an empty value, and it is sent only to the hosts listed above.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Shared

    @ViewBuilder
    private func notesList(_ notes: [String]) -> some View {
        if !notes.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text("Not carried over, or changed").font(.system(size: 11, weight: .semibold))
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(notes, id: \.self) { note in
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text("•")
                                Text(note).fixedSize(horizontal: false, vertical: true)
                            }
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 150)
            }
        }
    }

    private var canImport: Bool {
        switch pending {
        case .collection: return collectionTarget != nil
        case .environment: return collection != nil && HTTPEnvironmentFile.isUsableName(environmentName)
        }
    }

    private func perform() {
        switch pending {
        case .collection(let imported, _):
            guard let target = collectionTarget else { return }
            do {
                try collections.write(HTTPFile(text: imported.text), to: target)
                dismiss()
            } catch {
                problem = "Couldn't write \(target.lastPathComponent): \(error.localizedDescription)"
            }
        case .environment(let imported, _):
            let list = hosts.split(whereSeparator: { $0 == "," || $0 == " " }).map(String.init)
            do {
                if let current = collections.collection(collectionID) {
                    try collections.addEnvironment(environmentName, in: current)
                }
                for variable in imported.variables {
                    // Read the collection again for each value: `set` writes the
                    // file from the collection it is given, so a stale one would
                    // lose the values written before it.
                    guard let current = collections.collection(collectionID) else { return }
                    try collections.set(variable.name, value: variable.value, secret: variable.isSecret ? list : nil, environment: environmentName, in: current)
                }
                dismiss()
            } catch {
                problem = "Couldn't write the environment file: \(error.localizedDescription)"
            }
        }
    }
}
