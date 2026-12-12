import Foundation

/// Starts the `ssh` process for one scripted command (see `ScriptedCommand`).
///
/// It is the same non-interactive `ssh` the port scan uses: `TunnelPlan` builds
/// it, so it has `BatchMode`, a connection time limit and no host-key option,
/// and it takes the sign-in a terminal tab to the same host has left open if
/// there is one.
enum ScriptedCommandRunner {
    /// Runs off the main thread; `completion` arrives on it with how long it took.
    static func run(
        connection: SSHConnection,
        commandLine: String,
        timeout: TimeInterval,
        authorized: @escaping () -> Bool,
        completion: @escaping (ScriptedCommand.Outcome, Int) -> Void
    ) {
        DispatchQueue.global(qos: .userInitiated).async {
            let started = Date()
            let outcome = perform(connection: connection, commandLine: commandLine, timeout: timeout, authorized: authorized)
            let milliseconds = Int(Date().timeIntervalSince(started) * 1000)
            DispatchQueue.main.async { completion(outcome, milliseconds) }
        }
    }

    private static func perform(connection: SSHConnection, commandLine: String, timeout: TimeInterval, authorized: @escaping () -> Bool) -> ScriptedCommand.Outcome {
        guard let ssh = SessionLaunch.resolveExecutable("ssh") else {
            return ScriptedCommand.notStarted("Couldn't find ssh on this Mac.")
        }
        let shared = SSHControlSocket.liveSocket(for: connection, base: NSTemporaryDirectory())
        let arguments = TunnelPlan.scanArguments(for: connection, sharedSocket: shared, command: commandLine)
        guard let result = ProcessRunner.run(ssh, arguments, timeout: timeout, start: { try APIProcessStart.run($0, authorized: authorized) }) else {
            return ScriptedCommand.notStarted("Couldn't start ssh, or the request was no longer authorized.")
        }
        return ScriptedCommand.outcome(
            status: result.status,
            output: result.output,
            errorOutput: result.errorOutput,
            timedOut: result.timedOut
        )
    }
}
