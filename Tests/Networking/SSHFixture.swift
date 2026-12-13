import Foundation
@testable import iTERMiNAL

final class SSHFixture {
    let host: SSHConnection
    let command: URL
    let directory: URL
    private let server: Process

    init(in directory: URL) throws {
        self.directory = directory
        let hostKey = directory.appendingPathComponent("host")
        let clientKey = directory.appendingPathComponent("client")
        for key in [hostKey, clientKey] {
            let generate = Process()
            generate.executableURL = URL(fileURLWithPath: "/usr/bin/ssh-keygen")
            generate.arguments = ["-q", "-t", "ed25519", "-N", "", "-f", key.path]
            try generate.run()
            generate.waitUntilExit()
            guard generate.terminationStatus == 0 else { throw Failure.keyGeneration }
        }
        guard let port = TunnelPlan.freeLocalPort() else { throw Failure.noPort }
        let known = directory.appendingPathComponent("known_hosts")
        let hostPublicKey = try String(contentsOf: hostKey.appendingPathExtension("pub"), encoding: .utf8)
        try "[127.0.0.1]:\(port) \(hostPublicKey)".write(to: known, atomically: true, encoding: .utf8)
        let serverConfig = directory.appendingPathComponent("sshd_config")
        try """
        HostKey "\(hostKey.path)"
        AuthorizedKeysFile "\(clientKey.appendingPathExtension("pub").path)"
        ListenAddress 127.0.0.1
        Port \(port)
        PasswordAuthentication no
        KbdInteractiveAuthentication no
        PubkeyAuthentication yes
        StrictModes no
        UsePAM no
        AllowTcpForwarding yes
        PermitOpen 127.0.0.1:*
        PermitListen 127.0.0.1:*
        PidFile "\(directory.appendingPathComponent("sshd.pid").path)"
        Subsystem sftp internal-sftp
        """.write(to: serverConfig, atomically: true, encoding: .utf8)
        let clientConfig = directory.appendingPathComponent("ssh_config")
        try """
        Host 127.0.0.1
          UserKnownHostsFile "\(known.path)"
          GlobalKnownHostsFile /dev/null
          StrictHostKeyChecking yes
          IdentitiesOnly yes
          LogLevel ERROR
        """.write(to: clientConfig, atomically: true, encoding: .utf8)
        command = directory.appendingPathComponent("ssh-fixture")
        let quotedConfig = "'" + clientConfig.path.replacingOccurrences(of: "'", with: "'\"'\"'") + "'"
        try "#!/bin/sh\nexec /usr/bin/ssh -F \(quotedConfig) \"$@\"\n".write(to: command, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: command.path)

        host = SSHConnection(name: "Loopback fixture", host: "127.0.0.1", port: port, username: NSUserName(),
                             identityFile: clientKey.path)
        server = Process()
        server.executableURL = URL(fileURLWithPath: "/usr/sbin/sshd")
        server.arguments = ["-D", "-e", "-f", serverConfig.path]
        server.standardOutput = FileHandle.nullDevice
        server.standardError = FileHandle.nullDevice
        try server.run()
    }

    func startMaster(socket: String) throws -> Process {
        let process = Process()
        process.executableURL = command
        process.arguments = ["-N", "-M", "-S", socket, "-o", "BatchMode=yes", "-o", "ConnectTimeout=5",
                             "-p", String(host.port), "-i", host.identityFile ?? "", host.destination]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        return process
    }

    func stop() {
        if server.isRunning { server.terminate(); server.waitUntilExit() }
    }

    deinit { stop() }

    enum Failure: Swift.Error {
        case keyGeneration
        case noPort
    }
}
