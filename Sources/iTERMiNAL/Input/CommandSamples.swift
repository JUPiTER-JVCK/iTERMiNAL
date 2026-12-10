import Foundation

/// Example output for commands the preview cannot work out, because they would have to read
/// the real machine or reach the network. Everything here is made up, and the preview says
/// so. One pretend Mac throughout: the user `you` (with `ana` and `ben`), the computer
/// `Atlas-Mac` at 192.168.1.20, and the processes `CommandSimulator.processes` lists.
///
///     @ COMMAND WORDS     starts an example; it is used when the line has all these words,
///                         and the entry with the most words wins
///     ! TEXT              what happens, for a command that prints nothing or does something unseen
///     anything else       a line of output, as it would appear
///
/// The text is split across files by subject: `CommandSamplesData*.swift`.
enum CommandSamples {
    struct Sample: Equatable {
        /// The command's name, then the words that have to be on the line.
        var key: [String]
        var lines: [String] = []
        var effect: String?
        var title: String { key.joined(separator: " ") }
    }

    private static let table: [String: [Sample]] = Dictionary(grouping: parse(allText), by: { $0.key[0] })

    static var allText: String { [existingText, addedText, flagText].joined(separator: "\n") }

    /// The commands that have at least one example.
    static var commands: [String] { table.keys.sorted() }

    static func parse(_ text: String) -> [Sample] {
        var samples: [Sample] = []
        var current: Sample?
        func finish() {
            guard var s = current else { return }
            while s.lines.last?.isEmpty == true { s.lines.removeLast() }
            samples.append(s)
            current = nil
        }
        for line in text.components(separatedBy: "\n") {
            if line.hasPrefix("@ ") {
                finish()
                let key = line.dropFirst(2).split(separator: " ").map(String.init)
                if !key.isEmpty { current = Sample(key: key) }
            } else if line.hasPrefix("! "), current != nil {
                current!.effect = String(line.dropFirst(2))
            } else if current != nil {
                current!.lines.append(line)
            }
        }
        finish()
        return samples
    }

    /// The example that fits `command words…` best.
    static func match(_ command: String, _ words: [String]) -> Sample? {
        let typed = Set(words)
        return table[command]?
            .filter { $0.key.dropFirst().allSatisfy(typed.contains) }
            .max { $0.key.count < $1.key.count }
    }
}
