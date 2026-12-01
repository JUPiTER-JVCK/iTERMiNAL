import Foundation

// The Environment panel's reading of a shell: its environment as the kernel
// keeps it, and what its PATH comes to. Foundation only, so every rule here is
// checked off a Mac; `ForegroundProcess` reads the bytes and the panel shows
// the result. See docs/design/environment-inspector.md.

/// A process's environment as it was when the process started.
///
/// `KERN_PROCARGS2` hands back the argument count, the path that was run, the
/// arguments, and after them the environment, each `NAME=value` ending in a NUL
/// and the list ending at an empty string. That is the environment the process
/// was *started* with: a shell's later `export`s, and everything its `.zshrc`
/// did, are not in it.
enum ProcessEnvironment {
    struct Variable: Equatable {
        let name: String
        let value: String
        /// iTERMiNAL sets it in every shell it starts (`TERM`, the colour
        /// variables…), as `namesSetByApp` lists them.
        var setByApp = false
        /// Not what the app itself was started with: set when the tab started,
        /// by iTERMiNAL or by the tab's profile.
        var setAtLaunch = false
        /// Its name or value looks like a credential, so the panel hides it
        /// until asked.
        var looksSecret = false
    }

    /// Never shown, by name. `ITERMINAL_NONCE` is still in a shell's start
    /// environment as the kernel reports it, though the shell takes it out of
    /// its own at once: it is the code shell integration signs its marks with.
    static let neverShown: Set<String> = ["ITERMINAL_NONCE"]

    /// The variables in `bytes`, in the order the process got them, without the
    /// ones never shown. Nil when the bytes are not laid out as
    /// `KERN_PROCARGS2` lays them out.
    static func variables(fromProcessArguments bytes: [UInt8]) -> [(name: String, value: String)]? {
        let countSize = MemoryLayout<Int32>.size
        guard bytes.count > countSize else { return nil }
        let count = bytes.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) }
        guard count >= 0 else { return nil }
        var index = countSize
        // The path that was run, then the padding after it.
        while index < bytes.count, bytes[index] != 0 { index += 1 }
        while index < bytes.count, bytes[index] == 0 { index += 1 }
        // The arguments.
        var seen = 0
        while seen < Int(count), index < bytes.count {
            while index < bytes.count, bytes[index] != 0 { index += 1 }
            index += 1
            seen += 1
        }
        guard seen == Int(count) else { return nil }
        var out: [(name: String, value: String)] = []
        while index < bytes.count {
            let start = index
            while index < bytes.count, bytes[index] != 0 { index += 1 }
            // An empty string ends the list; what follows is the kernel's own.
            if index == start { break }
            let entry = String(decoding: bytes[start..<index], as: UTF8.self)
            index += 1
            guard let equals = entry.firstIndex(of: "="), equals != entry.startIndex else { continue }
            let name = String(entry[..<equals])
            guard !neverShown.contains(name) else { continue }
            out.append((name, String(entry[entry.index(after: equals)...])))
        }
        return out
    }

    /// The variables iTERMiNAL itself puts in a shell's environment, from the
    /// code that puts them there: `SessionLaunch.environment`'s own, every one
    /// `OutputColors` can add, and shell integration's.
    static func namesSetByApp() -> Set<String> {
        var names: Set<String> = ["TERM", "COLORTERM", "TERM_PROGRAM"]
        let everyColour = OutputColors(listings: true, manPages: true, moreFileTypes: true)
        names.formUnion(everyColour.environment(inheriting: [:]).keys)
        let integration = ShellIntegration.zshEnvironment(wrapperDirectory: "/", inheriting: ["ZDOTDIR": "/"], nonce: "0")
        names.formUnion(integration.set.keys)
        return names.subtracting(neverShown)
    }

    /// Name fragments that say a value is a credential.
    private static let secretWords = ["TOKEN", "SECRET", "PASSWORD", "PASSWD", "CREDENTIAL", "PRIVATE", "API_KEY", "APIKEY", "AUTH"]

    /// Whether a variable is hidden until asked: its name says credential, or
    /// its value is something `SecretRedactor` would mask.
    static func looksSecret(name: String, value: String) -> Bool {
        let upper = name.uppercased()
        if secretWords.contains(where: upper.contains) { return true }
        if upper.hasSuffix("_KEY") || upper == "KEY" { return true }
        guard !value.isEmpty else { return false }
        return SecretRedactor.redact("\(name)=\(value)") != "\(name)=\(value)"
            || SecretRedactor.redact(value) != value
    }

    /// The variables, sorted by name, each tagged.
    static func inspect(
        _ variables: [(name: String, value: String)],
        appEnvironment: [String: String],
        setByApp: Set<String> = namesSetByApp()
    ) -> [Variable] {
        variables
            .filter { !neverShown.contains($0.name) }
            .map { item in
                Variable(
                    name: item.name,
                    value: item.value,
                    setByApp: setByApp.contains(item.name),
                    setAtLaunch: appEnvironment[item.name] != item.value,
                    looksSecret: looksSecret(name: item.name, value: item.value)
                )
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// The variables whose value is a list of folders, opened in the PATH view.
    static let pathLike: Set<String> = [
        "PATH", "MANPATH", "INFOPATH", "PYTHONPATH", "NODE_PATH", "GOPATH", "CDPATH", "FPATH",
        "DYLD_LIBRARY_PATH", "DYLD_FRAMEWORK_PATH", "DYLD_FALLBACK_LIBRARY_PATH", "LD_LIBRARY_PATH", "PKG_CONFIG_PATH",
    ]
}

/// What a PATH comes to: its folders in order, what is wrong with each, where
/// each came from, and which program a name runs.
enum PathAnalysis {
    /// What the analysis asks of the file system: a protocol, so the checks can
    /// give it one of their own.
    protocol FileSystem {
        func kind(of path: String) -> FileKind
        /// The folder, or a folder above it, can be written by someone other than
        /// its owner and root — so a program could be put there for you to run.
        func isWritableByOthers(_ path: String) -> Bool
        /// Where a link at `path` ends up, all links followed; nil when it is not a link.
        func linkTarget(of path: String) -> String?
        func contents(of file: String) -> String?
        func files(in folder: String) -> [String]
    }

    enum FileKind: Equatable {
        case missing, folder, file, executable
    }

    enum Note: Equatable {
        case missing
        case notAFolder
        /// The same folder again; the first, by its number, is the one that counts.
        case duplicate(of: Int)
        /// `.`, an empty entry or a path not starting with `/`: wherever the
        /// shell is at the time.
        case relative
        /// Starts with `~`, which PATH does not expand: a folder named `~`.
        case tilde
        case writableByOthers
        /// The bundled tools' folder, which iTERMiNAL adds at the end.
        case addedByApp
        /// One of the folders `path_helper` adds, and the file that names it.
        case pathHelper(String)

        var text: String {
            switch self {
            case .missing: return "No such folder"
            case .notAFolder: return "Not a folder"
            case .duplicate(let first): return "Already #\(first): this copy never decides anything"
            case .relative: return "Relative: wherever the shell is, so a program dropped in a project folder can stand in for a system one"
            case .tilde: return "Starts with ~, which PATH does not expand"
            case .writableByOthers: return "Writable by others: anyone with that access could put a program here"
            case .addedByApp: return "Added by iTERMiNAL, last on purpose: a program of your own with the same name comes first"
            case .pathHelper(let file): return "From \(file), added by path_helper"
            }
        }

        /// The notes that are a problem, rather than information.
        var isWarning: Bool {
            switch self {
            case .missing, .notAFolder, .duplicate, .relative, .tilde, .writableByOthers: return true
            case .addedByApp, .pathHelper: return false
            }
        }
    }

    struct Entry: Equatable {
        /// Counting from 1, as people do.
        let number: Int
        /// As it is in PATH.
        let raw: String
        let notes: [Note]
    }

    /// Without trailing slashes, so `/usr/bin/` and `/usr/bin` are one folder.
    static func normalized(_ entry: String) -> String {
        var entry = entry
        while entry.count > 1, entry.hasSuffix("/") { entry.removeLast() }
        return entry
    }

    static func isRelative(_ entry: String) -> Bool {
        !entry.hasPrefix("/") && !entry.hasPrefix("~")
    }

    /// Which file under `/etc/paths` and `/etc/paths.d` names each folder.
    static func pathHelperSources(_ fs: FileSystem) -> [String: String] {
        var sources: [String: String] = [:]
        func read(_ file: String, as label: String) {
            for line in (fs.contents(of: file) ?? "").split(whereSeparator: \.isNewline) {
                let folder = normalized(line.trimmingCharacters(in: .whitespaces))
                if !folder.isEmpty, !folder.hasPrefix("#"), sources[folder] == nil { sources[folder] = label }
            }
        }
        read("/etc/paths", as: "/etc/paths")
        for name in fs.files(in: "/etc/paths.d").sorted() {
            read("/etc/paths.d/\(name)", as: "/etc/paths.d/\(name)")
        }
        return sources
    }

    /// Every entry of `path`, numbered, with its notes. `toolsFolder` is the
    /// bundled tools' folder, when there is one.
    static func entries(of path: String, fs: FileSystem, toolsFolder: String?) -> [Entry] {
        let sources = pathHelperSources(fs)
        let tools = toolsFolder.map(normalized)
        var firstSeen: [String: Int] = [:]
        // An empty PATH has no entries, not one empty one.
        guard !path.isEmpty else { return [] }
        return path.split(separator: ":", omittingEmptySubsequences: false).enumerated().map { offset, part in
            let raw = String(part)
            let number = offset + 1
            let folder = normalized(raw)
            var notes: [Note] = []
            if raw.isEmpty || raw == "." || isRelative(raw) {
                notes.append(.relative)
            } else if raw.hasPrefix("~") {
                notes.append(.tilde)
            } else {
                switch fs.kind(of: folder) {
                case .missing: notes.append(.missing)
                case .file, .executable: notes.append(.notAFolder)
                case .folder:
                    if fs.isWritableByOthers(folder) { notes.append(.writableByOthers) }
                }
                if let tools, folder == tools { notes.append(.addedByApp) }
                if let source = sources[folder] { notes.append(.pathHelper(source)) }
            }
            // Relative entries all mean "here", whatever they are spelled as.
            let key = notes.contains(.relative) ? "." : folder
            if let first = firstSeen[key] {
                notes.insert(.duplicate(of: first), at: 0)
            } else {
                firstSeen[key] = number
            }
            return Entry(number: number, raw: raw, notes: notes)
        }
    }

    /// One executable of the name asked for.
    struct Match: Equatable {
        /// The folder on PATH and the name, joined.
        let path: String
        /// Where its links lead, when it is one.
        let target: String?
        /// The Homebrew formula it comes from, read from a `Cellar/<formula>/` in
        /// where it leads.
        let formula: String?
        let bundled: Bool
        /// The first of them: the one a shell would run, aliases and the like aside.
        let runs: Bool
    }

    /// Whether `name` can be looked for: one file name, nothing to make it a path.
    static func isLookupName(_ name: String) -> Bool {
        !name.isEmpty && !name.contains("/") && name != "." && name != ".." && !name.contains("\0")
    }

    /// Every executable called `name` along `path`, in order, the first marked
    /// as the one that runs. Relative and missing entries are skipped, as they
    /// say nothing fixed; a folder that appears twice is looked in once.
    static func which(_ name: String, in path: String, fs: FileSystem, toolsFolder: String?) -> [Match] {
        guard isLookupName(name), !path.isEmpty else { return [] }
        let tools = toolsFolder.map(normalized)
        var looked: Set<String> = []
        var out: [Match] = []
        for part in path.split(separator: ":", omittingEmptySubsequences: false) {
            let raw = String(part)
            guard !raw.isEmpty, raw.hasPrefix("/") else { continue }
            let folder = normalized(raw)
            guard looked.insert(folder).inserted else { continue }
            let candidate = (folder == "/" ? "" : folder) + "/" + name
            guard fs.kind(of: candidate) == .executable else { continue }
            let target = fs.linkTarget(of: candidate)
            out.append(Match(
                path: candidate,
                target: target,
                formula: target.flatMap(formula(in:)),
                bundled: tools == folder,
                runs: out.isEmpty
            ))
        }
        return out
    }

    /// `python@3.12` in `/opt/homebrew/Cellar/python@3.12/3.12.1/bin/python3`.
    static func formula(in path: String) -> String? {
        let parts = path.split(separator: "/").map(String.init)
        guard let cellar = parts.firstIndex(of: "Cellar"), cellar + 1 < parts.count else { return nil }
        return parts[cellar + 1]
    }
}
