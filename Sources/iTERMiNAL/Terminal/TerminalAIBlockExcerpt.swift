import Foundation

/// An explicit line range from retained output. The original block identity
/// and text must still match when an approved AI request is sent.
struct TerminalAIBlockExcerpt: Equatable {
    let sessionID: UUID
    let blockID: UUID
    let lines: ClosedRange<Int>
    let text: String
    let truncated: Bool

    init?(sessionID: UUID, block: ShellIntegration.CommandBlock, firstLine: Int, lastLine: Int) {
        guard firstLine >= 1, lastLine >= firstLine else { return nil }
        let lines = firstLine...lastLine
        guard let text = Self.read(block, lines: lines),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        self.sessionID = sessionID
        blockID = block.id
        self.lines = lines
        self.text = text
        truncated = block.outputTruncated
    }

    func matches(sessionID: UUID, block: ShellIntegration.CommandBlock?) -> Bool {
        guard self.sessionID == sessionID, let block, block.id == blockID,
              block.outputTruncated == truncated else { return false }
        return Self.read(block, lines: lines) == text
    }

    private static func read(_ block: ShellIntegration.CommandBlock, lines: ClosedRange<Int>) -> String? {
        guard let output = block.output else { return nil }
        let parts = output.components(separatedBy: "\n")
        guard lines.upperBound <= parts.count else { return nil }
        return parts[(lines.lowerBound - 1)..<lines.upperBound].joined(separator: "\n")
    }
}

struct TerminalAIExplanationSource: Identifiable {
    let id: String
    let title: String
    let text: String

    var wireText: String {
        "[\(id)] \(title)\n" + SecretRedactor.redact(ContextSanitizer.stripANSI(text))
    }

    static func approved(_ sources: [Self], in request: AssistantRequest) -> [Self] {
        sources.filter { source in
            request.messages.contains { $0.role == "user" && $0.content.contains(source.wireText) }
        }
    }

    static func references(in reply: String) -> [String] {
        let pattern = #/\[(source-[a-zA-Z0-9_-]{1,20})\]/#
        var seen = Set<String>()
        return reply.matches(of: pattern).map { String($0.1) }.filter { seen.insert($0).inserted }
    }
}
