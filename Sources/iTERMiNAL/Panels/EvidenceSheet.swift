import AppKit
import SwiftUI

struct EvidenceSheet: View {
    @ObservedObject var model: BytesViewerModel
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: WorkspaceStore
    @State private var actor = ""
    @State private var recipient = ""
    @State private var includeAttributeValues = false
    @State private var job: ParseCancellation?
    @State private var progress = 0.0
    @State private var status = ""
    @State private var detail: Detail?
    @State private var interruptedCaptures: [EvidencePackage.InterruptedCapture] = []

    private enum Detail: Identifiable {
        case timeline(UUID, EvidenceTimeline)
        case summary(EvidenceSummarySeed)

        var id: UUID {
            switch self {
            case .timeline(let id, _): return id
            case .summary(let seed): return seed.id
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Evidence").font(.headline)
            Text("SHA-256 checks byte integrity. Authenticity and chain of custody require independent evidence.")
                .foregroundStyle(.secondary)
            HStack {
                Button("Capture Original…") { capture(parent: nil) }
                Button("Open Evidence Folder…") { openPackage() }
                Button("Correlate Logs…") { correlate() }
                Button("Summarize Evidence…") {
                    detail = .summary(EvidenceSummarySeed(
                        workspaceID: store.currentWorkspace?.id, package: model.evidencePackageURL,
                        record: model.evidence?.record, selection: model.selection
                    ))
                }
            }
            .disabled(job != nil)
            if let manifest = model.evidence, let package = model.evidencePackageURL {
                ScrollView {
                    details(manifest)
                }
                .frame(height: 280)
                HStack {
                    Button("Verify Copy and Record") { verify(package) }
                    Button("Capture Derivative…") {
                        capture(parent: EvidenceRecord.Parent(id: manifest.record.id, sha256: manifest.record.sha256))
                    }
                }
                .disabled(job != nil)
                HStack {
                    TextField("Transfer recipient", text: $recipient)
                    Button("Record Transfer") {
                        transfer(package, expectedID: manifest.record.id)
                    }
                    .disabled(actorName.isEmpty || recipient.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .disabled(job != nil)
            }
            TextField("Actor name for capture or transfer", text: $actor)
                .disabled(job != nil)
            Toggle("Include extended attribute values in new captures", isOn: $includeAttributeValues)
                .help("Values may contain private data. Enabling this stores accessible values in the local evidence record.")
                .disabled(job != nil)
            Button("Review Interrupted Captures…") { findInterruptedCaptures() }
                .disabled(job != nil)
            if !interruptedCaptures.isEmpty {
                recoveryList
                    .disabled(job != nil)
            }
            if job != nil { ProgressView(value: progress) }
            if !status.isEmpty {
                Text(status).font(.callout).textSelection(.enabled)
            }
            HStack {
                Spacer()
                if let job {
                    Button("Cancel Operation") {
                        job.cancel()
                        status = "Cancelling…"
                    }
                } else {
                    Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
                }
            }
        }
        .padding(18)
        .frame(width: 575)
        .interactiveDismissDisabled(job != nil)
        .onDisappear { job?.cancel() }
        .sheet(item: $detail) { detail in
            switch detail {
            case .timeline(_, let timeline): EvidenceTimelineSheet(timeline: timeline)
            case .summary(let seed): EvidenceSummarySheet(seed: seed)
            }
        }
    }

    private var actorName: String { actor.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func details(_ manifest: EvidenceManifest) -> some View {
        let record = manifest.record
        let metadata = record.metadata
        return VStack(alignment: .leading, spacing: 5) {
            Text(record.name).font(.headline)
            Text("Evidence ID · \(record.id.uuidString)")
            Text("Source path · \(record.sourcePath)")
            Text("Acquisition started · \(Self.timestamp(record.started))")
            Text("Capture verified · \(Self.timestamp(record.captured))")
            Text("\(metadata.bytes.formatted()) bytes · SHA-256")
            Text(record.sha256).monospaced()
            if let parent = record.parent {
                Text("Parent evidence · \(parent.id.uuidString)")
                Text("Parent SHA-256 · \(parent.sha256)").monospaced()
            }
            Divider()
            Text("Source filesystem metadata").font(.headline)
            Text("Created · \(Self.utc(metadata.created))")
            Text("Modified · \(Self.utc(metadata.modified))")
            Text("Status changed · \(Self.utc(metadata.statusChanged))")
            Text("Mode \(String(metadata.permissions, radix: 8)) · UID \(metadata.owner) · GID \(metadata.group) · \(metadata.links) links")
            Text("Device \(metadata.device) · Inode \(metadata.inode) · Flags 0x\(String(metadata.flags, radix: 16))")
            Text(metadata.xattrNames.isEmpty ? "No extended attribute names" : "Extended attribute names · " + metadata.xattrNames.joined(separator: ", "))
            if let warning = metadata.xattrWarning { Text(warning) }
            if let values = metadata.xattrValues, !values.isEmpty {
                DisclosureGroup("Captured attribute values") {
                    ForEach(values.keys.sorted(), id: \.self) { name in
                        Text("\(name) · \(values[name]?.count ?? 0) bytes")
                            .contextMenu {
                                Button("Copy Value as Base64") {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(values[name]?.base64EncodedString() ?? "", forType: .string)
                                }
                            }
                    }
                }
            }
            if let signature = model.evidenceSignature {
                Divider()
                Text(signature.signature)
                Text(signature.extensionFinding)
            }
            Divider()
            Text("Recorded events").font(.headline)
            ForEach(manifest.events) { event in
                Text("\(Self.timestamp(event.entry.time)) · \(event.entry.action.rawValue) · \(event.entry.actor)\(event.entry.recipient.map { " → " + $0 } ?? "")")
            }
            Text("Event actors and transfers are recorded as entered. Bookmarks are stored separately from the copy and record.")
                .foregroundStyle(.secondary)
        }
        .font(.callout)
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }

    private static func timestamp(_ time: EvidenceTime) -> String {
        let seconds = abs(time.offsetSeconds)
        let sign = time.offsetSeconds < 0 ? "−" : "+"
        let offset = String(format: "%@%02d:%02d", sign, seconds / 3600, seconds % 3600 / 60)
        return "\(utc(time.utc)) · \(time.zone) (UTC\(offset))"
    }

    fileprivate static func utc(_ time: Date) -> String {
        time.formatted(.iso8601.timeZone(separator: .colon).time(includingFractionalSeconds: true))
    }

    private func capture(parent: EvidenceRecord.Parent?) {
        guard !actorName.isEmpty else { status = "Enter an actor name first."; return }
        let select = NSOpenPanel()
        select.message = parent == nil
            ? "Choose a source file. Its data fork will be copied and its filesystem metadata recorded."
            : "Choose a derivative of the open evidence."
        guard select.runModal() == .OK, let original = select.url else { return }
        let chooseFolder = NSOpenPanel()
        chooseFolder.canChooseFiles = false
        chooseFolder.canChooseDirectories = true
        chooseFolder.canCreateDirectories = true
        chooseFolder.prompt = "Capture Here"
        chooseFolder.message = "Choose a folder for the verified evidence copy and its local record."
        guard chooseFolder.runModal() == .OK, let folder = chooseFolder.url else { return }
        // Use a unique directory name. Existing files and directories are never replaced by acquisition.
        // Preserve the complete original filename in the record regardless of filesystem name limits.
        let label = String(decoding: original.deletingPathExtension().lastPathComponent.utf8.prefix(80), as: UTF8.self)
        let destination = folder.appendingPathComponent(label + "-" + UUID().uuidString)
            .appendingPathExtension(EvidencePackage.pathExtension)
        let actor = actorName
        let includeValues = includeAttributeValues
        let parentFolder = model.evidencePackageURL
        run("Capturing and verifying copy…") { cancelled, progress in
            if let parent {
                guard let parentFolder else { throw EvidencePackage.Failure.invalidRecord }
                let (verified, _) = try EvidencePackage.verify(parentFolder, cancelled: cancelled) { progress($0 / 3) }
                guard verified.record.id == parent.id, verified.record.sha256 == parent.sha256 else {
                    throw EvidencePackage.Failure.invalidRecord
                }
            }
            return try EvidencePackage.capture(from: original, to: destination, actor: actor, parent: parent,
                                               includeAttributeValues: includeValues, cancelled: cancelled) {
                progress(parent == nil ? $0 : (1 + 2 * $0) / 3)
            }
        } complete: { _ in
            status = "Verified capture saved at \(destination.path)"
        }
    }

    private var recoveryList: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Staging folders may contain private data. Use Finder to keep or remove copies you do not recover.")
                .font(.callout)
                .foregroundStyle(.secondary)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(interruptedCaptures) { capture in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(capture.id.lastPathComponent).font(.caption.monospaced())
                                switch capture.status {
                                case .needsVerification: Text("Recorded copy available for verification")
                                case .incomplete: Text("Incomplete copy")
                                case .legacy: Text("Older staging folder. Check for an active capture before moving it.")
                                }
                            }
                            Spacer()
                            if case .needsVerification = capture.status {
                                Button("Verify and Recover") { recover(capture) }
                            }
                            Button("Reveal") { NSWorkspace.shared.activateFileViewerSelecting([capture.id]) }
                        }
                    }
                }
            }
            .frame(maxHeight: 145)
        }
    }

    private func findInterruptedCaptures() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.prompt = "Look for Captures"
        panel.message = "Choose the folder where the evidence capture was meant to be saved."
        guard panel.runModal() == .OK, let directory = panel.url else { return }
        interruptedCaptures = []
        run("Looking for interrupted captures…") { cancelled, _ in
            try EvidencePackage.interruptedCaptures(in: directory, cancelled: cancelled)
        } complete: { captures in
            interruptedCaptures = captures
            status = captures.isEmpty ? "No interrupted captures found in this folder." : ""
        }
    }

    private func recover(_ capture: EvidencePackage.InterruptedCapture) {
        run("Verifying the interrupted capture…") { cancelled, progress in
            try EvidencePackage.recover(capture, cancelled: cancelled, progress: progress)
        } complete: { folder in
            interruptedCaptures.removeAll { $0.id == capture.id }
            status = "Verified capture recovered at \(folder.path)"
        }
    }

    private func openPackage() {
        guard !model.isDirty, !model.isSaving else { status = "Save or revert the current file first."; return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.prompt = "Open Evidence"
        panel.message = "Choose an .iterminal-evidence folder"
        guard panel.runModal() == .OK, let package = panel.url else { return }
        guard EvidencePackage.isPackage(package) else { status = "Choose an .iterminal-evidence folder."; return }
        verify(package, open: true)
    }

    private func verify(_ package: URL, open: Bool = false) {
        let prior = model.evidence?.record.id
        run("Verifying copy and event record…") { cancelled, progress in
            try EvidencePackage.verify(package, cancelled: cancelled, progress: progress)
        } complete: { manifest, identity in
            if open {
                guard !model.isDirty, !model.isSaving else { status = "Save or revert the current file first."; return }
                try model.openEvidence(package, manifest: manifest, identity: identity)
            } else {
                guard manifest.record.id == prior else { throw EvidencePackage.Failure.invalidRecord }
                model.updateEvidence(manifest, in: package)
            }
            status = "Copy SHA-256 and event links match the stored record."
        }
    }

    private func transfer(_ package: URL, expectedID: UUID) {
        let actor = actorName
        let recipient = recipient
        run("Verifying copy before recording transfer…") { cancelled, progress in
            try EvidencePackage.transfer(in: package, actor: actor, recipient: recipient, expectedID: expectedID,
                                         cancelled: cancelled, progress: progress)
        } complete: { manifest in
            model.updateEvidence(manifest, in: package)
            self.recipient = ""
            status = "Transfer recorded."
        }
    }

    private func correlate() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.message = "Select up to \(EvidenceTimeline.maxFiles) UTF-8 log files or evidence folders"
        guard panel.runModal() == .OK else { return }
        let urls = panel.urls
        run("Reading log timelines locally…") { cancelled, _ in
            try EvidenceTimeline.read(urls, cancelled: cancelled)
        } complete: { result in
            detail = .timeline(UUID(), result)
            status = ""
        }
    }

    private func run<ResultValue>(_ message: String,
                                  work: @escaping (() -> Bool, (Double) -> Void) throws -> ResultValue,
                                  complete: @escaping (ResultValue) throws -> Void) {
        guard job == nil else { return }
        let token = ParseCancellation()
        job = token
        progress = 0
        status = message
        DispatchQueue.global(qos: .userInitiated).async {
            var lastPercent = -1
            let result = Result {
                try work({ token.isCancelled }, { fraction in
                    let percent = Int(fraction * 100)
                    guard percent > lastPercent else { return }
                    lastPercent = percent
                    DispatchQueue.main.async {
                        guard job === token, !token.isCancelled else { return }
                        progress = fraction
                    }
                })
            }
            DispatchQueue.main.async {
                guard job === token else { return }
                job = nil
                do {
                    try complete(result.get())
                } catch is CancellationError {
                    status = "Operation cancelled."
                } catch {
                    status = error.localizedDescription
                }
            }
        }
    }
}

private struct EvidenceTimelineSheet: View {
    let timeline: EvidenceTimeline
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Log Timeline").font(.headline)
            Text("Leading timestamps with explicit offsets are shown in UTC. Source clocks are unverified. Unresolved times follow the dated events.")
                .foregroundStyle(.secondary)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(timeline.notes.indices, id: \.self) { index in
                        Text(timeline.notes[index]).foregroundStyle(.secondary)
                    }
                    ForEach(timeline.events) { event in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(label(event.time)) · \(event.id.source.lastPathComponent):\(event.id.line)")
                                .font(.caption.bold())
                                .help(event.id.source.path)
                            if event.isBase64 { Text("Original bytes (Base64)").font(.caption) }
                            Text(event.original)
                                .font(.system(.callout, design: .monospaced))
                                .lineLimit(4)
                                .contextMenu {
                                    Button("Copy Full Line") {
                                        NSPasteboard.general.clearContents()
                                        NSPasteboard.general.setString(event.original, forType: .string)
                                    }
                                }
                            Divider()
                        }
                    }
                    if timeline.events.isEmpty { Text("No log lines were available.") }
                }
                .textSelection(.enabled)
            }
            HStack {
                Text("\(timeline.events.count.formatted()) lines").foregroundStyle(.secondary)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(16)
        .frame(width: 720, height: 500)
    }

    private func label(_ time: EvidenceTimeline.Event.Time) -> String {
        switch time {
        case .utc(let date): return EvidenceSheet.utc(date)
        case .missingZone: return "Time zone unknown"
        case .invalid: return "Unresolved timestamp"
        case .missing: return "No timestamp"
        }
    }
}
