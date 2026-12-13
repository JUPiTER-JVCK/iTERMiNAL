import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct EvidenceSummarySeed: Identifiable {
    let id = UUID()
    let workspaceID: UUID?
    let package: URL?
    let record: EvidenceRecord?
    let selection: ByteSelection?
}

struct EvidenceSummarySheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: WorkspaceStore
    @StateObject private var citationViewer = BytesViewerModel(persistsMode: false)
    let seed: EvidenceSummarySeed

    @State private var package: URL?
    @State private var record: EvidenceRecord?
    @State private var start: String
    @State private var count: String
    @State private var sources: [EvidenceSummarySource] = []
    @State private var question = ""
    @State private var result: EvidenceSummaryResult?
    @State private var relocated: [UUID: URL] = [:]
    @State private var shownCitation: EvidenceSummaryResult.Citation?
    @State private var task: Task<Void, Never>?
    @State private var status: String?

    init(seed: EvidenceSummarySeed) {
        self.seed = seed
        _package = State(initialValue: seed.package)
        _record = State(initialValue: seed.record)
        _start = State(initialValue: seed.selection.map { String($0.lowerBound) } ?? "0")
        _count = State(initialValue: seed.selection.map { String($0.count) } ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Summarize Evidence").font(.headline)
            Text("Add specific byte ranges from verified evidence. The AI review shows the excerpts and citation IDs. Package paths, records, and filesystem metadata stay in iTERMiNAL.")
                .foregroundStyle(.secondary)
            Text("Use [redacted] in the review to mask text while keeping its citation.")
                .font(.callout).foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    excerptPicker
                    if !sources.isEmpty { excerptList }
                    if let result { summary(result) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let status { Text(status).font(.callout).foregroundStyle(.secondary).textSelection(.enabled) }
            HStack {
                if task != nil {
                    ProgressView().controlSize(.small)
                    Button("Stop") { task?.cancel() }
                }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Review AI Request") { summarize() }
                    .disabled(sources.isEmpty || task != nil)
            }
        }
        .padding(20)
        .frame(minWidth: 640, idealWidth: 700, minHeight: 470, idealHeight: 560)
        .onDisappear { task?.cancel() }
        .sheet(item: $shownCitation, onDismiss: { citationViewer.close() }) { citation in
            if let source = citation.source {
                VStack(alignment: .leading, spacing: 12) {
                    Text(verbatim: citationViewer.fileName).font(.headline)
                    Text("\(source.locator.rangeLabel) · Verified read-only evidence").foregroundStyle(.secondary)
                    BytesViewerPaneView(model: citationViewer, citationOnly: true)
                    HStack {
                        Spacer()
                        Button("Back to Summary") { shownCitation = nil }.keyboardShortcut(.cancelAction)
                    }
                }
                .padding(16)
                .frame(minWidth: 620, idealWidth: 720, minHeight: 320)
            }
        }
    }

    private var excerptPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button("Choose Evidence Folder…") { chooseSource() }
                if let record {
                    Text(verbatim: record.name).lineLimit(1)
                    Text("\(record.metadata.bytes.formatted()) bytes").foregroundStyle(.secondary)
                }
            }
            if let record {
                HStack {
                    TextField("Start byte (0-based)", text: $start)
                    TextField("Byte count", text: $count)
                    Button("Add Excerpt") { add(record: record) }
                        .disabled(count.isEmpty || sources.count >= EvidenceSummarySource.maximumExcerpts)
                }
            }
            Text("Add up to \(EvidenceSummarySource.maximumExcerpts) excerpts of up to \(EvidenceSummarySource.maximumExcerptBytes.formatted()) bytes each. Binary excerpts are shown in hex. Text redaction applies to UTF-8 excerpts.")
                .font(.callout).foregroundStyle(.secondary)
        }
        .disabled(task != nil)
    }

    private var excerptList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Selected excerpts").font(.subheadline.bold())
            ForEach(sources) { source in
                HStack(alignment: .top) {
                    DisclosureGroup("\(source.name) · \(source.locator.rangeLabel)") {
                        ScrollView {
                            Text(verbatim: source.excerpt).font(.system(.body, design: .monospaced))
                                .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: 140)
                    }
                    Button("Remove") {
                        sources.removeAll { $0.id == source.id }
                        result = nil
                    }
                }
            }
            TextField("Focus the summary (optional)", text: $question)
        }
        .disabled(task != nil)
    }

    private func summary(_ result: EvidenceSummaryResult) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
            HStack {
                Text("AI summary").font(.subheadline.bold())
                Spacer()
                Button("Save Summary…") { export(result) }.disabled(task != nil)
            }
            Text(verbatim: result.text).textSelection(.enabled)
            if result.citations.isEmpty {
                Text("The model returned no source citations.").foregroundStyle(.secondary)
            } else {
                Text("Citations").font(.subheadline.bold())
                ForEach(result.citations) { citation in
                    if let source = citation.source {
                        HStack {
                            Button("\(source.name) · \(source.locator.rangeLabel)") { open(citation) }
                            Text(verbatim: "[\(citation.id)]")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                            Menu {
                                Button("Locate Moved Package…") { relink(citation) }
                            } label: {
                                Image(systemName: "ellipsis.circle")
                            }
                            .menuStyle(.borderlessButton)
                            .fixedSize()
                            .accessibilityLabel("Citation actions")
                        }
                        .disabled(task != nil)
                    } else {
                        Text("Unsupported reference \(citation.id)").foregroundStyle(.secondary)
                    }
                }
            }
            Text("A citation opens the source bytes. Check whether those bytes support the generated claim.")
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    private func chooseSource() {
        guard let url = choosePackage(prompt: "Choose Evidence") else { return }
        run("Reading the evidence record…") {
            let chosen = try await background { _ in try EvidencePackage.read(url).record }
            package = url
            record = chosen
            start = "0"
            count = ""
        }
    }

    private func add(record: EvidenceRecord) {
        guard let package, sources.count < EvidenceSummarySource.maximumExcerpts else { return }
        guard let offset = Int64(start.trimmingCharacters(in: .whitespaces)),
              let length = Int64(count.trimmingCharacters(in: .whitespaces)), length > 0 else {
            status = EvidenceSummaryFailure.range.localizedDescription
            return
        }
        let (end, overflow) = offset.addingReportingOverflow(length)
        guard !overflow else { status = EvidenceSummaryFailure.range.localizedDescription; return }
        run("Verifying the package and reading the selected bytes…") {
            let locator = try EvidenceExcerptLocator(record: record, range: offset..<end)
            let source = try await background { cancelled in
                try EvidenceSummarySource(package: package, locator: locator, cancelled: cancelled)
            }
            if !sources.contains(where: { $0.locator == locator }) {
                sources.append(source)
                result = nil
            }
        }
    }

    private func summarize() {
        let plan = EvidenceSummaryPlan(sources: sources, focus: question)
        let workspaceID = seed.workspaceID
        run("Preparing the AI review…") {
            var approved: [EvidenceSummarySource] = []
            let service = AssistantServiceProvider.service(for: workspaceID, in: store, onApproval: { request in
                approved = try EvidenceSummarySource.approved(plan.sources, in: request)
                status = "Waiting for the summary…"
            })
            let reply = try await service.chat(system: EvidenceSummaryPlan.system, messages: plan.messages)
            try Task.checkCancellation()
            result = EvidenceSummaryResult(text: reply, approved: approved)
        }
    }

    private func open(_ citation: EvidenceSummaryResult.Citation, at replacement: URL? = nil) {
        guard let source = citation.source else { return }
        let locator = source.locator
        let url = replacement ?? relocated[locator.recordID] ?? source.package
        run("Rechecking the cited package…") {
            let verified = try await background { cancelled in try locator.verify(in: url, cancelled: cancelled) }
            try citationViewer.openEvidenceCitation(url, verified: verified, locator: locator)
            if let replacement { relocated[locator.recordID] = replacement }
            shownCitation = citation
        }
    }

    private func relink(_ citation: EvidenceSummaryResult.Citation) {
        if let url = choosePackage(prompt: "Verify and Open") { open(citation, at: url) }
    }

    private func choosePackage(prompt: String) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.prompt = prompt
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        guard EvidencePackage.isPackage(url) else {
            status = EvidenceSummaryFailure.packageRequired.localizedDescription
            return nil
        }
        return url
    }

    private func export(_ result: EvidenceSummaryResult) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "Evidence Summary.txt"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try result.save(to: url)
            status = "Summary saved."
        } catch {
            status = error.localizedDescription
        }
    }

    private func run(_ message: String, operation: @escaping () async throws -> Void) {
        guard task == nil else { return }
        status = message
        task = Task {
            defer { task = nil }
            do {
                try await operation()
                status = nil
            } catch is CancellationError {
                status = nil
            } catch AssistantError.reviewDeclined {
                status = nil
            } catch {
                if !Task.isCancelled { status = error.localizedDescription }
            }
        }
    }

    private func background<Value>(_ work: @escaping (() -> Bool) throws -> Value) async throws -> Value {
        let worker = Task.detached(priority: .userInitiated) { try work { Task.isCancelled } }
        return try await withTaskCancellationHandler {
            let value = try await worker.value
            try Task.checkCancellation()
            return value
        } onCancel: {
            worker.cancel()
        }
    }
}
