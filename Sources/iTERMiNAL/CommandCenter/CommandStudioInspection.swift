import SwiftUI

/// Pipe endpoints and the supported redirections, without predicting which branches will run.
struct StudioStreams: View {
    let explanation: CommandExplainer.Explanation
    let theme: Theme

    var body: some View {
        let stages = explanation.stages
        if stages.contains(where: { $0.commandWord != nil || !$0.redirects.isEmpty }) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Stream routing").font(.headline).accessibilityAddTraits(.isHeader)
                if explanation.effects.coverage != .checked {
                    Text("Routing shown for recognized syntax. Other routing may be unresolved.")
                        .foregroundStyle(theme.textSecondary)
                }
                ForEach(stages, id: \.index) { stage in
                    let paths = StreamRoutes(explanation: explanation, stage: stage, count: stages.count)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("\(stage.index + 1). \(stage.command ?? "Unresolved command")")
                            .font(.system(.body, design: .monospaced))
                        lane("stdin", endpoint: paths.input, incoming: true)
                        lane("stdout", endpoint: paths.output)
                        lane("stderr", endpoint: paths.error)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.background, in: RoundedRectangle(cornerRadius: 8))
                }
            }
            .foregroundStyle(theme.textPrimary)
        }
    }

    private func lane(_ name: String, endpoint: String, incoming: Bool = false) -> some View {
        HStack(spacing: 6) {
            Text(name).font(.system(.caption, design: .monospaced)).frame(width: 46, alignment: .leading)
            Image(systemName: incoming ? "arrow.left" : "arrow.right").accessibilityHidden(true)
            Text(endpoint).fixedSize(horizontal: false, vertical: true)
        }
        .font(.caption)
        .foregroundStyle(theme.textSecondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) \(incoming ? "from" : "to") \(endpoint)")
    }
}

/// Where one step's input, output and errors go, read from the line's pipes and redirects.
struct StreamRoutes {
    var input: String
    var output: String
    var error: String

    /// `offset` is how many steps come before this pipeline, so that the numbers
    /// match the ones on its boxes.
    init(explanation: CommandExplainer.Explanation, stage: CommandExplainer.Stage, count: Int, offset: Int = 0) {
        let links = explanation.links
        let previous = stage.index > 0 && links.indices.contains(stage.index - 1) ? links[stage.index - 1].op : ""
        let next = links.indices.contains(stage.index) ? links[stage.index].op : ""
        let pipeInput = ["|", "|&"].contains(previous)
        let pipeOutput = ["|", "|&"].contains(next) && stage.index + 1 < count
        var input = pipeInput ? "pipe from step \(stage.index - offset)" : "inherited input"
        var output = pipeOutput ? "pipe to step \(stage.index + 2 - offset)" : "inherited output"
        var error = "inherited error stream"
        var inputSources = pipeInput ? 1 : 0
        var outputSinks = pipeOutput ? 1 : 0
        var errorSinks = 0
        var copiesOutput = false
        for redirect in stage.redirects {
            let target: String
            if let word = redirect.word, !redirect.missing, !CommandExplainer.isPlaceholder(word.value),
               word.raw.rangeOfCharacter(from: CharacterSet(charactersIn: "$`*?~[]{}()")) == nil {
                target = word.value + (redirect.op.contains(">>") ? " (append)" : "")
            } else {
                target = "unresolved destination"
            }
            switch redirect.op {
            case "<":
                input = target
                inputSources += 1
            case ">", ">>":
                output = target
                outputSinks += 1
            case "2>", "2>>":
                error = target
                errorSinks += 1
                copiesOutput = false
            case "&>", "&>>":
                output = target
                error = target
                outputSinks += 1
                errorSinks += 1
                copiesOutput = false
            case "2>&1":
                error = output
                errorSinks += 1
                copiesOutput = true
            default: break
            }
        }
        // zsh can combine several sources or sinks for one stream. Other shells
        // typically keep the last one, so a single route would be misleading.
        if inputSources > 1 { input = "unresolved · pipe or multiple input redirects" }
        if outputSinks > 1 { output = "unresolved · pipe or multiple output redirects" }
        if errorSinks > 1 || (copiesOutput && outputSinks > 1) {
            error = "unresolved · multiple redirects"
        }
        if next == "|&" {
            // Shells differ in their handling of this operator with explicit redirects.
            error = stage.redirects.isEmpty && stage.index + 1 < count ? output : "unresolved pipe/redirect order"
        }
        self.input = input
        self.output = output
        self.error = error
    }
}

/// The same routes on one line, for the foot of a step's output box. What the
/// shell already does is quiet; a pipe says which step, and a redirect stands out.
struct StreamRouteLine: View {
    let routes: StreamRoutes
    let theme: Theme

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: PanelMetrics.section) { lanes }.fixedSize()
            VStack(alignment: .leading, spacing: 2) { lanes }
        }
        .font(.system(size: 11))
    }

    @ViewBuilder
    private var lanes: some View {
        lane("stdin", routes.input, incoming: true)
        lane("stdout", routes.output)
        lane("stderr", routes.error)
    }

    private func lane(_ name: String, _ endpoint: String, incoming: Bool = false) -> some View {
        let inherited = endpoint.hasPrefix("inherited")
        let piped = endpoint.hasPrefix("pipe ")
        let short = inherited ? "inherited"
            : piped ? String(endpoint.drop { $0 != "s" }) : endpoint
        return HStack(spacing: PanelMetrics.iconGap) {
            Text(name).font(.system(size: 11, design: .monospaced))
            Image(systemName: incoming ? "arrow.left" : "arrow.right")
                .font(.system(size: 9))
                .foregroundStyle(inherited ? theme.textSecondary : Color.ink(.redirect))
            Text(short)
                .foregroundStyle(inherited || piped ? theme.textSecondary : theme.textPrimary)
                .fontWeight(inherited || piped ? .regular : .semibold)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(theme.textSecondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) \(incoming ? "from" : "to") \(endpoint)")
    }
}

enum StudioTarget: String, CaseIterable {
    case bsd = "macOS · BSD / system tools"
    case gnu = "Linux · GNU / Debian tools"
    case busyBox = "Linux · BusyBox"

    func matches(_ variant: CommandVariant) -> Bool {
        let implementation = variant.implementation?.lowercased() ?? ""
        switch self {
        case .bsd:
            return variant.operatingSystem == "macOS"
                && ["bsd ", "macos bundled "].contains(where: implementation.hasPrefix)
        case .gnu:
            return variant.operatingSystem == "Linux"
                && ["gnu ", "debian "].contains(where: implementation.hasPrefix)
        case .busyBox:
            return variant.operatingSystem == "Linux" && implementation.hasPrefix("busybox ")
        }
    }

    func compatibility(for stage: CommandExplainer.Stage, variant: CommandVariant?) -> [String] {
        let uses = stage.uses.filter { !$0.synthetic || $0.shorthand }.map { use in
            (use.typed, use.value)
        }
        let unknowns: [(String, String?)] = stage.unknown.map { token in
            let parts = token.value.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            return (String(parts.first ?? ""), parts.count == 2 ? String(parts[1]) : nil)
        }
        var seen: Set<String> = []
        return (uses + unknowns).compactMap { flag, value in
            if let value {
                let key = "\(flag)=\(value)"
                if let finding = variant?.flagFindings[key] {
                    guard seen.insert(key).inserted else { return nil }
                    return "\(key) · \(finding)"
                }
            }
            guard seen.insert(flag).inserted else { return nil }
            let finding = variant?.flagFinding(flag) ?? "Compatibility unverified for this target"
            return "\(flag) · \(finding)"
        }
    }
}

struct StudioComparison: View {
    let stages: [CommandExplainer.Stage]
    let theme: Theme
    @State private var linux = StudioTarget.gnu

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Target comparison").font(.headline).accessibilityAddTraits(.isHeader)
            PanelChoice(title: "Linux target",
                        options: [PanelChoiceOption(value: StudioTarget.gnu, label: "GNU / Debian"),
                                  PanelChoiceOption(value: StudioTarget.busyBox, label: "BusyBox")],
                        selection: $linux)
            ForEach(stages, id: \.index) { stage in
                VStack(alignment: .leading, spacing: 6) {
                    Text("Step \(stage.index + 1) · \(stage.command ?? "Unresolved command")")
                        .font(.system(.body, design: .monospaced))
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .top, spacing: 10) {
                            target(.bsd, stage: stage).frame(minWidth: 190)
                            target(linux, stage: stage).frame(minWidth: 190)
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            target(.bsd, stage: stage)
                            target(linux, stage: stage)
                        }
                    }
                }
            }
        }
        .foregroundStyle(theme.textPrimary)
    }

    private func target(_ target: StudioTarget, stage: CommandExplainer.Stage) -> some View {
        let variant = stage.spec?.variants.first(where: target.matches)
        return VStack(alignment: .leading, spacing: 4) {
            Text(target.rawValue).font(.subheadline.weight(.semibold))
            if let variant {
                Text(variant.implementation ?? "Implementation unknown")
                Text("Tested release · \(variant.testedRelease ?? "Unknown")")
                if let minimum = variant.minimumVersion { Text("Minimum documented version · \(minimum)") }
                if let maximum = variant.maximumVersion { Text("Maximum documented version · \(maximum)") }
                if let date = variant.verificationDate { Text("Verified · \(date)") }
                if let revision = variant.sourceRevision {
                    Text("Source revision · \(revision)").textSelection(.enabled)
                }
                Text(variant.source).foregroundStyle(theme.textSecondary).textSelection(.enabled)
                variantBehavior(variant.behavior)
            } else {
                Text("Implementation and version unverified").foregroundStyle(theme.textSecondary)
            }
            ForEach(Array(target.compatibility(for: stage, variant: variant).enumerated()), id: \.offset) { _, finding in
                Text(finding).fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(.caption)
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 8))
    }

    @ViewBuilder
    private func variantBehavior(_ behavior: CommandBehavior) -> some View {
        ForEach(CommandBehavior.Stream.allCases, id: \.rawValue) { stream in
            ForEach(Array((behavior.streams[stream] ?? []).enumerated()), id: \.offset) { _, reading in
                Text("\(stream.rawValue) · \(reading.format.rawValue)\(reading.condition.map { " · " + $0 } ?? "")")
            }
        }
        ForEach(CommandBehavior.Effect.allCases, id: \.rawValue) { effect in
            if let reading = behavior.effects[effect] {
                Text("\(effect.rawValue.capitalized) · \(reading.occurrence.rawValue)\(reading.detail.map { " · " + $0 } ?? "")")
            }
        }
        if let access = behavior.access {
            Text("Access · \(access.level.rawValue)\(access.detail.map { " · " + $0 } ?? "")")
        }
    }
}

/// Resolve executables against the selected local session's reported directory and PATH.
struct StudioPrerequisites: View {
    let stages: [CommandExplainer.Stage]
    let session: TerminalSession?
    let theme: Theme

    var body: some View {
        if let session {
            StudioSessionPrerequisites(stages: stages, session: session, theme: theme)
        } else {
            Text("Focus a terminal to check its executables.")
                .font(.caption).foregroundStyle(theme.textSecondary)
        }
    }
}

private struct StudioSessionPrerequisites: View {
    let stages: [CommandExplainer.Stage]
    @ObservedObject var session: TerminalSession
    let theme: Theme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Session prerequisites").font(.headline).accessibilityAddTraits(.isHeader)
            Text(session.isRemote
                 ? "Remote executables are unchecked."
                 : "Checks executables using the focused session’s reported directory and PATH.")
                .font(.caption).foregroundStyle(theme.textSecondary)
            ForEach(stages, id: \.index) { stage in
                let name = stage.commandWord?.value
                Text("Step \(stage.index + 1) · \(name ?? "Unresolved executable")")
                    .font(.system(.caption, design: .monospaced))
                if let word = stage.commandWord, !stage.commandIsPlaceholder, stage.prefixes.isEmpty,
                   !stage.assigns.contains(where: { $0.value.hasPrefix("PATH=") }),
                   word.raw.rangeOfCharacter(from: CharacterSet(charactersIn: "$`*?~[]{}()")) == nil {
                    Text(inspection(word.value)).font(.caption)
                } else {
                    Text("Executable resolution unchecked").font(.caption)
                }
                if let nested = stage.spec?.runsAt, stage.positional.count >= nested, nested > 0 {
                    let word = stage.positional[nested - 1]
                    let result = stage.command == "ssh" || CommandExplainer.isPlaceholder(word.value)
                        || word.raw.rangeOfCharacter(from: CharacterSet(charactersIn: "$`*?~[]{}()")) != nil
                        ? "Location or name unchecked"
                        : inspection(word.value, nested: true)
                    Text("Invoked command \(word.value) · \(result)").font(.caption)
                }
            }
            Text("Package prerequisites beyond the listed executables are unknown.")
                .font(.caption).foregroundStyle(theme.textSecondary)
        }
    }

    private func inspection(_ name: String, nested: Bool = false) -> String {
        guard !session.isRemote else { return "Unchecked for remote session" }
        guard !name.isEmpty, !name.contains("\0") else { return "Executable resolution unchecked" }
        if !nested, session.reportsCommandHistory, CommandResolver.isBuiltin(name) {
            return "Known zsh builtin · active definition unchecked"
        }
        let fs = LocalPathFileSystem()
        let directory = session.currentDirectory as NSString
        let candidate: String?
        if name.contains("/") {
            candidate = name.hasPrefix("/") ? name : directory.appendingPathComponent(name)
        } else {
            guard let path = session.livePath else { return "Unchecked · session PATH unavailable" }
            let resolved = path.components(separatedBy: ":").map { folder in
                folder.hasPrefix("/") ? folder : directory.appendingPathComponent(folder)
            }.joined(separator: ":")
            candidate = PathAnalysis.which(name, in: resolved, fs: fs, toolsFolder: BundledCommand.directory?.path).first?.path
        }
        guard let candidate, fs.kind(of: candidate) == .executable else {
            return "Executable missing on the checked paths · aliases and functions unchecked"
        }
        let bundled = BundledCommand.allCases.first { $0.bundledURL?.path == candidate }
        return "\(candidate) · installed version \(bundled?.bundledVersion ?? "unknown")"
    }
}
