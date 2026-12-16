import Foundation

/// The HTTP client's collections: folders of `.http` files the person chose,
/// plus one of the app's own for requests saved before any folder was chosen.
///
/// The folders and their files are the person's own. Nothing here prunes them,
/// redacts them or puts them in a snapshot; a request is written as it was typed.
/// Secrets stay out of the files because of how environments work — a secret's
/// value lives in the Keychain and the file holds only its name — not because
/// anything is taken out of a file afterwards.
///
/// The list of folders, which environment each uses, and which variables are
/// secret (with the hosts each may go to) are kept on this Mac, in user
/// defaults, and not in snapshots: they name paths and hosts of this Mac.
final class HTTPCollections: ObservableObject {
    static let shared = HTTPCollections()

    /// A folder chosen as a collection.
    struct Folder: Codable, Identifiable, Equatable {
        var id: UUID
        var path: String
    }

    struct Collection: Identifiable, Equatable {
        let id: UUID
        let folder: URL
        let name: String
        var files: [File]
        var environments: HTTPEnvironmentFile?
        /// JetBrains' plain-text secrets file, when there is one. Read, never written.
        var privateEnvironments: HTTPEnvironmentFile?
        /// Why the folder could not be read, when it could not.
        var problem: String?
        var isDefault: Bool
    }

    struct File: Identifiable, Equatable {
        var id: String { url.path }
        let url: URL
        /// As shown: the path inside the collection, without `.http`.
        let title: String
        var content: HTTPFile?
        var problem: String?
    }

    /// The app's own collection: saved requests with nowhere else to go.
    static let defaultID = UUID(uuidString: "9B2E7C1A-4F3D-4C8B-A6E5-2D1F0B9C8E71")!

    static var defaultFolder: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("iTERMiNAL", isDirectory: true)
            .appendingPathComponent("HTTPCollections", isDirectory: true)
    }()

    /// A collection is typed by hand; a folder with more than this is a project,
    /// and only its first files are listed.
    static let maxFiles = 200
    static let fileExtensions: Set<String> = ["http", "rest"]

    @Published private(set) var collections: [Collection] = []
    @Published private(set) var folders: [Folder] {
        didSet { persist(folders, key: "httpCollectionFolders") }
    }
    /// The environment each collection sends with, by collection id. None chosen
    /// means none: only the file's own variables and the built-ins.
    @Published private(set) var chosenEnvironment: [UUID: String] {
        didSet { persist(chosenEnvironment, key: "httpCollectionEnvironment") }
    }
    /// Which variables are secret: collection → environment → name → the hosts
    /// it may be sent to.
    @Published private(set) var secrets: [UUID: [String: [String: [String]]]] {
        didSet { persist(secrets, key: "httpSecretVariables") }
    }

    private let defaults = UserDefaults.standard

    private init() {
        folders = Self.load([Folder].self, key: "httpCollectionFolders") ?? []
        chosenEnvironment = Self.load([UUID: String].self, key: "httpCollectionEnvironment") ?? [:]
        secrets = Self.load([UUID: [String: [String: [String]]]].self, key: "httpSecretVariables") ?? [:]
        reload()
    }

    private static func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private func persist<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }

    // MARK: Reading

    /// Reads every collection again: its files and its environments.
    func reload() {
        var out: [Collection] = [read(folder: Self.defaultFolder, id: Self.defaultID, isDefault: true)]
        for folder in folders {
            out.append(read(folder: URL(fileURLWithPath: folder.path, isDirectory: true), id: folder.id, isDefault: false))
        }
        collections = out
    }

    private func read(folder: URL, id: UUID, isDefault: Bool) -> Collection {
        let fm = FileManager.default
        let name = isDefault ? "Saved Requests" : folder.lastPathComponent
        var isFolder: ObjCBool = false
        guard fm.fileExists(atPath: folder.path, isDirectory: &isFolder), isFolder.boolValue else {
            return Collection(id: id, folder: folder, name: name, files: [], problem: isDefault ? nil : "This folder is not there any more.", isDefault: isDefault)
        }
        var files: [File] = []
        // Two levels down, hidden folders and dependencies left out: a
        // collection is a folder of requests, not a whole repository.
        let skipped: Set<String> = ["node_modules", ".git", "build", "dist", "Pods", ".build", "vendor"]
        if let walker = fm.enumerator(at: folder, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) {
            for case let url as URL in walker {
                if skipped.contains(url.lastPathComponent) { walker.skipDescendants(); continue }
                if walker.level > 2 { walker.skipDescendants(); continue }
                guard Self.fileExtensions.contains(url.pathExtension.lowercased()) else { continue }
                files.append(readFile(url, in: folder))
                if files.count >= Self.maxFiles { break }
            }
        }
        files.sort { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        return Collection(
            id: id,
            folder: folder,
            name: name,
            files: files,
            environments: readEnvironment(folder.appendingPathComponent(HTTPEnvironmentFile.fileName)),
            privateEnvironments: readEnvironment(folder.appendingPathComponent(HTTPEnvironmentFile.privateFileName)),
            problem: nil,
            isDefault: isDefault
        )
    }

    private func readFile(_ url: URL, in folder: URL) -> File {
        let relative = url.path.hasPrefix(folder.path + "/") ? String(url.path.dropFirst(folder.path.count + 1)) : url.lastPathComponent
        let title = (relative as NSString).deletingPathExtension
        guard let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size <= HTTPFile.maxBytes else {
            return File(url: url, title: title, content: nil, problem: "Too large to read as a collection.")
        }
        guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) else {
            return File(url: url, title: title, content: nil, problem: "Not readable as UTF-8 text.")
        }
        return File(url: url, title: title, content: HTTPFile(text: text))
    }

    /// A file's first request, read the way `readFile` reads one — the same size
    /// limit and text check — without adding anything to the list.
    static func firstRequest(in url: URL) -> HTTPFile.Request? {
        guard let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size <= HTTPFile.maxBytes,
              let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) else { return nil }
        return HTTPFile(text: text).requests.first
    }

    private func readEnvironment(_ url: URL) -> HTTPEnvironmentFile? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return HTTPEnvironmentFile(data: data)
    }

    func collection(_ id: UUID?) -> Collection? {
        guard let id else { return nil }
        return collections.first { $0.id == id }
    }

    /// The collection a file is in: the deepest folder that holds it.
    func collection(containing file: URL) -> Collection? {
        let path = file.standardizedFileURL.path
        return collections
            .filter { path.hasPrefix($0.folder.standardizedFileURL.path + "/") }
            .max { $0.folder.path.count < $1.folder.path.count }
    }

    // MARK: Folders

    /// Adds `folder` as a collection, or returns the one it already is.
    @discardableResult
    func add(folder: URL) -> UUID {
        let path = folder.standardizedFileURL.path
        if path == Self.defaultFolder.standardizedFileURL.path { return Self.defaultID }
        if let existing = folders.first(where: { $0.path == path }) { return existing.id }
        let new = Folder(id: UUID(), path: path)
        folders.append(new)
        reload()
        return new.id
    }

    /// Takes a collection off the list. Its folder and files are left alone, and
    /// so are its Keychain values, in case it is added again.
    func remove(_ id: UUID) {
        folders.removeAll { $0.id == id }
        chosenEnvironment.removeValue(forKey: id)
        reload()
    }

    // MARK: Writing files

    /// Writes a `.http` file, atomically, and reads the collections again.
    func write(_ file: HTTPFile, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(file.text.utf8).write(to: url, options: .atomic)
        reload()
    }

    /// A file name for a new `.http` file in `collection`: `name.http`, or
    /// `name 2.http` when that is taken. Nil for a name that is not one.
    func newFileURL(in collection: Collection, named name: String) -> URL? {
        let base = name.trimmingCharacters(in: .whitespaces)
        guard !base.isEmpty, !base.contains("/"), !base.hasPrefix(".") else { return nil }
        let stem = base.lowercased().hasSuffix(".http") ? String(base.dropLast(5)) : base
        var candidate = collection.folder.appendingPathComponent(stem + ".http")
        var number = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = collection.folder.appendingPathComponent("\(stem) \(number).http")
            number += 1
        }
        return candidate
    }

    // MARK: Environments

    func environment(for collection: UUID) -> String? {
        chosenEnvironment[collection]
    }

    func choose(environment: String?, for collection: UUID) {
        chosenEnvironment[collection] = environment
    }

    /// Every environment name the collection's two files know, in order.
    func environmentNames(_ collection: Collection) -> [String] {
        var names = collection.environments?.names ?? []
        for name in collection.privateEnvironments?.names ?? [] where !names.contains(name) { names.append(name) }
        return names
    }

    func secretHosts(_ collection: UUID, _ environment: String, _ name: String) -> [String]? {
        secrets[collection]?[environment]?[name]
    }

    /// Sets a variable. A secret's value goes to the Keychain and its name into
    /// the file with an empty value; anything else is written into the file.
    func set(
        _ name: String,
        value: String,
        secret hosts: [String]?,
        environment: String,
        in collection: Collection
    ) throws {
        guard HTTPEnvironmentFile.isUsableName(name), HTTPEnvironmentFile.isUsableName(environment) else { return }
        let account = HTTPEnvironmentFile.keychainAccount(collection: collection.id, environment: environment, name: name)
        var file = (collection.environments ?? HTTPEnvironmentFile()).adding(environment: environment)
        var table = secrets[collection.id] ?? [:]
        var inEnvironment = table[environment] ?? [:]
        if let hosts {
            KeychainStore.set(value, for: account)
            file = file.setting(name, to: "", in: environment)
            inEnvironment[name] = hosts.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty }
        } else {
            KeychainStore.delete(account)
            file = file.setting(name, to: value, in: environment)
            inEnvironment.removeValue(forKey: name)
        }
        table[environment] = inEnvironment
        secrets[collection.id] = table
        try writeEnvironment(file, in: collection)
    }

    /// Sets where a secret may be sent, without touching its value: for a value
    /// that came from the private file, which the app never writes.
    func setHosts(_ hosts: [String], for name: String, environment: String, in collection: UUID) {
        var table = secrets[collection] ?? [:]
        var inEnvironment = table[environment] ?? [:]
        inEnvironment[name] = hosts.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty }
        table[environment] = inEnvironment
        secrets[collection] = table
    }

    func remove(_ name: String, environment: String, in collection: Collection) throws {
        KeychainStore.delete(HTTPEnvironmentFile.keychainAccount(collection: collection.id, environment: environment, name: name))
        secrets[collection.id]?[environment]?.removeValue(forKey: name)
        if let file = collection.environments {
            try writeEnvironment(file.removing(name, from: environment), in: collection)
        }
    }

    func addEnvironment(_ name: String, in collection: Collection) throws {
        guard HTTPEnvironmentFile.isUsableName(name) else { return }
        try writeEnvironment((collection.environments ?? HTTPEnvironmentFile()).adding(environment: name), in: collection)
    }

    private func writeEnvironment(_ file: HTTPEnvironmentFile, in collection: Collection) throws {
        try FileManager.default.createDirectory(at: collection.folder, withIntermediateDirectories: true)
        try Data(file.text.utf8).write(to: collection.folder.appendingPathComponent(HTTPEnvironmentFile.fileName), options: .atomic)
        reload()
    }

    /// The value shown for a variable in the editor: a secret's from the Keychain.
    func value(of name: String, environment: String, in collection: Collection) -> String {
        if secretHosts(collection.id, environment, name) != nil {
            return KeychainStore.get(HTTPEnvironmentFile.keychainAccount(collection: collection.id, environment: environment, name: name)) ?? ""
        }
        return collection.environments?.values(for: environment)[name] ?? ""
    }

    // MARK: Sending

    /// What a request in `collection`'s chosen environment fills its variables
    /// from: the environment (secrets from the Keychain, each with its hosts),
    /// the file's variables, and the responses of named requests in the same file.
    func context(
        collection id: UUID?,
        file: HTTPFile?,
        responses: [String: HTTPTemplate.StoredResponse]
    ) -> HTTPTemplate.Context {
        var context = HTTPTemplate.Context()
        context.responses = responses
        if let file {
            for variable in file.variables { context.fileVariables[variable.name] = variable.value }
        }
        guard let collection = collection(id), let environment = environment(for: collection.id) else { return context }

        for (name, value) in collection.environments?.values(for: environment) ?? [:] {
            if let hosts = secretHosts(collection.id, environment, name) {
                let stored = KeychainStore.get(HTTPEnvironmentFile.keychainAccount(collection: collection.id, environment: environment, name: name))
                // A secret with no value yet is left out, so it reads as missing.
                if let stored { context.environment[name] = HTTPTemplate.Value(stored, secretHosts: hosts) }
            } else {
                context.environment[name] = HTTPTemplate.Value(value)
            }
        }
        // JetBrains' private file holds secrets in plain text. They are treated
        // as secrets: sent only to the hosts set for them here, which starts as
        // none, so the first request says where to add one.
        for (name, value) in collection.privateEnvironments?.values(for: environment) ?? [:] {
            context.environment[name] = HTTPTemplate.Value(value, secretHosts: secretHosts(collection.id, environment, name) ?? [])
        }
        // A secret set here but not in the file — the file was edited — still counts.
        for (name, hosts) in secrets[collection.id]?[environment] ?? [:] where context.environment[name] == nil {
            if let stored = KeychainStore.get(HTTPEnvironmentFile.keychainAccount(collection: collection.id, environment: environment, name: name)) {
                context.environment[name] = HTTPTemplate.Value(stored, secretHosts: hosts)
            }
        }
        return context
    }
}
