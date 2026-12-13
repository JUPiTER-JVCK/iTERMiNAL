import SwiftUI
import AppKit

/// The bottom-left of the window: where the focused terminal is. Follows focus
/// across tabs and panes, so it always describes the shell you are typing into.
struct StatusBarReadout: View {
    @EnvironmentObject private var store: WorkspaceStore

    var body: some View {
        // The session is its own observable object: reading its fields here
        // would not redraw on a `cd`. The child view observes it directly.
        if let session = store.focusedSession, !session.kind.isTool {
            StatusBarSession(session: session)
                .id(session.id)
        }
    }
}

private struct StatusBarSession: View {
    @ObservedObject var session: TerminalSession
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID

    /// Who and where: the saved host's user and name for a remote shell, this
    /// Mac's for a local one.
    private var identity: String {
        if session.isRemote, let connection = session.connection {
            let host = connection.name.isEmpty ? connection.host : connection.name
            return connection.username.isEmpty ? host : "\(connection.username)@\(host)"
        }
        let host = Host.current().localizedName ?? ProcessInfo.processInfo.hostName
        return "\(NSUserName())@\(host)"
    }

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        HStack(spacing: 14) {
            item(session.isRemote ? "network" : "desktopcomputer", session.isRemote ? "Remote" : "Local")
            item("person", identity)
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let uid = session.isRemote || !session.isRunning ? nil
                    : ForegroundProcess.foregroundEffectiveUID(shellPID: session.engine.shellPID)
                if uid == 0 {
                    item("lock.shield", "Foreground root")
                } else if uid == nil {
                    item("questionmark.circle", "Privilege unknown")
                }
            }
            item("folder", session.abbreviatedDirectory)
            if let branch = session.gitBranch, !session.isRemote {
                item("arrow.triangle.branch", branch)
            }
            if let result = session.lastCommandResult {
                let exit = result.exitCode.map { "Exit \($0)" } ?? "Exit unknown"
                let duration = result.seconds.map(ShellIntegration.durationText) ?? "Duration unknown"
                let failed = result.exitCode.map { $0 != 0 } ?? false
                item(failed ? "exclamationmark.circle" : "clock", "\(exit) · \(duration)", tint: failed ? .red : nil)
            }
        }
        .font(.system(size: 11))
        .foregroundStyle(theme.textSecondary)
        .lineLimit(1)
        .truncationMode(.middle)
        .help(session.isRemote ? identity : session.currentDirectory)
    }

    private func item(_ icon: String, _ text: String, tint: Color? = nil) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 10))
                .accessibilityHidden(true)
            Text(text)
        }
        .foregroundStyle(tint ?? .secondary)
    }
}
