import Foundation

/// The Containers panel's reading of an engine's own command-line tool: Docker
/// (Docker Desktop, Colima, OrbStack), Podman and nerdctl. What `ps` prints is
/// read into one shape; the commands the panel runs are built here as argument
/// lists, never as shell text. Foundation only, so it is checked off a Mac
/// against output captured from each tool. See docs/design/containers-panel.md.
enum ContainerEngine: String, CaseIterable, Equatable {
    case docker, podman, nerdctl

    var title: String {
        switch self {
        case .docker: return "Docker"
        case .podman: return "Podman"
        case .nerdctl: return "nerdctl"
        }
    }

    /// Where its tool may be, beyond the usual folders and PATH, which a
    /// Finder-launched app gets only the bare minimum of. `home` is the
    /// person's home folder.
    func extraCandidates(home: String) -> [String] {
        switch self {
        case .docker:
            return ["\(home)/.orbstack/bin/docker", "/Applications/Docker.app/Contents/Resources/bin/docker",
                    "\(home)/.rd/bin/docker", "\(home)/.docker/bin/docker"]
        case .podman: return ["/opt/podman/bin/podman"]
        case .nerdctl: return ["\(home)/.rd/bin/nerdctl"]
        }
    }

    /// Every container, stopped ones too, as the tool's JSON.
    var listArguments: [String] {
        switch self {
        case .docker, .nerdctl: return ["ps", "-a", "--no-trunc", "--format", "{{json .}}"]
        case .podman: return ["ps", "-a", "--format", "json"]
        }
    }

    /// Container events, one JSON object a line, for as long as it runs.
    var eventArguments: [String] {
        switch self {
        case .docker, .nerdctl: return ["events", "--filter", "type=container", "--format", "{{json .}}"]
        case .podman: return ["events", "--filter", "type=container", "--format", "json"]
        }
    }

    func list(_ output: String) -> [Container] {
        switch self {
        case .docker, .nerdctl: return ContainerListing.parseLines(output)
        case .podman: return ContainerListing.parsePodman(output)
        }
    }
}

struct Container: Equatable, Identifiable {
    enum State: Equatable {
        case running, paused, restarting, created, removing, dead
        case exited(code: Int?)
        case unknown(String)

        var isRunning: Bool { self == .running }

        var label: String {
            switch self {
            case .running: return "running"
            case .paused: return "paused"
            case .restarting: return "restarting"
            case .created: return "created"
            case .removing: return "removing"
            case .dead: return "dead"
            case .exited(let code): return code.map { "exited (\($0))" } ?? "exited"
            case .unknown(let text): return text
            }
        }
    }

    struct Port: Equatable {
        var hostIP: String?
        var hostPort: Int?
        let containerPort: Int
        let proto: String

        /// `8080 → 80/tcp`, or `80/tcp` when it is not published.
        var text: String {
            guard let hostPort else { return "\(containerPort)/\(proto)" }
            return "\(hostPort) → \(containerPort)/\(proto)"
        }
    }

    let id: String
    let name: String
    let image: String
    let state: State
    /// The tool's own words: "Up 2 hours", "Exited (1) 3 minutes ago".
    let status: String
    var ports: [Port] = []
    var labels: [String: String] = [:]

    var project: String? { labels["com.docker.compose.project"] }
    var service: String? { labels["com.docker.compose.service"] }

    /// Published ports, one per host port, for the chips that open them.
    var publishedPorts: [Port] {
        var seen: Set<Int> = []
        return ports.filter { port in port.hostPort.map { seen.insert($0).inserted } ?? false }
    }
}

enum ContainerListing {
    // MARK: Reading

    /// Docker's and nerdctl's `--format '{{json .}}'`: one object a line.
    static func parseLines(_ output: String) -> [Container] {
        output.split(whereSeparator: \.isNewline).compactMap { line in
            guard let data = line.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
            let id = (object["ID"] as? String) ?? (object["Id"] as? String) ?? ""
            guard isContainerID(id.lowercased()) || isShortID(id.lowercased()) else { return nil }
            let names = (object["Names"] as? String) ?? ""
            let status = (object["Status"] as? String) ?? ""
            let stateText = (object["State"] as? String) ?? ""
            return Container(
                id: id.lowercased(),
                name: names.split(separator: ",").first.map(String.init) ?? id,
                image: (object["Image"] as? String) ?? "",
                state: state(stateText.isEmpty ? status : stateText, status: status),
                status: status,
                ports: ports(fromText: (object["Ports"] as? String) ?? ""),
                labels: labels(fromText: (object["Labels"] as? String) ?? "")
            )
        }
    }

    /// Podman's `--format json`: one array of objects.
    static func parsePodman(_ output: String) -> [Container] {
        guard let data = output.data(using: .utf8),
              let array = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return array.compactMap { object in
            let id = ((object["Id"] as? String) ?? (object["ID"] as? String) ?? "").lowercased()
            guard isContainerID(id) || isShortID(id) else { return nil }
            let names = (object["Names"] as? [String]) ?? []
            let status = (object["Status"] as? String) ?? ""
            var ports: [Container.Port] = []
            for entry in (object["Ports"] as? [[String: Any]]) ?? [] {
                guard let inside = number(entry["container_port"]) else { continue }
                let host = number(entry["host_port"])
                let count = max(1, number(entry["range"]) ?? 1)
                for offset in 0..<min(count, 64) {
                    ports.append(Container.Port(
                        hostIP: (entry["host_ip"] as? String).flatMap { $0.isEmpty ? nil : $0 },
                        hostPort: host.map { $0 + offset },
                        containerPort: inside + offset,
                        proto: (entry["protocol"] as? String) ?? "tcp"
                    ))
                }
            }
            let labels = (object["Labels"] as? [String: String]) ?? [:]
            return Container(
                id: id,
                name: names.first ?? id,
                image: (object["Image"] as? String) ?? "",
                state: state((object["State"] as? String) ?? status, status: status),
                status: status,
                ports: ports,
                labels: labels
            )
        }
    }

    private static func number(_ value: Any?) -> Int? {
        if let int = value as? Int { return int }
        if let text = value as? String { return Int(text) }
        if let number = value as? NSNumber { return number.intValue }
        return nil
    }

    /// The state from its word (`running`, `exited`…) or, where a tool gives
    /// none, from the status line ("Up…", "Exited (1)…").
    static func state(_ word: String, status: String) -> Container.State {
        let lower = word.lowercased()
        let code: Int? = {
            guard let open = status.firstIndex(of: "("), let close = status[open...].firstIndex(of: ")") else { return nil }
            return Int(status[status.index(after: open)..<close])
        }()
        switch lower {
        case "running": return .running
        case "paused": return .paused
        case "restarting": return .restarting
        case "created": return .created
        case "removing": return .removing
        case "dead": return .dead
        case "exited", "stopped": return .exited(code: code)
        default: break
        }
        if lower.hasPrefix("up") { return lower.contains("paused") ? .paused : .running }
        if lower.hasPrefix("exited") { return .exited(code: code) }
        if lower.hasPrefix("created") { return .created }
        if lower.hasPrefix("restarting") { return .restarting }
        return .unknown(word)
    }

    /// `0.0.0.0:8080->80/tcp, :::8080->80/tcp, 443/tcp, 0.0.0.0:6000-6001->6000-6001/udp`.
    static func ports(fromText text: String) -> [Container.Port] {
        var out: [Container.Port] = []
        for piece in text.split(separator: ",").map({ $0.trimmingCharacters(in: .whitespaces) }) where !piece.isEmpty {
            let halves = piece.components(separatedBy: "->")
            let target = halves.last ?? ""
            let slash = target.split(separator: "/")
            let proto = slash.count > 1 ? String(slash[1]) : "tcp"
            guard let inside = range(String(slash.first ?? "")) else { continue }
            var hostIP: String?
            var host: ClosedRange<Int>?
            if halves.count == 2 {
                let published = halves[0]
                guard let colon = published.lastIndex(of: ":") else { continue }
                hostIP = String(published[..<colon])
                host = range(String(published[published.index(after: colon)...]))
            }
            for (offset, port) in inside.enumerated() where offset < 64 {
                out.append(Container.Port(
                    hostIP: hostIP.flatMap { $0.isEmpty ? nil : $0 },
                    hostPort: host.map { $0.lowerBound + offset },
                    containerPort: port,
                    proto: proto
                ))
            }
        }
        return out
    }

    /// `80` or `6000-6001`.
    private static func range(_ text: String) -> ClosedRange<Int>? {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard let first = parts.first, (0...65535).contains(first) else { return nil }
        let last = parts.count > 1 ? parts[1] : first
        guard last >= first, last <= 65535 else { return nil }
        return first...last
    }

    /// `a=1,b=2,c=x,y`: a piece with no `=` belongs to the value before it, which
    /// had a comma in it.
    static func labels(fromText text: String) -> [String: String] {
        var out: [String: String] = [:]
        var lastKey: String?
        for piece in text.split(separator: ",", omittingEmptySubsequences: false) {
            if let equals = piece.firstIndex(of: "=") {
                let key = String(piece[..<equals])
                out[key] = String(piece[piece.index(after: equals)...])
                lastKey = key
            } else if let key = lastKey {
                out[key, default: ""] += "," + piece
            }
        }
        return out
    }

    // MARK: Grouping

    /// Compose projects, by name, then the containers in no project — running
    /// ones first in each.
    static func groups(_ containers: [Container]) -> [(project: String?, containers: [Container])] {
        func sorted(_ list: [Container]) -> [Container] {
            list.sorted { a, b in
                if a.state.isRunning != b.state.isRunning { return a.state.isRunning }
                return a.name.localizedStandardCompare(b.name) == .orderedAscending
            }
        }
        let byProject = Dictionary(grouping: containers.filter { $0.project != nil }) { $0.project! }
        var out = byProject.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.map { ($0 as String?, sorted(byProject[$0]!)) }
        let loose = containers.filter { $0.project == nil }
        if !loose.isEmpty { out.append((nil, sorted(loose))) }
        return out
    }

    // MARK: Commands

    /// A full container ID: 64 lowercase hex characters.
    static func isContainerID(_ id: String) -> Bool {
        id.count == 64 && id.allSatisfy { $0.isHexDigit && !$0.isUppercase }
    }

    /// A shortened one, as nerdctl prints by default: 12 to 63.
    static func isShortID(_ id: String) -> Bool {
        (12..<64).contains(id.count) && id.allSatisfy { $0.isHexDigit && !$0.isUppercase }
    }

    enum Action: String, CaseIterable {
        case start, stop, restart, pause, unpause, remove

        var title: String {
            switch self {
            case .start: return "Start"
            case .stop: return "Stop"
            case .restart: return "Restart"
            case .pause: return "Pause"
            case .unpause: return "Resume"
            case .remove: return "Remove"
            }
        }
    }

    /// The arguments for `action` on a container, by its ID — nil for an ID that
    /// is not one. `remove` never forces: a running container is refused by the
    /// tool itself.
    static func arguments(_ action: Action, id: String) -> [String]? {
        guard isContainerID(id) || isShortID(id) else { return nil }
        switch action {
        case .remove: return ["rm", id]
        default: return [action.rawValue, id]
        }
    }

    /// `docker compose -p <project> stop` and the like, for a whole project.
    /// Nil for a project name Compose would not have made: lower-case letters,
    /// digits, dashes and underscores.
    static func composeArguments(_ action: Action, project: String) -> [String]? {
        guard action == .start || action == .stop || action == .restart,
              !project.isEmpty, project.allSatisfy({ ($0.isLetter && $0.isLowercase) || $0.isNumber || $0 == "-" || $0 == "_" }) else { return nil }
        return ["compose", "-p", project, action.rawValue]
    }

    /// What a new tab types and runs to open a shell in a container: the tool,
    /// shell-quoted, then the ID — which has been checked to be hex, so nothing
    /// a container's creator chose, such as its name, is ever part of it.
    static func shellLine(binary: String, id: String) -> String? {
        guard isContainerID(id) || isShortID(id), binary.hasPrefix("/") else { return nil }
        return "\(RemoteProblem.shellQuoted(binary)) exec -it \(id) sh -c 'command -v bash >/dev/null && exec bash || exec sh'"
    }

    /// What a new tab types and runs to follow a container's log, by ID as above.
    static func logsLine(binary: String, id: String) -> String? {
        guard isContainerID(id) || isShortID(id), binary.hasPrefix("/") else { return nil }
        return "\(RemoteProblem.shellQuoted(binary)) logs -f --tail 500 \(id)"
    }

    /// Whether the tool's error says its daemon is not reachable.
    static func isNotRunning(_ message: String) -> Bool {
        let lower = message.lowercased()
        return lower.contains("cannot connect to the docker daemon") || lower.contains("is the docker daemon running")
            || lower.contains("cannot connect to podman") || lower.contains("connection refused")
            || lower.contains("no such file or directory") && lower.contains(".sock")
    }
}
