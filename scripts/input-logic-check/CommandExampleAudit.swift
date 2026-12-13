import Foundation

/// Parse the reference examples with synthetic values. The fixtures are for syntax checks only.
enum CommandExampleAudit {
    struct Fixture: Encodable {
        var program: String
        var index: Int
        var command: String
        var limitations: [String]
    }

    static func fixtures() -> [Fixture] {
        CommandCenterCurated.library.programs.flatMap { program in
            program.examples.enumerated().map { index, example in
                let placeholders = CommandCenterCommand.placeholders(in: example.command)
                var command = example.command
                for offset in placeholders.indices.reversed() {
                    command = CommandExplainer.fillPlaceholder(in: command, index: offset, with: "fixture")
                        ?? command
                }
                return Fixture(program: program.name, index: index + 1, command: command,
                               limitations: limitations(in: command))
            }
        }
    }

    private static func limitations(in command: String) -> [String] {
        let text = command as NSString
        let operators = Set(ShellTokenizer.tokenize(command).filter { $0.kind == .op }.map {
            text.substring(with: NSRange(location: $0.range.lowerBound, length: $0.range.count))
        })
        let explanation = CommandExplainer.explain(command)
        var result: [String] = []
        if !operators.isDisjoint(with: ["<(", ">("]) { result.append("Process substitution") }
        if !operators.isDisjoint(with: ["<<", "<<-", "<<<"]) { result.append("Here-document or here-string") }
        if !operators.isDisjoint(with: ["if", "for", "while", "until", "case", "select", "function", "{", "}"])
            || explanation.stages.contains(where: { ["[[", "(("].contains($0.command ?? "") }) {
            result.append("Shell control, grouping or expressions")
        }
        if !operators.isDisjoint(with: ["(", ")"]) && operators.isDisjoint(with: ["$(", "<(", ">("]) {
            if !result.contains("Shell control, grouping or expressions") {
                result.append("Shell control, grouping or expressions")
            }
        }
        if explanation.notes.contains(where: { $0.text.contains("not checked here") }) {
            result.append("Nested command body")
        }
        if operators.contains("|&") { result.append("Combined output pipeline") }
        return result.sorted()
    }
}
