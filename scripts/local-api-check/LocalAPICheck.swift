import AppKit
import Foundation
import Security

/// Copied into a disposable build by the test runner.
final class LocalAPICheck {
    static let shared = LocalAPICheck()
    private var timer: Timer?
    private var profile: URL!

    func start() {
        guard let path = ProcessInfo.processInfo.environment["ITERMINAL_API_TEST_PROFILE"],
              let home = ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"],
              URL(fileURLWithPath: home).resolvingSymlinksInPath() == URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath(),
              Bundle.main.bundleIdentifier == "com.jupiterjvck.iterminal.apitest" else { return }
        profile = URL(fileURLWithPath: path, isDirectory: true)
        let timer = Timer(timeInterval: 0.05, repeats: true) { _ in self.poll() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func poll() {
        let req = profile.appendingPathComponent("request.json")
        guard let bytes = try? Data(contentsOf: req),
              let input = (try? JSONSerialization.jsonObject(with: bytes)) as? [String: String],
              let action = input["action"] else { return }
        try? FileManager.default.removeItem(at: req)
        do {
            let response = try act(action, input)
            let data = try JSONSerialization.data(withJSONObject: response)
            try data.write(to: profile.appendingPathComponent("response.json"), options: .atomic)
        } catch {
            fail(error.localizedDescription)
        }
    }

    private func act(_ action: String, _ input: [String: String]) throws -> [String: Any] {
        let settings = AppSettings.shared
        let access = APIAccess.shared
        let store = WorkspaceStore.shared
        switch action {
        case "setup":
            let a = store.selectedTab!
            let first = store.workspace(containingTab: a.id)!
            store.newWorkspace(named: "API Test Other Space")
            let b = store.selectedTab!
            let second = store.workspace(containingTab: b.id)!
            precondition(first.id != second.id)
            store.selectedTabID = a.id
            let commands: Set<String> = [
                "help", "ping", "app.info", "workspace.list", "tab.list", "tab.create", "tab.select", "tab.close",
                "pane.list", "pane.split", "pane.close", "terminal.capture", "terminal.send", "subscribe", "unsubscribe",
                "browser.open", "browser.navigate", "browser.screenshot", "browser.wait",
            ]
            let firstGrant = try issue("Workspace Client", commands, first.id)
            let secondGrant = try issue("Second Client", ["ping", "tab.list", "subscribe"], second.id)
            let expiry = try issue("Expiry Client", ["ping", "subscribe"], first.id)
            let globals = try issue("Global Client", ["ping", "host.exec", "files.list"], nil)
            settings.automationRules = [
                AutomationRule(name: "Native API fixture", trigger: .schedule(.every(minutes: 5)), action: .notify)
            ]
            AutomationEngine.shared.applyEmergencyStop()
            store.saveNow()
            return ["workspaceA": first.id.uuidString, "workspaceB": second.id.uuidString,
                    "tabA": a.id.uuidString, "tabB": b.id.uuidString,
                    "sessionA": a.primarySession!.id.uuidString, "sessionB": b.primarySession!.id.uuidString,
                    "first": firstGrant, "second": secondGrant, "expiry": expiry, "global": globals]
        case "newAppOnlyGrant":
            return try issue("App Only", ["ping"], nil, appOnly: true)
        case "newClockGrant":
            return try issue("Wall Clock Client", ["ping", "subscribe"], nil)
        case "enable":
            settings.localAPIEnabled = true
        case "disable":
            settings.localAPIEnabled = false
        case "allowTerminal":
            settings.apiAllowTerminalInput = true
        case "allowBrowser":
            settings.apiAllowBrowserControl = true
        case "mirror":
            settings.apiWriteTokenMirror = input["value"] == "on"
        case "sharedAccess":
            settings.apiAllowSharedControl = input["value"] == "on"
        case "rotate":
            return ["ok": access.regenerateShared()]
        case "shared":
            return ["token": access.sharedToken() ?? ""]
        case "disconnect":
            let id = try UUID(uuidString: input["id"] ?? "").unwrap()
            access.revoke(id)
        case "stop":
            access.emergencyStop()
        case "resume":
            access.resumeAfterStop()
        case "advanceWall":
            APITestClock.wallOffset = Double(input["seconds"] ?? "") ?? 0
            NotificationCenter.default.post(name: .NSSystemClockDidChange, object: nil)
        case "advanceMonotonic":
            APITestClock.monotonicOffset = Double(input["seconds"] ?? "") ?? 0
            NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.didWakeNotification, object: nil)
        case "status":
            return ["enabled": settings.localAPIEnabled, "stopped": settings.apiEmergencyStopped,
                    "running": LocalAPIServer.shared.isRunning, "status": access.status ?? "",
                    "socket": LocalAPIServer.shared.socketPath,
                    "clients": access.clients.count, "inFlight": APIRouter.shared.inFlightCount,
                    "tabs": store.workspaces.flatMap(\.tabs).count,
                    "automationSchedules": AutomationEngine.shared.nextFires.count,
                    "activity": access.activity.map {
                        ["command": $0.command, "client": $0.client, "decision": $0.decision]
                    }]
        case "quit":
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(250)) { NSApp.terminate(nil) }
        case "cleanup":
            for grant in access.grants { access.revoke(grant.id) }
            _ = KeychainStore.delete(KeychainStore.apiSharedAccount)
            APITestClock.defaults.removePersistentDomain(forName: KeychainStore.service)
        default:
            throw Failure()
        }
        return ["ok": true]
    }

    private func issue(_ label: String, _ commands: Set<String>, _ workspace: UUID?, appOnly: Bool = false) throws -> [String: String] {
        KeychainStore.testAppOnly = appOnly
        defer { KeychainStore.testAppOnly = false }
        let grant = try APIAccess.shared.issue(label: label, commands: commands, workspace: workspace, lifetime: 600).unwrap()
        let account = KeychainStore.apiClientAccount(grant.id)
        let token = try KeychainStore.get(account, allowInteraction: false).unwrap()
        return ["id": grant.id.uuidString, "token": token]
    }

    private func fail(_ message: String) {
        let out = profile.appendingPathComponent("fixture-error.txt")
        try? message.write(to: out, atomically: true, encoding: .utf8)
    }
}

private struct Failure: Error {}
private extension Optional {
    func unwrap() throws -> Wrapped {
        guard let self else { throw Failure() }
        return self
    }
}

// Installed only in the disposable test build. This allows tests to exercise
// clock changes and wake handling without changing the Mac's actual clocks.
enum APITestClock {
    static let defaults = UserDefaults(suiteName: KeychainStore.service)!
    static var wallOffset: TimeInterval = 0
    static var monotonicOffset: TimeInterval = 0
    static var wall: Date { Date().addingTimeInterval(wallOffset) }
    static var monotonic: ContinuousClock.Instant { ContinuousClock.now + .seconds(monotonicOffset) }
}
