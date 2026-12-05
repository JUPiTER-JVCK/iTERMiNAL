# Command metadata: one table, four readers

`Sources/iTERMiNAL/Input/CommandSpecs.swift` is the knowledge base. The
explainer, the validator, the risk reader and the builder all read it, and
none of them should decide a command's meaning on its own.

## What the table says

| Piece | Where | Read by |
| --- | --- | --- |
| Flags, subcommands, what a value is (`kind:`) | `opt`, `sub`, `sopt` | validator, builder, explainer |
| What a plain argument is, in order (`arg`, `unless:`, `last`) | `arg` | explainer, validator |
| What a flag risks by itself (`risk:`) | `opt`, `sub` | risk reader |
| How a tool reads in a sentence (`does`, `says:`) | `does`, `opt`, `arg` | explainer |

`CommandSpecs.problems` must be empty; the harness enforces it.

## What the answer means

- **Known command, known flag**: checked against the table.
- **Known command, unknown flag**: a warning, "is not a flag X lists".
- **Unknown command**: an info issue, "not in the cheatsheet", and the command
  is listed in `risk.unassessed`.
- **Syntax the lexer reads as one word** (`$(…)`, backticks, `eval`,
  `sh -c`): a note that the inner command is not checked.
- **`risk.level == .normal`** means no danger was found, never that the
  command is safe. It is a reading of the text, not a verdict.

## Clauses still written in code

`scripts/explainer-clauses-check.py` lists the tools whose sentence is built
in `CommandExplainer.phrase` because it depends on how flags combine or on what
a value means. The list is closed: a new command goes in the table. Move a tool
off the list only when its golden sentences can stay as they are or change on
purpose; most of the goldens pin wording the table cannot yet produce
(`wc -l -w -c` reads "lines and words and bytes").

## Next: `CommandDraft`

The explainer's parse is already the draft: stages, each with a command, a
subcommand, flag uses (entry, typed form, value) and positional arguments
matched to slots. `CommandDraft` is that structure made public and editable,
with a function back to the command line (`toggleFlag`, `fillPlaceholder` and
`useSubcommand` are the first of those). The Command Studio should be a view on
it, not a second parser.
