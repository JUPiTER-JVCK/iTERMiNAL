import Foundation
import Darwin
import Security

/// Local Unix socket transport. Listener and descriptor membership are
/// synchronized on stateQueue. Requests and authorization run on the main queue.
final class LocalAPIServer {
    static let shared = LocalAPIServer()
    static let longestCommand: TimeInterval = ScriptedCommand.maxTimeout
    static let replyTimeout: TimeInterval = longestCommand + 30
    static let maxConnections = 32

    private let stateQueue = DispatchQueue(label: "com.jupiterjvck.iterminal.api.state")
    private var listener: DispatchSourceRead?
    private var clients: [UUID: Int32] = [:]
    private(set) var sharedToken: String?

    private init() {}

    static var supportDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("iTERMiNAL", isDirectory: true)
    }

    var socketPath: String { Self.supportDirectory.appendingPathComponent("api.sock").path }
    var tokenPath: String { Self.supportDirectory.appendingPathComponent("api.token").path }
    var isRunning: Bool { stateQueue.sync { listener != nil } }
    func contains(_ id: UUID) -> Bool { stateQueue.sync { clients[id] != nil } }

    static func makeSecret() -> String? {
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { return nil }
        return Data(bytes).base64EncodedString()
    }

    func regenerateSharedToken() -> Bool {
        guard isRunning, let secret = Self.makeSecret(),
              KeychainStore.set(secret, for: KeychainStore.apiSharedAccount) else { return false }
        sharedToken = secret
        return true
    }

    func setMirror(enabled: Bool) -> String? {
        guard isRunning else { return cleanupWithoutListener() }
        guard enabled, let sharedToken else {
            let problem = removeMirror()
            if problem != nil { self.sharedToken = nil }
            return problem
        }
        // mkstemp creates a private file before any credential bytes are written.
        var name = Array((tokenPath + ".XXXXXX").utf8CString)
        let fd = mkstemp(&name)
        guard fd >= 0 else { return removeMirror() ?? "Could not create the private CLI token file." }
        let temporaryPath = String(cString: name)
        defer {
            Darwin.close(fd)
            unlink(temporaryPath)
        }
        let bytes = Data(sharedToken.utf8)
        let written = bytes.withUnsafeBytes { Darwin.write(fd, $0.baseAddress, $0.count) }
        guard written == bytes.count, rename(temporaryPath, tokenPath) == 0 else {
            let cleanup = removeMirror()
            return cleanup ?? "Could not save the private CLI token file."
        }
        return nil
    }

    private func removeMirror() -> String? {
        guard unlink(tokenPath) != 0, errno != ENOENT else { return nil }
        return "Could not remove api.token. Check permissions in Application Support → iTERMiNAL."
    }

    func applyEnabledState(_ enabled: Bool) -> String? {
        guard enabled else { return stop() }
        if !isRunning {
            if let problem = stateQueue.sync(execute: startListener) { return problem }
            let result = KeychainStore.read(KeychainStore.apiSharedAccount, allowInteraction: false)
            if result.status == errSecItemNotFound {
                _ = regenerateSharedToken()
            } else {
                sharedToken = result.value
            }
        }
        if let problem = setMirror(enabled: AppSettings.shared.apiWriteTokenMirror) { return problem }
        return sharedToken == nil ? "Shared token unavailable in Keychain. Scoped clients can still connect with their own credentials." : nil
    }

    private func startListener() -> String? {
        let directory = Self.supportDirectory
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
            )
        } catch {
            return "Could not create the private API directory."
        }
        var info = stat()
        guard lstat(directory.path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR,
              info.st_uid == geteuid(), chmod(directory.path, 0o700) == 0 else {
            return "Could not secure the API directory."
        }

        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let path = Array(socketPath.utf8CString)
        let capacity = MemoryLayout.size(ofValue: address.sun_path)
        guard path.count <= capacity else { return "The API socket path is too long." }
        withUnsafeMutableBytes(of: &address.sun_path) { destination in
            destination.copyBytes(from: path.map { UInt8(bitPattern: $0) })
        }

        // A second app instance must not remove the first instance's socket.
        // An exclusive lock is held until this listener closes.
        let lockFD = open(directory.appendingPathComponent("api.lock").path, O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard lockFD >= 0 else { return "Could not open the API listener lock." }
        guard flock(lockFD, LOCK_EX | LOCK_NB) == 0 else {
            Darwin.close(lockFD)
            return "Another instance is already using the API socket."
        }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else {
            Darwin.close(lockFD)
            return "Could not create the API socket."
        }
        unlink(socketPath)
        let size = socklen_t(MemoryLayout<sockaddr_un>.size)
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(fd, $0, size) }
        }
        guard bound == 0, chmod(socketPath, 0o600) == 0, Darwin.listen(fd, 8) == 0,
              fcntl(fd, F_SETFL, O_NONBLOCK) == 0, fcntl(fd, F_SETFD, FD_CLOEXEC) == 0 else {
            Darwin.close(fd)
            Darwin.close(lockFD)
            unlink(socketPath)
            return "Could not open the private API socket."
        }
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: stateQueue)
        source.setEventHandler { [weak self] in self?.acceptClient(on: fd) }
        source.setCancelHandler { Darwin.close(fd) }
        listener = source
        listenerLock = lockFD
        source.resume()
        return nil
    }

    private var listenerLock: Int32 = -1

    @discardableResult
    func stop() -> String? {
        let cleanup = stateQueue.sync {
            guard listener != nil else { return self.cleanupWithoutListener() }
            listener?.cancel()
            listener = nil
            unlink(socketPath)
            for fd in clients.values { Darwin.shutdown(fd, SHUT_RDWR) }
            clients.removeAll()
            let result = self.removeMirror()
            Darwin.close(listenerLock)
            listenerLock = -1
            return result
        }
        sharedToken = nil
        return cleanup
    }

    private func cleanupWithoutListener() -> String? {
        // A second app instance must not affect the running listener's mirror.
        let directory = Self.supportDirectory
        var info = stat()
        if lstat(directory.path, &info) != 0, errno == ENOENT { return nil }
        guard info.st_mode & S_IFMT == S_IFDIR, info.st_uid == geteuid() else {
            return "Could not verify the API directory for token cleanup."
        }
        let locked = open(directory.appendingPathComponent("api.lock").path,
                          O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard locked >= 0 else { return "Could not acquire the API listener lock for token cleanup." }
        defer { Darwin.close(locked) }
        guard flock(locked, LOCK_EX | LOCK_NB) == 0 else {
            return "Another iTERMiNAL instance owns the API socket and token mirror."
        }
        return removeMirror()
    }

    func disconnect(_ id: UUID) {
        stateQueue.sync {
            if let fd = clients.removeValue(forKey: id) { Darwin.shutdown(fd, SHUT_RDWR) }
        }
    }

    private func acceptClient(on fd: Int32) {
        guard listener?.handle == UInt(fd) else { return }
        // One accept per callback gives stop and client cleanup a turn.
        let client = Darwin.accept(fd, nil, nil)
        guard client >= 0 else { return }
        guard clients.count < Self.maxConnections, fcntl(client, F_SETFL, 0) == 0,
              fcntl(client, F_SETFD, FD_CLOEXEC) == 0 else {
            Darwin.close(client)
            return
        }
        var noSignal: Int32 = 1
        var sendTimeout = timeval(tv_sec: 3, tv_usec: 0)
        setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &noSignal, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(client, SOL_SOCKET, SO_SNDTIMEO, &sendTimeout, socklen_t(MemoryLayout<timeval>.size))
        let id = UUID()
        clients[id] = client
        DispatchQueue.global(qos: .utility).async { self.serve(fd: client, id: id) }
    }

    private func serve(fd: Int32, id: UUID) {
        let writeQueue = DispatchQueue(label: "com.jupiterjvck.iterminal.api.write")
        let writeSlots = DispatchSemaphore(value: 16)
        let send: (@escaping () -> Data) -> Void = { encode in
            guard writeSlots.wait(timeout: .now()) == .success else {
                self.disconnect(id)
                return
            }
            writeQueue.async {
                defer { writeSlots.signal() }
                guard self.contains(id) else { return }
                if !Self.write(fd: fd, data: encode()) { self.disconnect(id) }
            }
        }
        defer {
            writeQueue.sync {}
            disconnect(id)
            Darwin.close(fd)
            DispatchQueue.main.async { APIAccess.shared.connectionClosed(id) }
        }

        var buffer = RequestLineBuffer()
        var chunk = [UInt8](repeating: 0, count: 4096)
        while contains(id) {
            while let next = buffer.next() {
                guard contains(id) else { return }
                switch next {
                case .line(let line):
                    if !line.isEmpty { process(line, id: id, send: send) }
                case .tooLong:
                    let response = APIResponse.failure(id: nil, message: buffer.refusal)
                    send(response.jsonLine)
                    return
                }
            }
            let count = chunk.withUnsafeMutableBytes { Darwin.read(fd, $0.baseAddress, $0.count) }
            if count < 0, errno == EINTR { continue }
            if count <= 0 { return }
            buffer.append(chunk[0..<count])
        }
    }

    private func process(_ line: Data, id: UUID, send: @escaping (@escaping () -> Data) -> Void) {
        let request = Result { try APIRequest(jsonLine: line) }
        let semaphore = DispatchSemaphore(value: 0)
        let deadline = DispatchTime.now() + Self.replyTimeout
        DispatchQueue.main.async {
            func reply(_ response: APIResponse) {
                send(response.jsonLine)
                semaphore.signal()
            }
            guard self.contains(id), DispatchTime.now() < deadline else {
                semaphore.signal()
                return
            }
            let access = APIAccess.shared
            guard case .success(let request) = request else {
                access.record(nil, client: nil, decision: "Malformed")
                if case .failure(let error) = request {
                    reply(.failure(id: nil, message: error.localizedDescription))
                }
                return
            }
            guard let identity = access.authenticate(request.token, connection: id) else {
                access.record(request.command, client: nil, decision: "Unauthorized")
                reply(.failure(id: request.id, message: "Unauthorized: missing, invalid or expired credential."))
                return
            }
            let authorized = {
                DispatchTime.now() < deadline && access.isAuthorized(identity, connection: id, command: request.command)
            }
            guard authorized() else {
                access.record(request.command, client: identity, decision: "Denied")
                reply(.failure(id: request.id, message: "This credential cannot use that command."))
                return
            }
            let workspace = access.grant(for: identity)?.workspace
            let router = APIRouter.shared
            switch request.command {
            case "subscribe":
                let available = router.availableEvents(in: workspace)
                let requested = request.params["events"] as? [String] ?? []
                let names = requested.isEmpty || requested == ["*"] ? Set(available) : Set(requested)
                guard !names.isEmpty, names.isSubset(of: Set(available)),
                      request.params["events"] == nil || request.params["events"] is [String] else {
                    access.record(request.command, client: identity, decision: "Denied")
                    reply(.failure(id: request.id, message: "The subscription includes events outside the credential’s scope."))
                    return
                }
                let streamAuthorized = { access.isAuthorized(identity, connection: id, command: "subscribe") }
                EventBus.shared.subscribe(id: id, to: names) { event in
                    guard streamAuthorized(), router.permits(event, in: workspace) else { return }
                    send { (try? JSONSerialization.data(withJSONObject: event.payload)) ?? Data() }
                }
                access.record(request.command, client: identity, decision: "Allowed")
                reply(.success(id: request.id, ["subscribed": names.sorted(), "available": available]))
            case "unsubscribe":
                EventBus.shared.unsubscribe(id: id)
                access.record(request.command, client: identity, decision: "Allowed")
                reply(.success(id: request.id))
            default:
                router.route(request, workspace: workspace, allowed: access.commands(for: identity), authorized: authorized) { response, decision in
                    access.record(request.command, client: identity, decision: decision)
                    if authorized() {
                        reply(response)
                    } else if self.contains(id), DispatchTime.now() < deadline {
                        reply(.failure(id: request.id, message: "Credential is no longer authorized."))
                    } else {
                        semaphore.signal()
                    }
                }
            }
        }
        if semaphore.wait(timeout: deadline) == .timedOut { disconnect(id) }
    }

    private static func write(fd: Int32, data: Data) -> Bool {
        var payload = data
        payload.append(0x0A)
        return payload.withUnsafeBytes { pointer in
            guard var base = pointer.baseAddress else { return false }
            var remaining = pointer.count
            while remaining > 0 {
                let written = Darwin.write(fd, base, remaining)
                if written < 0, errno == EINTR { continue }
                if written <= 0 { return false }
                remaining -= written
                base = base.advanced(by: written)
            }
            return true
        }
    }
}
