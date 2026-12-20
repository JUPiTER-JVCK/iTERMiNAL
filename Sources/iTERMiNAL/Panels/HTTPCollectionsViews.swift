import SwiftUI
import AppKit

/// The Requests library: Collections of saved requests, the Request History
/// of this pane, and Browser Visits. One list at a time.
struct HTTPSidebarView: View {
    @ObservedObject var model: HTTPClientModel
    /// Shared by every pane, and kept across launches. Written only when a
    /// section is chosen; an unknown value is shown as a safe one, not rewritten.
    @AppStorage("httpSidebarContent") private var content = "history"

    private var section: Binding<HTTPLibrarySection> {
        Binding(get: { HTTPLibrarySection(stored: content) }, set: { content = $0.rawValue })
    }

    var body: some View {
        VStack(spacing: 0) {
            PanelChoice(title: "Library section", options: HTTPLibrarySection.allCases.map {
                PanelChoiceOption(value: $0, label: $0.title, short: $0.short)
            }, selection: section)
            .padding(PanelMetrics.compact)
            FadedDivider()
            switch section.wrappedValue {
            case .collections: HTTPCollectionsListView(model: model)
            case .history: HTTPHistoryListView(model: model)
            case .cache: HTTPCacheListView(model: model)
            }
        }
    }
}

/// Collections, their `.http` files, and the requests in each. A click selects;
/// Load, Return or a double-click puts the request in the builder. Nothing is
/// ever sent from here.
struct HTTPCollectionsListView: View {
    @ObservedObject var model: HTTPClientModel
    @ObservedObject private var library: HTTPLibraryState
    @ObservedObject private var collections = HTTPCollections.shared
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @FocusState private var listFocused: Bool
    @State private var deleting: (request: HTTPFile.Request, index: Int, file: URL)?
    @State private var postmanImport: HTTPPostmanImport?

    init(model: HTTPClientModel) {
        self.model = model
        library = model.library
    }

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
                TextField("Filter requests", text: $library.requestQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
            }
            .padding(.horizontal, PanelMetrics.inset)
            .padding(.vertical, 6)
            FadedDivider()
            ScrollViewReader { reader in ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(collections.collections) { collection in
                        collectionRows(collection, theme: theme)
                    }
                }
                .padding(.vertical, 6)
            }
            .focusable()
            .focused($listFocused)
            .focusEffectDisabled()
            .onKeyPress(.upArrow) { moveSelection(-1, in: reader) }
            .onKeyPress(.downArrow) { moveSelection(1, in: reader) }
            .onKeyPress(keys: [.return]) { press in
                // ⌘Return is Send (A53); only a plain Return loads the row.
                guard !press.modifiers.contains(.command) else { return .ignored }
                guard let key = chosen?.key else { return .ignored }
                DispatchQueue.main.async {
                    guard library.request == key else { return }
                    _ = loadSelected()
                }
                return .handled
            }
            }
            FadedDivider()
            HStack {
                Button("Load") { _ = loadSelected() }
                    .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 8, fontSize: 11))
                    .disabled(chosen == nil)
                    .help("Puts the selected request in the builder. Nothing is sent.")
                Spacer()
            }
            .padding(PanelMetrics.compact)
            FadedDivider()
            HStack(spacing: PanelMetrics.iconGap) {
                Button("Add Folder…", action: addFolder)
                    .help("Use a folder of .http files as a collection. The files stay where they are.")
                Button("Import…") { postmanImport = HTTPPostmanImport.choose() }
                    .help("Import a Postman collection (v2.0 or v2.1) as a .http file, or a Postman environment into a collection's environments. You see what will be written before anything is.")
                Spacer()
                Button {
                    collections.reload()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(PanelIconStyle())
                .focusEffectDisabled()
                .accessibilityLabel("Refresh collections")
                .help("Read the collections again")
            }
            .buttonStyle(PanelActionStyle(height: PanelMetrics.iconTarget, horizontalPadding: 6, fontSize: 11))
            .padding(PanelMetrics.compact)
        }
        .background(theme.background)
        .onAppear { collections.reload() }
        .sheet(item: $postmanImport) { pending in
            HTTPPostmanImportSheet(pending: pending, preferredCollection: model.collectionID)
        }
        .confirmationDialog(
            "Delete “\(deleting?.request.displayName ?? "")”?",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete Request", role: .destructive) {
                if let deleting { model.delete(deleting.request, index: deleting.index, file: deleting.file) }
                deleting = nil
            }
            Button("Cancel", role: .cancel) { deleting = nil }
        } message: {
            Text("This removes the request from \(deleting?.file.lastPathComponent ?? "the file"). Nothing else in the file changes.")
        }
    }

    private typealias RequestKey = HTTPLibraryState.RequestKey

    private struct Row {
        let key: RequestKey
        let request: HTTPFile.Request
        let collection: UUID
    }

    /// The requests on screen, in the order they are drawn.
    private var rows: [Row] {
        collections.collections.flatMap { collection -> [Row] in
            guard !library.collapsed.contains(collection.id.uuidString) else { return [] }
            return collection.files.flatMap { file -> [Row] in
                guard !library.collapsed.contains(file.url.path) else { return [] }
                return (file.content?.requests ?? []).enumerated().filter { matches($0.element) }.map {
                    Row(key: RequestKey(file: file.url, index: $0.offset, name: $0.element.displayName),
                        request: $0.element, collection: collection.id)
                }
            }
        }
    }

    private var chosen: Row? { rows.first { $0.key == library.request } }

    private func moveSelection(_ step: Int, in reader: ScrollViewProxy) -> KeyPress.Result {
        let keys = rows.map(\.key)
        guard !keys.isEmpty else { return .ignored }
        let at = library.request.flatMap { keys.firstIndex(of: $0) }
        library.request = keys[min(max((at ?? (step > 0 ? -1 : keys.count)) + step, 0), keys.count - 1)]
        // Return loads what is chosen, so what is chosen is kept in view.
        if let chosen = library.request { reader.scrollTo(chosen) }
        return .handled
    }

    private func loadSelected() -> Bool {
        guard let chosen else { return false }
        model.askToOpen(chosen.request, index: chosen.key.index, file: chosen.key.file, collection: chosen.collection)
        return true
    }

    private func matches(_ request: HTTPFile.Request) -> Bool {
        let needle = library.requestQuery.trimmingCharacters(in: .whitespaces).lowercased()
        guard !needle.isEmpty else { return true }
        return "\(request.displayName) \(request.method) \(request.url)".lowercased().contains(needle)
    }

    @ViewBuilder
    private func collectionRows(_ collection: HTTPCollections.Collection, theme: Theme) -> some View {
        let isCollapsed = library.collapsed.contains(collection.id.uuidString)
        HStack(spacing: 6) {
            Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                .font(.system(size: 9, weight: .semibold))
                .frame(width: 10)
            Image(systemName: collection.isDefault ? "tray" : "folder")
                .font(.system(size: 11))
            Text(collection.name)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .foregroundStyle(theme.textPrimary)
        .padding(.horizontal, PanelMetrics.inset)
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .onTapGesture { toggle(collection.id.uuidString) }
        .contextMenu {
            Button("Show in Finder") {
                try? FileManager.default.createDirectory(at: collection.folder, withIntermediateDirectories: true)
                NSWorkspace.shared.activateFileViewerSelecting([collection.folder])
            }
            if !collection.isDefault {
                Button("Remove from List") { collections.remove(collection.id) }
            }
        }
        .help(collection.folder.path)

        if !isCollapsed {
            if let problem = collection.problem {
                Text(problem)
                    .font(.system(size: 11))
                    .foregroundStyle(Color.ink(.danger))
                    .padding(.leading, 30)
            } else if collection.files.isEmpty {
                Text(collection.isDefault ? "Requests you save land here." : "No .http files in this folder.")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.textSecondary)
                    .padding(.leading, 30)
                    .padding(.vertical, 2)
            }
            ForEach(collection.files) { file in
                fileRows(file, collection: collection, theme: theme)
            }
        }
    }

    @ViewBuilder
    private func fileRows(_ file: HTTPCollections.File, collection: HTTPCollections.Collection, theme: Theme) -> some View {
        let key = file.url.path
        let isCollapsed = library.collapsed.contains(key)
        let requests = (file.content?.requests ?? []).enumerated().filter { matches($0.element) }
        if library.requestQuery.isEmpty || !requests.isEmpty {
            HStack(spacing: 6) {
                Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .frame(width: 10)
                Image(systemName: "doc.text")
                    .font(.system(size: 11))
                Text(file.title)
                    .font(.system(size: 12))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(theme.textPrimary)
            .padding(.leading, 22)
            .padding(.trailing, 10)
            .padding(.vertical, 2)
            .contentShape(Rectangle())
            .onTapGesture { toggle(key) }
            .contextMenu {
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file.url]) }
            }
            if let problem = file.problem {
                Text(problem)
                    .font(.system(size: 11))
                    .foregroundStyle(Color.ink(.danger))
                    .padding(.leading, 52)
            }
            if !isCollapsed {
                ForEach(requests, id: \.offset) { pair in
                    requestRow(pair.element, index: pair.offset, file: file.url, collection: collection, theme: theme)
                }
            }
        }
    }

    private func requestRow(
        _ request: HTTPFile.Request,
        index: Int,
        file: URL,
        collection: HTTPCollections.Collection,
        theme: Theme
    ) -> some View {
        let isOpen = model.opened?.file == file && model.opened?.index == index
        let key = RequestKey(file: file, index: index, name: request.displayName)
        let isSelected = library.request == key
        return HStack(spacing: 6) {
            HTTPMethodLabel(method: request.method, color: HTTPCollectionsListView.methodColor(request.method))
            Text(request.displayName)
                .font(.system(size: 12))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.leading, 40)
        .padding(.trailing, 10)
        .padding(.vertical, 3)
        .background(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(isSelected ? theme.surface : isOpen ? theme.surfaceHover : Color.clear)
                .padding(.horizontal, 4)
        )
        .overlay(alignment: .leading) {
            if isSelected {
                Capsule().fill(theme.textPrimary).frame(width: 2, height: 12).padding(.leading, 7)
            }
        }
        .id(key)
        .contentShape(Rectangle())
        .gesture(TapGesture(count: 2).onEnded { model.askToOpen(request, index: index, file: file, collection: collection.id) })
        .simultaneousGesture(TapGesture().onEnded {
            library.request = key
            listFocused = true
        })
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { model.askToOpen(request, index: index, file: file, collection: collection.id) }
        .contextMenu {
            Button("Load") { model.askToOpen(request, index: index, file: file, collection: collection.id) }
            Button("Delete…", role: .destructive) { deleting = (request, index, file) }
        }
        .help(request.url)
    }

    static func methodColor(_ method: String) -> Color {
        switch method {
        case "GET": return .ink(.good)
        case "POST": return .ink(.caution)
        case "PUT", "PATCH": return .ink(.redirect)
        case "DELETE": return .ink(.danger)
        default: return .secondary
        }
    }

    private func toggle(_ key: String) {
        if library.collapsed.contains(key) { library.collapsed.remove(key) } else { library.collapsed.insert(key) }
    }

    private func addFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Use as Collection"
        panel.message = "Choose a folder of .http files. They stay where they are; the app reads them and writes the requests you save."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        HTTPCollections.shared.add(folder: url)
    }
}

/// The toolbar's environment menu, for the pane's collection.
struct HTTPEnvironmentMenu: View {
    @ObservedObject var model: HTTPClientModel
    @ObservedObject private var collections = HTTPCollections.shared
    @Binding var editingEnvironments: Bool

    var body: some View {
        if let collection = collections.collection(model.collectionID) {
            let chosen = collections.environment(for: collection.id)
            Menu {
                Section(collection.name) {
                    Button {
                        collections.choose(environment: nil, for: collection.id)
                    } label: {
                        if chosen == nil { Label("No Environment", systemImage: "checkmark") } else { Text("No Environment") }
                    }
                    ForEach(collections.environmentNames(collection), id: \.self) { name in
                        Button {
                            collections.choose(environment: name, for: collection.id)
                        } label: {
                            if chosen == name { Label(name, systemImage: "checkmark") } else { Text(name) }
                        }
                    }
                }
                Divider()
                Button("Edit Environments…") { editingEnvironments = true }
            } label: {
                Text(chosen ?? "No env")
                    .font(.system(size: 11, weight: .medium))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("The environment {{variables}} are filled in from, for \(collection.name)")
        }
    }
}

/// Where a request is saved: a collection, a file in it or a new one, and a name.
struct HTTPSaveToCollectionSheet: View {
    @ObservedObject var model: HTTPClientModel
    @ObservedObject private var collections = HTTPCollections.shared
    @Environment(\.dismiss) private var dismiss
    @State private var collectionID = HTTPCollections.defaultID
    /// A file's path, or "" for a new file.
    @State private var filePath = ""
    @State private var newFileName = "requests"
    @State private var name = ""

    private var collection: HTTPCollections.Collection? { collections.collection(collectionID) }

    private var target: URL? {
        guard let collection else { return nil }
        if !filePath.isEmpty { return URL(fileURLWithPath: filePath) }
        return collections.newFileURL(in: collection, named: newFileName)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Save to Collection").font(.headline)
            Form {
                TextField("Name", text: $name, prompt: Text("List users"))
                Picker("Collection", selection: $collectionID) {
                    ForEach(collections.collections) { collection in
                        Text(collection.name).tag(collection.id)
                    }
                }
                Picker("File", selection: $filePath) {
                    Text("New file…").tag("")
                    ForEach(collection?.files ?? []) { file in
                        Text(file.title).tag(file.url.path)
                    }
                }
                if filePath.isEmpty {
                    TextField("New file", text: $newFileName, prompt: Text("requests"))
                }
            }
            .formStyle(.grouped)
            Text("The request is added at the end of the file, as typed. {{variables}} are kept as they are; a secret's value is never written to a file.")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    if let target { model.save(as: name, into: target) }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(target == nil)
            }
        }
        .padding(20)
        .frame(width: 460)
        .onAppear {
            name = model.opened?.name ?? ""
            if let id = model.collectionID, collections.collection(id) != nil { collectionID = id }
        }
        .onChange(of: collectionID) { filePath = "" }
    }
}

/// A collection's environments: values in `http-client.env.json`, and secrets
/// in the Keychain with the hosts each may go to.
struct HTTPEnvironmentEditorSheet: View {
    let collectionID: UUID
    @ObservedObject private var collections = HTTPCollections.shared
    @Environment(\.dismiss) private var dismiss
    @State private var environment = ""
    @State private var newEnvironment = ""
    @State private var problem: String?
    /// The row being added at the bottom.
    @State private var newName = ""
    @State private var newValue = ""
    @State private var newSecret = false
    @State private var newHosts = ""

    private var collection: HTTPCollections.Collection? { collections.collection(collectionID) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Environments — \(collection?.name ?? "")").font(.headline)
            if let collection {
                let names = collections.environmentNames(collection)
                HStack {
                    Picker("Environment", selection: $environment) {
                        ForEach(names, id: \.self) { Text($0).tag($0) }
                    }
                    .disabled(names.isEmpty)
                    TextField("New environment", text: $newEnvironment, prompt: Text("staging"))
                        .frame(width: 140)
                    Button("Add") {
                        perform { try collections.addEnvironment(newEnvironment, in: collection) }
                        environment = newEnvironment
                        newEnvironment = ""
                    }
                    .disabled(!HTTPEnvironmentFile.isUsableName(newEnvironment) || names.contains(newEnvironment))
                }
                if !environment.isEmpty {
                    variables(collection)
                    newRow(collection)
                } else {
                    Text("No environments yet. Add one, such as dev or prod.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if let problem {
                Text(problem).font(.caption).foregroundStyle(Color.ink(.danger))
            }
            Text("Values are written to http-client.env.json in the collection's folder. A secret's value goes to the Keychain instead, its name goes in the file with an empty value, and it is sent only to the hosts listed for it.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 560)
        .onAppear {
            if let collection {
                environment = collections.environment(for: collection.id) ?? collections.environmentNames(collection).first ?? ""
            }
        }
    }

    private func perform(_ work: () throws -> Void) {
        do {
            try work()
            problem = nil
        } catch {
            problem = "Couldn't write the environment file: \(error.localizedDescription)"
        }
    }

    @ViewBuilder
    private func variables(_ collection: HTTPCollections.Collection) -> some View {
        let own = collection.environments?.own(environment) ?? []
        let privateNames = (collection.privateEnvironments?.own(environment) ?? []).map(\.name)
        let shared = (collection.environments?.own(HTTPEnvironmentFile.sharedName) ?? []).map(\.name)
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(own, id: \.name) { row in
                    VariableRow(
                        collection: collection,
                        environment: environment,
                        name: row.name,
                        onProblem: { problem = $0 }
                    )
                }
                ForEach(privateNames.filter { name in !own.contains { $0.name == name } }, id: \.self) { name in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(name).font(.system(size: 12, design: .monospaced))
                            Text("from http-client.private.env.json, treated as a secret")
                                .font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            Button("Move to Keychain") {
                                let value = collection.privateEnvironments?.values(for: environment)[name] ?? ""
                                let hosts = collections.secretHosts(collection.id, environment, name) ?? []
                                perform { try collections.set(name, value: value, secret: hosts, environment: environment, in: collection) }
                            }
                            .help("Keeps the value in the Keychain. Take it out of the private file yourself afterwards; the app never writes that file.")
                        }
                        HostsField(collection: collection, environment: environment, name: name)
                    }
                }
                if !shared.isEmpty {
                    Text("Also in every environment ($shared): " + shared.joined(separator: ", "))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxHeight: 280)
    }

    private func newRow(_ collection: HTTPCollections.Collection) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                TextField("name", text: $newName)
                    .font(.system(size: 12, design: .monospaced))
                    .frame(width: 130)
                if newSecret {
                    SecureField("value", text: $newValue)
                } else {
                    TextField("value", text: $newValue)
                }
                Toggle("Secret", isOn: $newSecret)
                Button("Add") {
                    let hosts = newSecret ? newHosts.split(whereSeparator: { $0 == "," || $0 == " " }).map(String.init) : nil
                    perform { try collections.set(newName, value: newValue, secret: hosts, environment: environment, in: collection) }
                    newName = ""
                    newValue = ""
                    newHosts = ""
                }
                .disabled(!HTTPEnvironmentFile.isUsableName(newName))
            }
            if newSecret {
                TextField("Sent only to (hosts, comma separated)", text: $newHosts, prompt: Text("api.example.com"))
                    .font(.system(size: 12, design: .monospaced))
            }
        }
    }
}

/// One variable of an environment: its value (a secret's from the Keychain,
/// shown hidden), whether it is secret, and a secret's hosts.
private struct VariableRow: View {
    let collection: HTTPCollections.Collection
    let environment: String
    let name: String
    let onProblem: (String?) -> Void
    @ObservedObject private var collections = HTTPCollections.shared
    @State private var value = ""
    @State private var hosts = ""
    @State private var reveal = false

    private var isSecret: Bool { collections.secretHosts(collection.id, environment, name) != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(name)
                    .font(.system(size: 12, design: .monospaced))
                    .frame(width: 130, alignment: .leading)
                if isSecret && !reveal {
                    SecureField("value", text: $value)
                        .onSubmit(save)
                } else {
                    TextField("value", text: $value)
                        .onSubmit(save)
                }
                if isSecret {
                    Button(reveal ? "Hide" : "Show") { reveal.toggle() }
                }
                Toggle("Secret", isOn: Binding(get: { isSecret }, set: { secret in
                    hosts = secret ? defaultHost : ""
                    store(secret: secret)
                }))
                Button(role: .destructive) {
                    do { try collections.remove(name, environment: environment, in: collection); onProblem(nil) } catch {
                        onProblem("Couldn't write the environment file: \(error.localizedDescription)")
                    }
                } label: { Image(systemName: "trash") }
                .buttonStyle(.plain)
            }
            if isSecret {
                HStack {
                    Text("Sent only to")
                        .font(.caption).foregroundStyle(.secondary)
                        .frame(width: 130, alignment: .leading)
                    TextField("api.example.com", text: $hosts)
                        .font(.system(size: 12, design: .monospaced))
                        .onSubmit(save)
                }
            }
        }
        .onAppear(perform: load)
        .onChange(of: environment) { load() }
    }

    /// The host of the environment's own address, if it has one: where a new
    /// secret most likely belongs.
    private var defaultHost: String {
        let values = collection.environments?.values(for: environment) ?? [:]
        for (_, value) in values {
            if let host = URLComponents(string: value)?.host, value.hasPrefix("http") { return host }
        }
        return ""
    }

    private func load() {
        value = collections.value(of: name, environment: environment, in: collection)
        hosts = (collections.secretHosts(collection.id, environment, name) ?? []).joined(separator: ", ")
    }

    private func save() { store(secret: isSecret) }

    private func store(secret: Bool) {
        let list = secret ? hosts.split(whereSeparator: { $0 == "," || $0 == " " }).map(String.init) : nil
        do {
            try collections.set(name, value: value, secret: list, environment: environment, in: collection)
            onProblem(nil)
        } catch {
            onProblem("Couldn't write the environment file: \(error.localizedDescription)")
        }
    }
}

/// A secret's hosts, for a value that came from the private file.
private struct HostsField: View {
    let collection: HTTPCollections.Collection
    let environment: String
    let name: String
    @ObservedObject private var collections = HTTPCollections.shared
    @State private var hosts = ""

    var body: some View {
        HStack {
            Text("Sent only to")
                .font(.caption).foregroundStyle(.secondary)
            TextField("api.example.com", text: $hosts)
                .font(.system(size: 12, design: .monospaced))
                .onSubmit {
                    let list = hosts.split(whereSeparator: { $0 == "," || $0 == " " }).map(String.init)
                    collections.setHosts(list, for: name, environment: environment, in: collection.id)
                }
        }
        .onAppear {
            hosts = (collections.secretHosts(collection.id, environment, name) ?? []).joined(separator: ", ")
        }
    }
}
