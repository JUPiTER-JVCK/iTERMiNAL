import SwiftUI
import AppKit

/// The bottom-left of the window: where the focused terminal is. Follows focus
/// across tabs and panes, so it always describes the shell you are typing into.
struct StatusBarReadout: View {
    /// The system figures that share the strip, nil when they are turned off.
    /// The readout places them, so it can give them up before a warning.
    var trailing: AnyView? = nil

    @EnvironmentObject private var store: WorkspaceStore

    var body: some View {
        // The session is its own observable object: reading its fields here
        // would not redraw on a `cd`. The child view observes it directly.
        if let session = store.focusedSession, !session.kind.isTool {
            StatusBarSession(session: session, trailing: trailing)
                .id(session.id)
        } else {
            HStack(spacing: 14) {
                Spacer(minLength: 0)
                trailing?.fixedSize()
            }
        }
    }
}

/// What the strip says about one terminal, read once a tick.
struct StatusFacts {
    let remote: Bool
    let identity: String
    /// Nil where it cannot be known: a remote shell is never guessed at from
    /// anything on this Mac, and a stopped one has no foreground process.
    let uid: uid_t?
    let directory: String
    let branch: String?
    let exit: String?
    let duration: String?
    let failed: Bool

    var place: String { remote ? "Remote" : "Local" }
    var placeIcon: String { remote ? "network" : "desktopcomputer" }
    /// The full words and the short ones, when there is something to say.
    var privilege: (icon: String, full: String, short: String)? {
        if uid == 0 { return ("lock.shield", "Foreground root", "Root") }
        if uid == nil { return ("questionmark.circle", "Privilege unknown", "Unknown privilege") }
        return nil
    }
    var warnings: Int { (privilege == nil ? 0 : 1) + (failed ? 1 : 0) }
    var rows: [(String, String)] {
        var rows = [("Location", place), ("Identity", identity),
                    ("Privilege", uid == 0 ? "Foreground root" : uid == nil ? "Unknown" : "Not root"),
                    ("Directory", directory)]
        if let branch { rows.append(("Branch", branch)) }
        if let exit { rows.append(("Last command", [exit, duration].compactMap { $0 }.joined(separator: " · "))) }
        return rows
    }
}

private struct StatusBarSession: View {
    @ObservedObject var session: TerminalSession
    let trailing: AnyView?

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

    private var facts: StatusFacts {
        let result = session.lastCommandResult
        return StatusFacts(
            remote: session.isRemote,
            identity: identity,
            uid: session.isRemote || !session.isRunning ? nil
                : ForegroundProcess.foregroundEffectiveUID(shellPID: session.engine.shellPID),
            directory: session.abbreviatedDirectory,
            branch: session.isRemote ? nil : session.gitBranch,
            exit: result.map { $0.exitCode.map { "Exit \($0)" } ?? "Exit unknown" },
            duration: result.map { $0.seconds.map(ShellIntegration.durationText) ?? "Duration unknown" },
            failed: result?.exitCode.map { $0 != 0 } ?? false)
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            StatusStrip(facts: facts, trailing: trailing)
        }
        .help(session.isRemote ? identity : session.currentDirectory)
    }
}

/// The facts in as much room as there is. Drawn from values alone, so it shows
/// only the terminal they were read from.
struct StatusStrip: View {
    let facts: StatusFacts
    var trailing: AnyView? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appThemeID) private var appThemeID
    @State private var showsDetails = false

    private enum Level {
        /// Everything, at this gap.
        case full(CGFloat)
        /// Who, where and what is wrong; the rest behind a button.
        case essential
        /// Retain the working folder when only the full strings would overflow.
        case compact
        /// Where, and how many things are wrong.
        case summary
    }

    var body: some View {
        let theme = Theme.current(for: colorScheme, themeID: appThemeID)
        ViewThatFits(in: .horizontal) {
            row(facts, .full(14), withTrailing: true)
            row(facts, .full(8), withTrailing: true)
            row(facts, .compact, withTrailing: true)
            row(facts, .essential, withTrailing: true)
            row(facts, .essential, withTrailing: false)
            row(facts, .summary, withTrailing: false)
        }
        .popover(isPresented: $showsDetails, arrowEdge: .top) { details(facts, theme: theme) }
        .font(.system(size: 11))
        .foregroundStyle(theme.textSecondary)
        .lineLimit(1)
        .truncationMode(.middle)
    }

    private func row(_ facts: StatusFacts, _ level: Level, withTrailing: Bool) -> some View {
        HStack(spacing: 14) {
            status(facts, level)
            Spacer(minLength: 0)
            if withTrailing { trailing?.fixedSize() }
        }
    }

    @ViewBuilder
    private func status(_ facts: StatusFacts, _ level: Level) -> some View {
        switch level {
        case .full(let gap):
            HStack(spacing: gap) {
                item(facts.placeIcon, facts.place)
                if !facts.remote && facts.identity.count > 32 {
                    capped(facts.identity, to: 150)
                    detailsButton("Session details", icon: "info.circle")
                } else {
                    item("person", facts.identity)
                }
                if let privilege = facts.privilege { item(privilege.icon, privilege.full) }
                item("folder", facts.directory)
                if let branch = facts.branch { item("arrow.triangle.branch", branch) }
                if let exit = facts.exit {
                    item(facts.failed ? "exclamationmark.circle" : "clock",
                         [exit, facts.duration].compactMap { $0 }.joined(separator: " · "),
                         tint: facts.failed ? .ink(.danger) : nil)
                }
            }
        case .compact, .essential:
            HStack(spacing: 8) {
                item(facts.placeIcon, facts.place).fixedSize()
                capped(facts.identity, to: 140)
                if let privilege = facts.privilege {
                    item(privilege.icon, privilege.short)
                        .fixedSize()
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(privilege.full)
                }
                if case .compact = level {
                    HStack(spacing: 4) {
                        Image(systemName: "folder").accessibilityHidden(true)
                        capped(facts.directory, to: 135)
                    }
                }
                if facts.failed, let exit = facts.exit {
                    item("exclamationmark.circle", exit, tint: .ink(.danger)).fixedSize()
                }
                detailsButton("Session details", icon: "info.circle")
            }
        case .summary:
            HStack(spacing: 8) {
                // Only the host gives way: where the shell is and that something
                // is wrong are said in full at any width.
                item(facts.placeIcon, facts.place).fixedSize()
                // A remote shell keeps saying which machine it is on.
                if facts.remote { capped(facts.identity, to: 90) }
                if facts.warnings > 0 {
                    let words = "\(facts.warnings) warning\(facts.warnings == 1 ? "" : "s")"
                    detailsButton("\(words), session details", icon: "exclamationmark.triangle", text: words)
                        .foregroundStyle(Color.ink(facts.failed ? .danger : .caution))
                } else {
                    detailsButton("Session details", icon: "info.circle")
                }
            }
        }
    }

    private func capped(_ identity: String, to width: CGFloat) -> some View {
        CappedWidth(width: width) { Text(identity) }
            .help(identity)
    }

    private func detailsButton(_ label: String, icon: String, text: String? = nil) -> some View {
        Button { showsDetails = true } label: {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 11))
                if let text { Text(text) }
            }
            .frame(minWidth: PanelMetrics.denseTarget, minHeight: PanelMetrics.denseTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(PanelPressStyle())
        .fixedSize()
        .help("Session details")
        .accessibilityLabel(label)
    }

    private func details(_ facts: StatusFacts, theme: Theme) -> some View {
        // The strip's one line and its truncation reach in here; what it could
        // not show is what this is for.
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 6) {
            ForEach(facts.rows, id: \.0) { name, value in
                GridRow {
                    Text(name).foregroundStyle(theme.textSecondary)
                    Text(value)
                        .lineLimit(nil)
                        .foregroundStyle(facts.failed && name == "Last command" ? Color.ink(.danger) : theme.textPrimary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .font(.system(size: 12))
        .padding(PanelMetrics.inset)
        .frame(width: 320, alignment: .leading)
    }

    private func item(_ icon: String, _ text: String, tint: Color? = nil) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 10))
                .accessibilityHidden(true)
            Text(text)
        }
        .foregroundStyle(tint ?? Theme.current(for: colorScheme, themeID: appThemeID).textSecondary)
    }
}
