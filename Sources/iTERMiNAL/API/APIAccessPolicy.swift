import Foundation

struct APIGrant: Codable, Identifiable {
    let id: UUID
    let label: String
    let commands: Set<String>
    let workspace: UUID?
    let issuedAt: Date
    let expiresAt: Date

    func isValid(at now: Date) -> Bool {
        issuedAt <= now && now < expiresAt
    }
}

enum APIAccessPolicy {
    static let discovery: Set<String> = ["help", "ping", "app.info"]
    static let globalOnly: Set<String> = [
        "workspace.create", "connection.list", "host.exec", "browser.newTab",
        "files.list", "automation.list", "automation.setEnabled", "data.open",
    ]

    static func permits(
        _ command: String, commands: Set<String>, workspace: UUID?,
        terminalInput: Bool, browserControl: Bool
    ) -> Bool {
        guard commands.contains(command) else { return false }
        if workspace != nil && globalOnly.contains(command) { return false }
        if command == "terminal.send" && !terminalInput { return false }
        if command.hasPrefix("browser.") && !browserControl { return false }
        return true
    }

    static func matches(_ expected: String, _ provided: String) -> Bool {
        let a = Array(expected.utf8)
        let b = Array(provided.utf8)
        guard a.count == b.count else { return false }
        var difference: UInt8 = 0
        for i in a.indices { difference |= a[i] ^ b[i] }
        return difference == 0
    }
}
