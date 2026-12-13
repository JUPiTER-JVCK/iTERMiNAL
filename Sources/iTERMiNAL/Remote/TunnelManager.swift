import Foundation
import AppKit

/// The forwards the app has open for its own use — a port chosen from the
/// Remote Ports list, or a screen-sharing service reached through a host.
///
/// A forward is one of two things. When a terminal tab is signed in to the host
/// and keeping its connection open (`SSHControlSocket`), the forward is added
/// to *that* connection with `ssh -O forward`, and ends with it. Otherwise it is
/// an `ssh -N` of its own, signed in with a key or the agent, which this
/// object starts and stops. Either way it listens on this Mac's loopback only,
/// on a port the system picked.
///
/// Nothing here types a password, and a forward that needs one is reported as
/// needing a sign-in in a terminal.
final class TunnelManager: ObservableObject {
    static let shared = TunnelManager()

    struct Tunnel: Identifiable, Equatable {
        let id: UUID
        let connectionID: UUID
        let connectionName: String
        let localPort: Int
        let targetHost: String
        let targetPort: Int
        /// Whether it rides a terminal tab's open connection.
        let viaSharedSignIn: Bool

        var summary: String {
            "localhost:\(localPort) → \(targetHost):\(targetPort) via \(connectionName)"
        }
    }

    @Published private(set) var tunnels: [Tunnel] = []

    /// The `ssh -N` behind each tunnel that has one. Main-thread only.
    private var processes: [UUID: Process] = [:]
    private struct Target: Hashable {
        let connection: UUID
        let host: String
        let port: Int
    }

    private struct Opening {
        let launch: TunnelLaunch
        var completions: [(Result<Tunnel, PortToolError>) -> Void]
    }

    private var opening: [Target: Opening] = [:]
    /// What it takes to cancel a tunnel that rides a shared connection.
    private var shares: [UUID: (connection: SSHConnection, socket: String)] = [:]

    private let queue = DispatchQueue(label: "com.jupiterjvck.iterminal.tunnels", qos: .userInitiated)
    private var quitObserver: NSObjectProtocol?

    private init() {
        // A child `ssh -N` is not stopped by its parent exiting.
        quitObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.closeAll()
        }
    }

    deinit {
        if let quitObserver { NotificationCenter.default.removeObserver(quitObserver) }
    }

    // MARK: Opening

    /// A forward from this Mac to `targetHost:targetPort` as `connection`'s host
    /// sees it. Reuses one already open for the same target. `completion`
    /// arrives on the main thread.
    func open(
        through connection: SSHConnection,
        targetHost: String,
        targetPort: Int,
        completion: @escaping (Result<Tunnel, PortToolError>) -> Void
    ) {
        if let existing = tunnels.first(where: {
            $0.connectionID == connection.id && $0.targetHost == targetHost && $0.targetPort == targetPort
        }), isAlive(existing) {
            completion(.success(existing))
            return
        }
        if let refusal = connection.connectionRefusal {
            completion(.failure(PortToolError(refusal)))
            return
        }
        if let problem = TunnelPlan.problem(targetHost: targetHost, targetPort: targetPort) {
            completion(.failure(PortToolError(problem)))
            return
        }
        guard connection.transport != .custom else {
            completion(.failure(PortToolError("This host connects with a custom command, so there is no ssh to forward through.")))
            return
        }
        let target = Target(connection: connection.id, host: targetHost, port: targetPort)
        if opening[target] != nil {
            opening[target]?.completions.append(completion)
            return
        }
        let launch = TunnelLaunch()
        opening[target] = Opening(launch: launch, completions: [completion])
        queue.async { [weak self] in
            guard let self else { return }
            let result = self.start(connection: connection, targetHost: targetHost, targetPort: targetPort, launch: launch)
            DispatchQueue.main.async {
                guard let pending = self.opening[target], pending.launch === launch else {
                    launch.cancel()
                    if case .success(let started) = result, let socket = started.socket {
                        self.cancelShare(started.tunnel, connection: connection, socket: socket)
                    }
                    return
                }
                self.opening[target] = nil
                let finished: Result<Tunnel, PortToolError>
                switch result {
                case .success(let started):
                    if let process = started.process, !process.isRunning {
                        finished = .failure(PortToolError("The SSH tunnel ended before it could be opened."))
                    } else if let socket = started.socket, !SSHControlSocket.isLive(socket) {
                        finished = .failure(PortToolError("The shared SSH sign-in ended before the tunnel opened."))
                    } else {
                        if let process = started.process {
                            self.processes[started.tunnel.id] = process
                            process.terminationHandler = { [weak self] _ in
                                DispatchQueue.main.async { self?.ended(started.tunnel.id) }
                            }
                        }
                        if let socket = started.socket {
                            self.shares[started.tunnel.id] = (connection, socket)
                        }
                        self.tunnels.append(started.tunnel)
                        if let process = started.process, !process.isRunning {
                            self.forget(started.tunnel.id)
                            finished = .failure(PortToolError("The SSH tunnel ended before it could be opened."))
                        } else {
                            finished = .success(started.tunnel)
                        }
                    }
                case .failure(let error):
                    finished = .failure(error)
                }
                let healthy: Bool
                switch finished {
                case .success: healthy = true
                case .failure: healthy = false
                }
                NetworkHealth.shared.onDemand(connection.id, host: targetHost, port: targetPort, healthy: healthy)
                for complete in pending.completions { complete(finished) }
            }
        }
    }

    private struct Started {
        let tunnel: Tunnel
        let process: Process?
        let socket: String?
    }

    /// Runs on `queue`.
    private func start(
        connection: SSHConnection,
        targetHost: String,
        targetPort: Int,
        launch: TunnelLaunch
    ) -> Result<Started, PortToolError> {
        guard !launch.isCancelled else { return .failure(PortToolError("Tunnel opening was cancelled.")) }
        guard let ssh = SessionLaunch.resolveExecutable("ssh") else {
            return .failure(PortToolError("Couldn't find ssh on this Mac."))
        }
        guard let port = TunnelPlan.freeLocalPort() else {
            return .failure(PortToolError("Couldn't find a free port on this Mac."))
        }
        let name = connection.name.isEmpty ? connection.host : connection.name
        func tunnel(shared: Bool) -> Tunnel {
            Tunnel(
                id: UUID(),
                connectionID: connection.id,
                connectionName: name,
                localPort: port,
                targetHost: targetHost,
                targetPort: targetPort,
                viaSharedSignIn: shared
            )
        }

        // Preferred: join the connection a terminal tab holds open.
        if let socket = SSHControlSocket.liveSocket(for: connection, base: NSTemporaryDirectory()) {
            let arguments = TunnelPlan.controlArguments(
                operation: "forward",
                for: connection,
                sharedSocket: socket,
                localPort: port,
                targetHost: targetHost,
                targetPort: targetPort
            )
            if let result = ProcessRunner.run(ssh, arguments, timeout: 15), result.status == 0, !result.timedOut {
                return .success(Started(tunnel: tunnel(shared: true), process: nil, socket: socket))
            }
            // Refused by the open connection: try one of its own.
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: ssh)
        process.arguments = TunnelPlan.forwardProcessArguments(
            for: connection,
            localPort: port,
            targetHost: targetHost,
            targetPort: targetPort
        )
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        let errorPipe = Pipe()
        process.standardError = errorPipe
        let captured = LockedText()
        errorPipe.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
            } else {
                captured.append(chunk)
            }
        }
        do {
            try launch.run(process)
        } catch {
            errorPipe.fileHandleForReading.readabilityHandler = nil
            return .failure(PortToolError("Couldn't start ssh."))
        }

        // Ready when something answers on the local port; failed when ssh
        // exits first, which `ExitOnForwardFailure` makes it do on any trouble.
        let deadline = Date().addingTimeInterval(20)
        while Date() < deadline, !launch.isCancelled {
            if !process.isRunning {
                errorPipe.fileHandleForReading.readabilityHandler = nil
                let text = captured.value
                let needsSignIn = TunnelPlan.isSignInFailure(text)
                let reason = TunnelPlan.summarise(text)
                return .failure(PortToolError(
                    needsSignIn ? "\(reason)\n\(TunnelPlan.signInAdvice)" : reason,
                    needsSignIn: needsSignIn
                ))
            }
            if TunnelPlan.isAccepting(port: port) {
                errorPipe.fileHandleForReading.readabilityHandler = nil
                return .success(Started(tunnel: tunnel(shared: false), process: process, socket: nil))
            }
            Thread.sleep(forTimeInterval: 0.25)
        }
        launch.cancel()
        errorPipe.fileHandleForReading.readabilityHandler = nil
        return .failure(PortToolError("\(connection.host) didn't answer in time."))
    }

    // MARK: Closing

    func close(_ id: UUID) {
        if let process = processes[id], process.isRunning {
            process.terminate()
        }
        if let share = shares[id], let tunnel = tunnels.first(where: { $0.id == id }) {
            cancelShare(tunnel, connection: share.connection, socket: share.socket)
        }
        forget(id)
    }

    private func cancelShare(_ tunnel: Tunnel, connection: SSHConnection, socket: String) {
        guard let ssh = SessionLaunch.resolveExecutable("ssh") else { return }
        let arguments = TunnelPlan.controlArguments(
            operation: "cancel", for: connection, sharedSocket: socket,
            localPort: tunnel.localPort, targetHost: tunnel.targetHost, targetPort: tunnel.targetPort)
        queue.async { _ = ProcessRunner.run(ssh, arguments, timeout: 10) }
    }

    func closeAll() {
        let pending = Array(opening.values)
        opening.removeAll()
        for request in pending {
            request.launch.cancel()
            for complete in request.completions { complete(.failure(PortToolError("Tunnel opening was cancelled."))) }
        }
        for id in tunnels.map(\.id) { close(id) }
    }

    /// Called when an app-owned terminal process ends. The local control socket
    /// provides the evidence that its shared forwards have disappeared.
    func reapClosedSharedTunnels() {
        for (id, share) in shares where !SSHControlSocket.isLive(share.socket) { ended(id) }
    }

    private func ended(_ id: UUID) {
        guard let tunnel = tunnels.first(where: { $0.id == id }) else { return }
        forget(id)
        NetworkHealth.shared.onDemand(tunnel.connectionID, host: tunnel.targetHost, port: tunnel.targetPort, healthy: false)
    }

    private func forget(_ id: UUID) {
        processes[id] = nil
        shares[id] = nil
        tunnels.removeAll { $0.id == id }
    }

    private func isAlive(_ tunnel: Tunnel) -> Bool {
        if let process = processes[tunnel.id] { return process.isRunning }
        if let share = shares[tunnel.id] { return SSHControlSocket.isLive(share.socket) }
        return false
    }
}

/// Text collected from a pipe on another queue.
final class LockedText {
    private let lock = NSLock()
    private var data = Data()

    func append(_ chunk: Data) {
        lock.lock()
        if data.count < 64 * 1024 { data.append(chunk) }
        lock.unlock()
    }

    var value: String {
        lock.lock()
        defer { lock.unlock() }
        return String(decoding: data, as: UTF8.self)
    }
}
