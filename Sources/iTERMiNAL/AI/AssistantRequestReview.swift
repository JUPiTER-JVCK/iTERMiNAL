import AppKit
import SwiftUI

/// One review window for the app, including requests originating inside sheets.
@MainActor
final class AssistantRequestReview: NSObject, NSWindowDelegate {
    static let shared = AssistantRequestReview()

    private var pending: Pending?

    private struct Pending {
        let id: UUID
        let panel: NSPanel
        let continuation: CheckedContinuation<AssistantRequest, any Error>
    }

    func review(_ request: AssistantRequest) async throws -> AssistantRequest {
        try Task.checkCancellation()
        guard pending == nil else { throw AssistantError.reviewInProgress }
        let id = UUID()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let panel = NSPanel(
                    contentRect: NSRect(x: 0, y: 0, width: 680, height: 560),
                    styleMask: [.titled, .closable, .resizable],
                    backing: .buffered, defer: false
                )
                panel.title = "Review AI Request"
                panel.minSize = NSSize(width: 520, height: 400)
                panel.isReleasedWhenClosed = false
                panel.delegate = self
                panel.contentViewController = NSHostingController(rootView: ReviewBody(
                    request: request,
                    send: { self.finish(id, with: .success($0)) },
                    cancel: { self.finish(id, with: .failure(AssistantError.reviewDeclined)) }
                ))
                pending = Pending(id: id, panel: panel, continuation: continuation)
                panel.center()
                panel.makeKeyAndOrderFront(nil)
            }
        } onCancel: {
            Task { @MainActor in self.finish(id, with: .failure(CancellationError())) }
        }
    }

    func windowWillClose(_ notification: Notification) {
        guard let pending, notification.object as? NSPanel === pending.panel else { return }
        finish(pending.id, with: .failure(AssistantError.reviewDeclined))
    }

    private func finish(_ id: UUID, with result: Result<AssistantRequest, any Error>) {
        guard let pending, pending.id == id else { return }
        self.pending = nil
        pending.panel.delegate = nil
        pending.panel.orderOut(nil)
        pending.panel.contentViewController = nil
        pending.continuation.resume(with: result)
    }

    private struct ReviewBody: View {
        let request: AssistantRequest
        let send: (AssistantRequest) -> Void
        let cancel: () -> Void
        @State private var excluded: Set<Int> = []
        @State private var edited: [Int: String] = [:]
        @State private var editing: Int?
        @State private var draft = ""

        private var latestUserMessage: Int? { request.messages.lastIndex { $0.role == "user" } }

        var body: some View {
            let endpoint = request.route.endpoint
            let provider = AssistantProvider.matching(baseURL: endpoint.baseURL.absoluteString)
            let reviewed = try? request.excludingMessages(at: excluded, replacing: edited)
            VStack(alignment: .leading, spacing: 12) {
                Text("\(provider.label) · \(request.route.model)").font(.headline)
                if let scope = request.reviewScope { Text(verbatim: scope).foregroundStyle(.secondary) }
                Text(verbatim: endpoint.chatURL.absoluteString).textSelection(.enabled)
                Text(endpoint.isLoopback
                     ? "Loopback connection. The server may forward requests upstream."
                     : "Remote endpoint")
                    .foregroundStyle(.secondary)
                if let reviewed {
                    Text("\(reviewed.body.count.formatted()) bytes · About \(reviewed.estimatedInputTokens.formatted()) input tokens (varies by model)")
                        .font(.callout)
                    if reviewed.body.count > AssistantRequest.maximumBytes {
                        Text("Shorten the request to 256 KiB or less before sending.")
                            .foregroundStyle(.orange)
                    }
                }
                Text("Review the messages below. Automatic redaction can miss sensitive text.")
                    .font(.callout)

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(request.messages.indices, id: \.self) { index in
                            let message = request.messages[index]
                            VStack(alignment: .leading, spacing: 6) {
                                if message.role == "system" || index == latestUserMessage {
                                    Text(message.role.capitalized).font(.headline)
                                } else {
                                    Toggle(isOn: inclusion(of: index)) {
                                        Text("Include \(message.role) message").font(.headline)
                                    }
                                }
                                if !excluded.contains(index) {
                                    if editing == index {
                                        TextEditor(text: $draft)
                                            .font(.system(.body, design: .monospaced))
                                            .frame(minHeight: 120)
                                        HStack {
                                            Button("Cancel Edit") { editing = nil }
                                            Button("Review Edited Text") {
                                                edited[index] = draft
                                                editing = nil
                                            }
                                        }
                                    } else {
                                        let approvedIndex = index - excluded.filter { $0 < index }.count
                                        if let reviewed {
                                            Text(verbatim: reviewed.messages[approvedIndex].content)
                                                .font(.system(.body, design: .monospaced))
                                                .textSelection(.enabled)
                                            Button("Edit Included Text") {
                                                draft = reviewed.messages[approvedIndex].content
                                                editing = index
                                            }
                                            .disabled(editing != nil)
                                        }
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Divider()
                        }
                        if let reviewed {
                            DisclosureGroup("Request JSON") {
                                Text(verbatim: String(decoding: reviewed.body, as: UTF8.self))
                                    .font(.system(.body, design: .monospaced))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                }

                HStack {
                    Spacer()
                    Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
                    Button("Send") { if let reviewed { send(reviewed) } }
                        .disabled(editing != nil || (reviewed?.body.count ?? Int.max) > AssistantRequest.maximumBytes)
                }
            }
            .padding(20)
            .frame(minWidth: 520, minHeight: 400)
        }

        private func inclusion(of index: Int) -> Binding<Bool> {
            Binding(get: { !excluded.contains(index) }, set: { include in
                if editing == index { editing = nil }
                if include { excluded.remove(index) } else { excluded.insert(index) }
            })
        }
    }
}
