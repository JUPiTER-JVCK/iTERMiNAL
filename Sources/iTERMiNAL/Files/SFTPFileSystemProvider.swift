import Foundation

/// Remote filesystem access over SFTP.
///
/// Rather than embedding an SSH stack, this drives the system `sftp` binary in
/// batch mode. That reuses the user's existing `~/.ssh/config`, known_hosts,
/// agent, and keys — which is both less code and a smaller attack surface than
/// handling credentials ourselves. `BatchMode=yes` guarantees sftp never waits
/// on an interactive password prompt (there is no TTY here), so it signs in
/// with a key — or rides on a connection a terminal tab has already signed in
/// and left open (`SSHControlSocket`), which is how a host that wants a
/// password is browsed without this app ever being given one. When neither is
/// available, `RemoteProblem` says so, and what to do — the raw
/// `Permission denied (publickey,password,…)` does not.
final class SFTPFileSystemProvider: FileSystemProvider {
    let connection: SSHConnection

    var displayName: String { connection.name.isEmpty ? connection.destination : connection.name }
    var isRemote: Bool { true }
    var identifier: String { connection.id.uuidString }

    /// Whether a terminal tab's sign-in to this host is open, and is what the
    /// next command will go through.
    var usesSharedSignIn: Bool { sharedSocket != nil }

    private var sharedSocket: String? {
        SSHControlSocket.liveSocket(for: connection, base: NSTemporaryDirectory())
    }

    private let queue: DispatchQueue

    private let apiAuthorization: (() -> Bool)?

    init(connection: SSHConnection, apiAuthorization: (() -> Bool)? = nil) {
        self.apiAuthorization = apiAuthorization
        self.connection = connection
        queue = DispatchQueue(
            label: "com.jupiterjvck.iterminal.files.sftp.\(connection.id.uuidString)",
            qos: .userInitiated
        )
    }

    func defaultPath() -> String {
        let configured = connection.initialPath?.trimmingCharacters(in: .whitespaces) ?? ""
        return configured.isEmpty ? "." : configured
    }

    // MARK: Operations

    func list(_ path: String, showHidden: Bool, completion: @escaping (Result<DirectoryListing, Error>) -> Void) {
        guard let quotedPath = Self.quote(path) else {
            completion(.failure(FileProviderError.unusablePath(path)))
            return
        }
        // So macOS asks for the Local Network permission, if it still has to,
        // before sftp is refused without it (see `LocalNetworkPermission`).
        if LocalNetwork.isLocal(host: connection.host) {
            DispatchQueue.main.async {
                if self.apiAuthorization?() != false { LocalNetworkPermission.ask() }
            }
        }
        // `pwd` resolves ".", "..", and "~" to a concrete path for the UI.
        let script = ["cd \(quotedPath)", "pwd", showHidden ? "ls -la" : "ls -l"]
        run(script) { result in
            switch result {
            case .success(let output):
                let resolved = Self.parseWorkingDirectory(output) ?? path
                let items = Self.parseListing(output, directory: resolved, showHidden: showHidden, provider: self)
                completion(.success(DirectoryListing(path: resolved, items: LocalFileSystemProvider.sorted(items))))
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    func download(_ remotePath: String, to localURL: URL, completion: @escaping (Result<URL, Error>) -> Void) {
        do {
            let staged = try StagedFileTransfer(to: localURL)
            guard let quotedRemote = Self.quote(remotePath), let quotedLocal = Self.quote(staged.file.path) else {
                staged.cleanUp()
                completion(.failure(FileProviderError.unusablePath(remotePath)))
                return
            }
            run(["get \(quotedRemote) \(quotedLocal)"], timeout: 300) { result in
                defer { staged.cleanUp() }
                completion(result.flatMap { _ in Result {
                    try staged.publish()
                    return localURL
                } })
            }
        } catch {
            completion(.failure(error))
        }
    }

    func upload(_ localURL: URL, toDirectory remoteDirectory: String, completion: @escaping (Result<String, Error>) -> Void) {
        let destination = joinPath(remoteDirectory, localURL.lastPathComponent)
        let staging = joinPath(remoteDirectory, ".iterminal-transfer-\(UUID().uuidString)")
        guard let quotedLocal = Self.quote(localURL.path),
              let quotedRemote = Self.quote(destination),
              let quotedStaging = Self.quote(staging),
              let quotedPayload = Self.quote(joinPath(staging, "payload")) else {
            completion(.failure(FileProviderError.unusablePath(destination)))
            return
        }
        // OpenSSH rename can replace the destination. Hard-link publication
        // fails on a collision and keeps partial uploads out of the final path.
        run(["mkdir \(quotedStaging)"]) { created in
            guard case .success = created else {
                completion(created.map { _ in destination })
                return
            }
            self.run(["chmod 700 \(quotedStaging)", "put \(quotedLocal) \(quotedPayload)", "ln \(quotedPayload) \(quotedRemote)"], timeout: 300) { result in
                self.run(["-rm \(quotedPayload)", "-rmdir \(quotedStaging)"]) { _ in
                    completion(result.map { _ in destination }.mapError { error in
                        FileProviderError.commandFailed(
                            "Couldn’t upload “\(localURL.lastPathComponent)”. The destination must be new and the server must support SFTP hard links. \(error.localizedDescription)"
                        )
                    })
                }
            }
        }
    }

    func delete(_ item: FileItem, completion: @escaping (Result<Void, Error>) -> Void) {
        guard let quoted = Self.quote(item.path) else {
            completion(.failure(FileProviderError.unusablePath(item.path)))
            return
        }
        run([item.isDirectory ? "rmdir \(quoted)" : "rm \(quoted)"]) { result in
            completion(result.map { _ in () })
        }
    }

    func makeDirectory(named name: String, in parent: String, completion: @escaping (Result<Void, Error>) -> Void) {
        guard let quoted = Self.quote(joinPath(parent, name)) else {
            completion(.failure(FileProviderError.unusablePath(name)))
            return
        }
        run(["mkdir \(quoted)"]) { result in
            completion(result.map { _ in () })
        }
    }

    // MARK: Running sftp

    private func arguments() -> [String] {
        var args = [
            "-o", "BatchMode=yes",
            "-o", "ConnectTimeout=10",
            "-o", "StrictHostKeyChecking=accept-new",
            "-b", "-",
        ]
        if connection.port != 22 {
            args.append(contentsOf: ["-P", String(connection.port)])
        }
        // Looked for each time: the tab that made it can be closed, and one
        // can be opened, between one listing and the next.
        if let shared = sharedSocket {
            args.append(contentsOf: SSHControlSocket.clientArguments(path: shared))
        }
        if let identity = connection.identityFile?.trimmingCharacters(in: .whitespaces), !identity.isEmpty {
            args.append(contentsOf: ["-i", (identity as NSString).expandingTildeInPath])
            // A key named here is the key to use. Without this, ssh offers
            // every key in the agent first, and a host that allows only a few
            // attempts hangs up before reaching the one that was chosen.
            args.append(contentsOf: ["-o", "IdentitiesOnly=yes"])
        }
        // Through the same hosts the terminal goes through. A listing made
        // directly to a host that is only meant to be reached by way of a
        // bastion would be a different connection from the one the person
        // set up. (Where a terminal tab's sign-in is shared, the socket above
        // already goes through them, and this is not looked at.)
        args.append(contentsOf: connection.proxyJumpArguments)
        args.append(contentsOf: connection.optionArguments)
        args.append(connection.destination)
        return args
    }

    private func run(
        _ commands: [String],
        timeout: TimeInterval = 30,
        completion: @escaping (Result<String, Error>) -> Void
    ) {
        // Refused, not connected to some other way: see `connectionRefusal`.
        if let refusal = connection.connectionRefusal {
            DispatchQueue.main.async {
                completion(.failure(FileProviderError.commandFailed(refusal)))
            }
            return
        }
        let args = arguments()
        let connection = connection
        let script = (commands + ["bye"]).joined(separator: "\n") + "\n"

        queue.async {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/sftp")
            process.arguments = args

            let input = Pipe()
            let output = Pipe()
            let errorPipe = Pipe()
            process.standardInput = input
            process.standardOutput = output
            process.standardError = errorPipe

            func finish(_ result: Result<String, Error>) {
                DispatchQueue.main.async { completion(result) }
            }

            do {
                if let authorized = self.apiAuthorization {
                    try APIProcessStart.run(process, authorized: authorized)
                } else {
                    try process.run()
                }
            } catch {
                finish(.failure(error))
                return
            }

            input.fileHandleForWriting.write(Data(script.utf8))
            input.fileHandleForWriting.closeFile()

            // Drain both pipes concurrently; reading one to EOF while the
            // other fills its buffer would deadlock the child.
            var stdoutData = Data()
            var stderrData = Data()
            let group = DispatchGroup()
            group.enter()
            DispatchQueue.global(qos: .userInitiated).async {
                stdoutData = output.fileHandleForReading.readDataToEndOfFile()
                group.leave()
            }
            group.enter()
            DispatchQueue.global(qos: .userInitiated).async {
                stderrData = errorPipe.fileHandleForReading.readDataToEndOfFile()
                group.leave()
            }

            let watchdog = DispatchWorkItem {
                if process.isRunning { process.terminate() }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: watchdog)

            process.waitUntilExit()
            group.wait()
            watchdog.cancel()

            let stdoutText = String(data: stdoutData, encoding: .utf8) ?? ""
            let stderrText = String(data: stderrData, encoding: .utf8) ?? ""

            if process.terminationStatus == 0 {
                finish(.success(stdoutText))
            } else if process.terminationReason == .uncaughtSignal {
                finish(.failure(FileProviderError.remote(.timedOut(connection: connection))))
            } else {
                // Read here, where the host and the port are known, so what
                // the person sees is about *this* connection.
                finish(.failure(FileProviderError.remote(
                    RemoteProblem.classify(output: stderrText, connection: connection)
                )))
            }
        }
    }

    // MARK: Parsing

    /// Wraps a path in double quotes for sftp's batch parser. Paths carrying
    /// a quote or newline are rejected outright: the batch protocol is
    /// line-oriented, so those characters could inject extra commands.
    static func quote(_ path: String) -> String? {
        guard !path.contains("\""), !path.contains("\n"), !path.contains("\r"), !path.contains("\\") else {
            return nil
        }
        return "\"\(path)\""
    }

    static func parseWorkingDirectory(_ output: String) -> String? {
        for line in output.split(separator: "\n") {
            guard let range = line.range(of: "Remote working directory: ") else { continue }
            return String(line[range.upperBound...]).trimmingCharacters(in: .whitespaces)
        }
        return nil
    }

    /// Parses `ls -l` output. Lines look like:
    /// `drwxr-xr-x  5 user group 4096 Aug 27 05:00 name with spaces`
    static func parseListing(
        _ output: String,
        directory: String,
        showHidden: Bool,
        provider: FileSystemProvider
    ) -> [FileItem] {
        var items: [FileItem] = []

        for rawLine in output.split(separator: "\n", omittingEmptySubsequences: true) {
            let line = String(rawLine).trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("sftp>") || line.hasPrefix("total ")
                || line.hasPrefix("Remote working directory:") || line.hasPrefix("Connected to") {
                continue
            }

            let fields = line.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            guard fields.count >= 9, fields[0].count >= 10 else { continue }

            let permissions = fields[0]
            let isDirectory = permissions.hasPrefix("d")
            let isSymlink = permissions.hasPrefix("l")

            // Re-slice the original line to keep spaces inside the filename.
            guard var name = suffix(of: line, afterFields: 8) else { continue }
            if isSymlink, let arrow = name.range(of: " -> ") {
                name = String(name[name.startIndex..<arrow.lowerBound])
            }
            if name == "." || name == ".." { continue }
            if !showHidden && name.hasPrefix(".") { continue }

            items.append(FileItem(
                name: name,
                path: provider.joinPath(directory, name),
                isDirectory: isDirectory,
                size: Int64(fields[4]),
                modified: parseDate(month: fields[5], day: fields[6], timeOrYear: fields[7])
            ))
        }
        return items
    }

    /// Everything after the first `count` whitespace-separated fields.
    private static func suffix(of line: String, afterFields count: Int) -> String? {
        var remaining = Substring(line)
        for _ in 0..<count {
            remaining = remaining.drop(while: { $0 == " " })
            guard let space = remaining.firstIndex(of: " ") else { return nil }
            remaining = remaining[space...]
        }
        let name = remaining.drop(while: { $0 == " " })
        return name.isEmpty ? nil : String(name)
    }

    private static let monthDayTime: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMM d HH:mm yyyy"
        return formatter
    }()

    private static let monthDayYear: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMM d yyyy"
        return formatter
    }()

    static func parseDate(month: String, day: String, timeOrYear: String) -> Date? {
        if timeOrYear.contains(":") {
            let year = Calendar.current.component(.year, from: Date())
            return monthDayTime.date(from: "\(month) \(day) \(timeOrYear) \(year)")
        }
        return monthDayYear.date(from: "\(month) \(day) \(timeOrYear)")
    }
}
