import AppKit
import Foundation

/// Executes API commands against the live app state.
///
/// Every method here runs on the main queue (the server hops onto it before
/// calling `handle`), because it touches AppKit views and the workspace store
/// directly. Commands that finish asynchronously — anything driving the web
/// view — call the completion later rather than blocking.
final class APIRouter {
    static let shared = APIRouter()

    private var store: WorkspaceStore { WorkspaceStore.shared }
    private var settings: AppSettings { AppSettings.shared }
    /// `host.exec` commands that have started and not finished. Touched on the
    /// main queue only, like everything here.
    private var runningScriptedCommands = 0

    static let commands: [String] = [
        "help", "ping", "app.info",
        "subscribe", "unsubscribe",
        "connection.list",
        "workspace.list", "workspace.create",
        "tab.list", "tab.create", "tab.select", "tab.close",
        "pane.list", "pane.split", "pane.close",
        "terminal.send", "terminal.capture", "terminal.reconnect",
        "host.exec",
        "browser.open", "browser.newTab", "browser.navigate", "browser.eval",
        "browser.click", "browser.fill", "browser.text", "browser.html",
        "browser.wait", "browser.screenshot",
        "files.list",
        "automation.list", "automation.setEnabled",
        "data.open",
    ]

    private(set) var inFlightCount = 0

    func route(
        _ request: APIRequest, workspace: UUID?, allowed: Set<String>,
        authorized: @escaping () -> Bool, completion: @escaping (APIResponse, String) -> Void
    ) {
        if let workspace, !permits(request, in: workspace) {
            completion(.failure(id: request.id, message: "Target is outside the credential’s workspace or is ambiguous."), "Denied")
            return
        }
        inFlightCount += 1
        let browser = workspace != nil && request.command.hasPrefix("browser.") && request.command != "browser.open"
            ? request.string("pane").flatMap(store.browser(withIdentifier:)) ?? store.selectedTab?.root.allBrowsers().first
            : nil
        handle(request, workspace: workspace, allowed: allowed, authorized: authorized) { response in
            self.inFlightCount -= 1
            if let workspace, let browser,
               !self.owns(browser, workspace: workspace) {
                completion(.failure(id: request.id, message: "Browser is no longer in the credential’s workspace."), "Denied")
            } else {
                completion(response, response.ok ? "Allowed" : "Failed")
            }
        }
    }

    private func owner(for id: UUID) -> Workspace? {
        let matches = store.workspaces.filter { $0.id == id }
        return matches.count == 1 ? matches.first : nil
    }

    private func owns(_ browser: BrowserModel, workspace: UUID) -> Bool {
        owner(for: workspace)?.tabs.contains { $0.root.allBrowsers().contains { $0 === browser } } == true
    }

    private func permits(_ request: APIRequest, in workspace: UUID) -> Bool {
        guard let owner = owner(for: workspace) else { return false }
        let selected = store.selectedTab.flatMap { active in owner.tabs.contains { $0 === active } ? active : nil }
        func targetTab() -> Bool {
            guard request.params["id"] != nil else { return selected != nil }
            guard let id = request.params["id"] as? String, UUID(uuidString: id) != nil,
                  let tab = store.tab(withID: id), tab.id.uuidString == id else { return false }
            return owner.tabs.contains { $0 === tab }
        }
        func ownsFocus() -> Bool {
            guard let selected else { return false }
            guard let id = store.focusedSessionID else { return true }
            guard let session = store.session(withID: id) else { return false }
            return selected.root.allSessions().contains { $0 === session }
        }

        switch request.command {
        case "help", "ping", "app.info", "workspace.list", "tab.list":
            return true
        case "tab.create":
            return request.params["workspace"] == nil || request.params["workspace"] as? String == workspace.uuidString
        case "tab.select", "tab.close":
            return targetTab()
        case "pane.list":
            return selected != nil
        case "pane.split", "pane.close", "browser.open":
            return ownsFocus()
        case "terminal.send", "terminal.reconnect", "terminal.capture":
            let session: TerminalSession?
            if let value = request.params["session"] {
                guard let raw = value as? String, let id = UUID(uuidString: raw) else { return false }
                session = store.session(withID: id)
            } else {
                session = store.focusedSession
            }
            guard let session else { return false }
            return owner.tabs.contains { $0.root.allSessions().contains { $0 === session } }
        case "browser.navigate", "browser.eval", "browser.click", "browser.fill", "browser.text",
             "browser.html", "browser.wait", "browser.screenshot":
            if request.command == "browser.screenshot", request.params["path"] != nil { return false }
            if let value = request.params["pane"] {
                guard let raw = value as? String, UUID(uuidString: raw) != nil,
                      let browser = store.browser(withIdentifier: raw) else { return false }
                return owns(browser, workspace: workspace)
            }
            return selected?.root.allBrowsers().isEmpty == false
        default:
            return false
        }
    }

    private static let workspaceEvents: Set<String> = [
        "workspace.created", "tab.created", "tab.closed", "tab.selected", "pane.split", "pane.closed",
        "session.started", "session.exited", "session.directory", "session.title", "session.activity",
        "session.attention", "session.link", "session.command.finished", "browser.navigated", "http.sent",
    ]

    func availableEvents(in workspace: UUID?) -> [String] {
        if workspace == nil { return EventBus.allEvents }
        return EventBus.allEvents.filter(Self.workspaceEvents.contains)
    }

    func permits(_ event: APIEvent, in workspace: UUID?) -> Bool {
        guard let workspace else { return true }
        guard Self.workspaceEvents.contains(event.name),
              let owner = owner(for: workspace) else { return false }
        if let recorded = event.workspaceID { return recorded == workspace }
        if event.name == "workspace.created" { return event.data["workspace"] as? String == workspace.uuidString }
        if let tab = event.data["tab"] as? String {
            return ownsEventSubject(in: owner) { $0.id.uuidString == tab }
        }
        if let raw = event.data["session"] as? String, let id = UUID(uuidString: raw) {
            return ownsEventSubject(in: owner) { $0.root.leaf(containingSessionID: id) != nil }
        }
        if let pane = event.data["pane"] as? String {
            return ownsEventSubject(in: owner) {
                $0.root.allBrowsers().contains { $0.id.uuidString == pane }
                    || $0.root.allHTTPClients().contains { $0.id.uuidString == pane }
            }
        }
        return false
    }

    private func ownsEventSubject(in owner: Workspace, matching subject: (WorkspaceTab) -> Bool) -> Bool {
        let workspaces = store.workspaces.filter { $0.tabs.contains(where: subject) }
        return workspaces.count == 1 && workspaces.first === owner
    }

    private func handle(
        _ request: APIRequest, workspace: UUID?, allowed: Set<String>, authorized: @escaping () -> Bool,
        completion: @escaping (APIResponse) -> Void
    ) {
        let id = request.id

        func ok(_ result: [String: Any] = [:]) { completion(.success(id: id, result)) }
        func fail(_ message: String) { completion(.failure(id: id, message: message)) }

        let visibleWorkspaces = workspace.map { id in store.workspaces.filter { $0.id == id } } ?? store.workspaces

        switch request.command {
        case "help":
            ok(["commands": Self.commands.filter(allowed.contains)])

        case "ping":
            ok(["pong": true])

        case "app.info":
            ok([
                "name": "iTERMiNAL",
                "version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0",
                "workspaces": visibleWorkspaces.count,
                "tabs": visibleWorkspaces.reduce(0) { $0 + $1.tabs.count },
                "gpuRendering": settings.useGPURendering,
            ])

        // MARK: Workspaces and tabs

        case "workspace.list":
            ok(["workspaces": visibleWorkspaces.map(Self.describe)])

        case "workspace.create":
            let name = request.string("name")
            store.newWorkspace(named: name)
            guard let created = store.workspaces.last else { return fail("Could not create workspace.") }
            ok(["workspace": Self.describe(created)])

        case "tab.list":
            ok([
                "tabs": visibleWorkspaces.flatMap { workspace in
                    workspace.tabs.map { Self.describe($0, workspaceName: workspace.name) }
                },
                "selected": visibleWorkspaces.flatMap(\.tabs).first { $0.id == store.selectedTabID }?.id.uuidString ?? "",
            ])

        case "tab.create":
            let destination: Workspace?
            if let workspace {
                guard let owner = visibleWorkspaces.first(where: { $0.id == workspace }) else {
                    return fail("Workspace is unavailable.")
                }
                destination = owner
            } else if let name = request.string("workspace") {
                let matches = visibleWorkspaces.filter { $0.name == name || $0.id.uuidString == name }
                guard matches.count == 1 else { return fail("Workspace is missing or ambiguous.") }
                destination = matches.first
            } else {
                destination = nil
            }
            var kind = SessionKind.localShell
            if let identifier = request.string("connection") ?? (request.string("kind") == "ssh" ? request.string("host") : nil) {
                guard let connection = settings.connection(withID: identifier) else {
                    return fail("No saved connection named \(identifier).")
                }
                kind = .remote(connection.id)
            }
            let tab = store.newTab(in: destination, directory: request.string("directory"), kind: kind)
            ok(["tab": Self.describe(tab, workspaceName: destination?.name)])

        // MARK: Commands on a host, without a terminal

        case "host.exec":
            // Held back in every way `ScriptedCommand` lists: a host has to be
            // ticked for it in Settings, and nothing here prompts or forwards.
            guard let identifier = request.string("host") else {
                return fail("host.exec needs host: the name of a saved connection.")
            }
            guard let connection = settings.connection(withID: identifier) else {
                return fail("No saved connection named \(identifier).")
            }
            if let refusal = ScriptedCommand.refusal(for: connection) {
                return fail(refusal)
            }
            let words = (request.params["argv"] as? [Any])?.compactMap { $0 as? String }
            if let given = request.params["argv"] as? [Any], words?.count != given.count {
                return fail("argv is a list of strings.")
            }
            let line: String
            switch ScriptedCommand.commandLine(command: request.string("command"), arguments: words) {
            case .failure(let problem):
                return fail(problem.message)
            case .success(let text):
                line = text
            }
            guard runningScriptedCommands < ScriptedCommand.maxConcurrent else {
                return fail("Too many scripted commands are running at once. Try again in a moment.")
            }
            runningScriptedCommands += 1
            let timeout = ScriptedCommand.timeout((request.params["timeout"] as? NSNumber)?.doubleValue)
            ScriptedCommandRunner.run(connection: connection, commandLine: line, timeout: timeout, authorized: authorized) { [weak self] outcome, milliseconds in
                self?.runningScriptedCommands -= 1
                var event: [String: Any] = ["host": connection.name]
                if case .ran(let exit) = outcome.kind { event["exit"] = exit }
                EventBus.shared.publish(APIEvent("host.exec", event))
                switch ScriptedCommand.reply(for: outcome, milliseconds: milliseconds) {
                case .success(let result):
                    ok(result)
                case .failure(let failure):
                    fail(failure.message)
                }
            }

        // MARK: Automations

        // Listing and switching rules on or off only. Rules are not created
        // over the API: that would let any local script queue text for a tab's
        // input, and is left for a deliberate decision (docs/design/automations.md).
        case "automation.list":
            let skills = settings.skills
            ok(["rules": settings.automationRules.map { rule in
                [
                    "id": rule.id.uuidString,
                    "name": rule.displayName,
                    "enabled": rule.enabled,
                    "trigger": rule.trigger.kindName,
                    "action": rule.action.kindName,
                    "summary": rule.summary(skillName: { id in skills.first { $0.id == id }?.displayName }),
                ] as [String: Any]
            }])

        case "automation.setEnabled":
            guard let identifier = request.string("id"), let id = UUID(uuidString: identifier),
                  let index = settings.automationRules.firstIndex(where: { $0.id == id }) else {
                return fail("No such rule.")
            }
            let enabled = request.bool("enabled", default: true)
            if enabled {
                let problems = settings.automationRules[index].problems(skills: Set(settings.skills.map(\.id)))
                if let first = problems.first { return fail("That rule cannot be switched on: \(first)") }
            }
            settings.automationRules[index].enabled = enabled
            ok(["id": id.uuidString, "enabled": enabled])

        // Structured text into the Data panel, as a new document: `text`, or a
        // `path` on this Mac. `format` (json, jsonLines, yaml, toml) when the
        // guess would be wrong. Nothing is written.
        case "data.open":
            let format = request.string("format").flatMap(DataFormat.init(rawValue:))
            if let text = request.string("text") {
                guard text.utf8.count <= DataParsing.maxBytes else { return fail("Over 50 MB: too large for the Data panel.") }
                store.openInData(text: text, title: request.string("title") ?? "From a script", format: format)
                return ok()
            }
            guard let path = request.string("path") else { return fail("Give text or path.") }
            let expanded = (path as NSString).expandingTildeInPath
            guard FileManager.default.isReadableFile(atPath: expanded) else { return fail("No readable file at \(path).") }
            store.openDataFile(at: expanded)
            ok()

        case "connection.list":
            ok(["connections": settings.sshConnections.map { connection in
                [
                    "id": connection.id.uuidString,
                    "name": connection.name,
                    "host": connection.host,
                    "port": connection.port,
                    "username": connection.username,
                    "transport": connection.transport.rawValue,
                ] as [String: Any]
            }])

        case "tab.select":
            guard let identifier = request.string("id"),
                  let tab = store.tab(withID: identifier) else { return fail("No such tab.") }
            store.selectedTabID = tab.id
            ok(["tab": Self.describe(tab, workspaceName: nil)])

        case "tab.close":
            if let identifier = request.string("id") {
                guard let tab = store.tab(withID: identifier) else { return fail("No such tab.") }
                store.closeTab(tab)
            } else {
                store.closeSelectedTab()
            }
            ok()

        // MARK: Panes

        case "pane.list":
            guard let tab = store.selectedTab else { return fail("No tab is open.") }
            ok(["panes": Self.describePanes(tab.root)])

        case "pane.split":
            let direction: SplitDirection = (request.string("direction") == "vertical") ? .vertical : .horizontal
            let kind: PaneKind
            switch request.string("kind") ?? "terminal" {
            case "browser": kind = .browser
            case "files": kind = .files
            case "http": kind = .http
            default: kind = .terminal
            }
            var connectionID: UUID?
            if let identifier = request.string("connection") {
                guard let connection = settings.connection(withID: identifier) else {
                    return fail("No saved connection named \(identifier).")
                }
                connectionID = connection.id
            }
            guard let node = store.splitFocusedPane(direction, kind: kind, connection: connectionID) else {
                return ok()
            }
            // Hand back the new pane so scripts can target it deterministically.
            ok(["pane": Self.describePanes(node).first ?? [:]])

        case "pane.close":
            store.closeFocusedPane()
            ok()

        // MARK: Terminal

        case "terminal.send":
            guard settings.apiAllowTerminalInput else {
                return fail("Terminal input over the API is disabled in Settings → Security.")
            }
            guard let text = request.string("text") else { return fail("Missing \"text\".") }
            let session = request.params["session"] == nil
                ? store.focusedSession : request.string("session").flatMap { store.session(withIdentifier: $0) }
            guard let session else { return fail("No terminal session available.") }
            let payload = request.bool("newline", default: false) ? text + "\n" : text
            session.send(text: payload)
            ok(["session": session.id.uuidString])

        case "terminal.reconnect":
            let session = request.params["session"] == nil
                ? store.focusedSession : request.string("session").flatMap { store.session(withIdentifier: $0) }
            guard let session else { return fail("No terminal session available.") }
            session.reconnect()
            ok(["session": session.id.uuidString, "running": session.isRunning])

        case "terminal.capture":
            let session = request.params["session"] == nil
                ? store.focusedSession : request.string("session").flatMap { store.session(withIdentifier: $0) }
            guard let session else { return fail("No terminal session available.") }
            ok(["session": session.id.uuidString, "text": session.captureVisibleText()])

        // MARK: Browser

        case "browser.open":
            guard settings.apiAllowBrowserControl else { return fail(Self.browserDisabled) }
            let direction: SplitDirection = (request.string("direction") == "vertical") ? .vertical : .horizontal
            guard let node = store.splitFocusedPane(direction, kind: .browser),
                  let browser = node.allBrowsers().first else {
                return fail("Could not open a browser pane.")
            }
            if let url = request.string("url") {
                browser.navigate(to: url) { result in
                    if let workspace, !self.owns(browser, workspace: workspace) {
                        return fail("Browser is no longer in the credential’s workspace.")
                    }
                    switch result {
                    case .success(let final): ok(["pane": browser.id.uuidString, "url": final])
                    case .failure(let error): fail(error.localizedDescription)
                    }
                }
            } else {
                ok(["pane": browser.id.uuidString])
            }

        case "browser.newTab":
            guard settings.apiAllowBrowserControl else { return fail(Self.browserDisabled) }
            let tab = store.panelBrowserTabs.newTab()
            store.openPanel(.browser)
            if let url = request.string("url") {
                tab.navigate(to: url) { result in
                    switch result {
                    case .success(let final): ok(["pane": tab.id.uuidString, "url": final])
                    case .failure(let error): fail(error.localizedDescription)
                    }
                }
            } else {
                ok(["pane": tab.id.uuidString])
            }

        case "browser.navigate":
            withBrowser(request, fail: fail) { browser in
                guard let url = request.string("url") else { return fail("Missing \"url\".") }
                browser.navigate(to: url) { result in
                    switch result {
                    case .success(let final): ok(["pane": browser.id.uuidString, "url": final])
                    case .failure(let error): fail(error.localizedDescription)
                    }
                }
            }

        case "browser.eval":
            withBrowser(request, fail: fail) { browser in
                guard let script = request.string("script") else { return fail("Missing \"script\".") }
                browser.evaluate(script) { Self.deliver($0, ok: ok, fail: fail) }
            }

        case "browser.click":
            withBrowser(request, fail: fail) { browser in
                guard let selector = request.string("selector") else { return fail("Missing \"selector\".") }
                browser.click(selector: selector) { Self.deliver($0, ok: ok, fail: fail) }
            }

        case "browser.fill":
            withBrowser(request, fail: fail) { browser in
                guard let selector = request.string("selector"),
                      let value = request.string("value") else { return fail("Missing \"selector\" or \"value\".") }
                browser.fill(selector: selector, value: value) { Self.deliver($0, ok: ok, fail: fail) }
            }

        case "browser.text":
            withBrowser(request, fail: fail) { browser in
                browser.text(selector: request.string("selector")) { Self.deliver($0, ok: ok, fail: fail) }
            }

        case "browser.html":
            withBrowser(request, fail: fail) { browser in
                browser.html { Self.deliver($0, ok: ok, fail: fail) }
            }

        case "browser.wait":
            withBrowser(request, fail: fail) { browser in
                guard let selector = request.string("selector") else { return fail("Missing \"selector\".") }
                // No longer than any command may take, so its answer — found,
                // or not in time — comes inside the time a request waits for
                // one (`LocalAPIServer.replyTimeout`).
                let timeout = min(request.double("timeout", default: 10), LocalAPIServer.longestCommand)
                browser.waitForSelector(selector, timeout: timeout, authorized: {
                    authorized() && (workspace.map { self.owns(browser, workspace: $0) } ?? true)
                }) {
                    Self.deliver($0, ok: ok, fail: fail)
                }
            }

        case "browser.screenshot":
            withBrowser(request, fail: fail) { browser in
                browser.screenshot { result in
                    guard authorized() else { return fail("Credential is no longer authorized.") }
                    switch result {
                    case .success(let data):
                        if let path = request.string("path") {
                            let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
                            do {
                                try data.write(to: url, options: .atomic)
                                ok(["path": url.path, "bytes": data.count])
                            } catch {
                                fail(error.localizedDescription)
                            }
                        } else {
                            ok(["png": data.base64EncodedString(), "bytes": data.count])
                        }
                    case .failure(let error):
                        fail(error.localizedDescription)
                    }
                }
            }

        // MARK: Files

        case "files.list":
            let provider: FileSystemProvider
            if let identifier = request.string("connection") {
                guard let connection = settings.connection(withID: identifier) else { return fail("No such connection.") }
                provider = SFTPFileSystemProvider(connection: connection, apiAuthorization: authorized)
            } else {
                provider = LocalFileSystemProvider.shared
            }
            let path = request.string("path") ?? provider.defaultPath()
            provider.list(path, showHidden: request.bool("hidden", default: false)) { result in
                switch result {
                case .success(let listing):
                    ok([
                        "path": listing.path,
                        "items": listing.items.map { item in
                            [
                                "name": item.name,
                                "path": item.path,
                                "directory": item.isDirectory,
                                "size": item.size ?? 0,
                            ] as [String: Any]
                        },
                    ])
                case .failure(let error):
                    fail(error.localizedDescription)
                }
            }

        default:
            fail("Unknown command \"\(request.command)\". Try \"help\".")
        }
    }

    // MARK: Helpers

    private static let browserDisabled = "Browser control over the API is disabled in Settings → Security."

    /// Resolves the browser a command targets: an explicit pane id, else the
    /// first browser pane in the current tab, else the panel's active tab.
    ///
    /// The panel is tabbed, so "panel" means whichever tab is in front. With
    /// no tab open there is nothing to drive, and saying so beats silently
    /// creating one behind the user's back.
    private func withBrowser(
        _ request: APIRequest,
        fail: @escaping (String) -> Void,
        body: (BrowserModel) -> Void
    ) {
        guard settings.apiAllowBrowserControl else {
            fail(Self.browserDisabled)
            return
        }
        if let identifier = request.string("pane") {
            if identifier == "panel" {
                guard let active = store.panelBrowserTabs.active else {
                    fail(Self.noPanelTab)
                    return
                }
                body(active)
                return
            }
            guard let browser = store.browser(withIdentifier: identifier) else {
                fail("No browser pane with id \(identifier).")
                return
            }
            body(browser)
            return
        }
        if let browser = store.selectedTab?.root.allBrowsers().first {
            body(browser)
            return
        }
        guard let active = store.panelBrowserTabs.active else {
            fail(Self.noPanelTab)
            return
        }
        body(active)
    }

    private static let noPanelTab =
        "No browser tab is open. Open the browser panel or call browser.newTab first."


    private static func deliver(
        _ result: Result<String, Error>,
        ok: ([String: Any]) -> Void,
        fail: (String) -> Void
    ) {
        switch result {
        case .success(let value): ok(["value": value])
        case .failure(let error): fail(error.localizedDescription)
        }
    }

    private static func describe(_ workspace: Workspace) -> [String: Any] {
        [
            "id": workspace.id.uuidString,
            "name": workspace.name,
            "tabs": workspace.tabs.map { describe($0, workspaceName: workspace.name) },
        ]
    }

    private static func describe(_ tab: WorkspaceTab, workspaceName: String?) -> [String: Any] {
        var payload: [String: Any] = [
            "id": tab.id.uuidString,
            "title": tab.displayName,
        ]
        if let workspaceName { payload["workspace"] = workspaceName }
        if let session = tab.primarySession {
            payload["session"] = session.id.uuidString
            payload["directory"] = session.currentDirectory
            payload["running"] = session.isRunning
            payload["remote"] = session.isRemote
            if let branch = session.gitBranch { payload["branch"] = branch }
            if let error = session.launchError { payload["error"] = error }
        }
        return payload
    }

    private static func describePanes(_ node: PaneNode) -> [[String: Any]] {
        switch node.content {
        case .terminal(let session):
            return [[
                "kind": "terminal",
                "id": session.id.uuidString,
                "directory": session.currentDirectory,
                "running": session.isRunning,
                "remote": session.isRemote,
            ]]
        case .browser(let browser):
            return [[
                "kind": "browser",
                "id": browser.id.uuidString,
                "url": browser.urlText,
                "title": browser.pageTitle,
            ]]
        case .files(let files):
            return [[
                "kind": "files",
                "id": files.id.uuidString,
                "path": files.directory,
                "remote": files.isRemote,
            ]]
        case .http(let client):
            return [[
                "kind": "http",
                "id": client.id.uuidString,
                "url": client.urlText,
                "method": client.method.rawValue,
            ]]
        case .split(let direction, let children):
            return children.flatMap { child -> [[String: Any]] in
                describePanes(child).map { pane in
                    var copy = pane
                    copy["split"] = direction.rawValue
                    return copy
                }
            }
        }
    }
}
