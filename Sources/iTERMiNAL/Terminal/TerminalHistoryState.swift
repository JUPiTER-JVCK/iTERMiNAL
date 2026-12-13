import Foundation
import Combine

struct TerminalBlockBookmark: Identifiable {
    let id: UUID
    let title: String
}

struct TerminalComparisonSelection {
    var left: UUID?
    var right: UUID?

    mutating func selectInitial(left candidates: [UUID], right peers: [UUID], sameSession: Bool) {
        if left == nil { left = candidates.first }
        if right == nil { right = peers.first { !sameSession || $0 != left } }
    }
}

enum TerminalResourceBudget: String, CaseIterable, Identifiable {
    case compact, standard, expanded

    var id: Self { self }
    var title: String {
        switch self {
        case .compact: "Compact (2,000 lines)"
        case .standard: "Use Global Setting"
        case .expanded: "Expanded (30,000 lines)"
        }
    }

    var scrollbackLines: Int? {
        switch self {
        case .compact: 2_000
        case .standard: nil
        case .expanded: 30_000
        }
    }

    private var capacity: (blocks: Int, bytes: Int) {
        switch self {
        case .compact: (25, 32 * 1024)
        case .standard: (ShellIntegration.CommandBlock.limit, 256 * 1024)
        case .expanded: (200, 768 * 1024)
        }
    }

    func retaining(_ newestFirst: [ShellIntegration.CommandBlock]) -> [ShellIntegration.CommandBlock] {
        let limit = capacity
        var remaining = limit.bytes
        return newestFirst.prefix(limit.blocks).map { record in
            var block = record
            let size = block.output?.utf8.count ?? 0
            if size > remaining {
                block.output = nil
                remaining = 0
            } else {
                remaining -= size
            }
            return block
        }
    }
}

final class TerminalRecording: ObservableObject {
    struct Frame: Equatable {
        let seconds: Double
        let text: String
    }

    enum State: Equatable {
        case empty, recording, ready, limitReached
    }

    @Published private(set) var state: State = .empty
    private(set) var frames: [Frame] = []
    private(set) var duration: Double = 0
    private var timer: Timer?
    private var startedAt: Double = 0
    private var bytes = 0

    deinit { timer?.invalidate() }

    /// Called only after the user confirms recording for this session.
    func start(capture: @escaping () -> String?) {
        guard state == .empty else { return }
        startedAt = ProcessInfo.processInfo.systemUptime
        state = .recording
        sample(capture)
        guard state == .recording else { return }
        let sampler = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            self?.sample(capture)
        }
        timer = sampler
        RunLoop.main.add(sampler, forMode: .common)
    }

    func stop() {
        guard state == .recording else { return }
        finish(.ready)
    }

    func delete() {
        stop()
        frames = []
        duration = 0
        bytes = 0
        state = .empty
    }

    private func sample(_ capture: () -> String?) {
        let time = ProcessInfo.processInfo.systemUptime - startedAt
        guard let text = capture() else {
            stop()
            return
        }
        let size = text.utf8.count
        guard time < 600, bytes + size <= 2 * 1024 * 1024 else {
            finish(.limitReached)
            return
        }
        if frames.last?.text != text {
            frames.append(Frame(seconds: frames.isEmpty ? 0 : time, text: text))
            bytes += size
        }
    }

    private func finish(_ finalState: State) {
        timer?.invalidate()
        timer = nil
        duration = ProcessInfo.processInfo.systemUptime - startedAt
        state = frames.isEmpty ? .empty : finalState
    }
}
