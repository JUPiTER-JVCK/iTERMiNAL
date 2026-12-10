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
| Where an added flag goes (`place:`) | `opt` | builder edits |
| Which section a form lists a flag under (`group:`) | `opt` | the form |
| Flags that need or rule out each other (`requires:`, `conflicts:`, `overrides:`) | `opt`, `sopt` | validator, the form |
| How a tool reads in a sentence (`does`, `says:`) | `does`, `opt`, `arg` | explainer |
| Where the command a tool runs starts (`runs`): `xargs grep -s`, `ssh host ls -l` | `runs` | explainer, Tab completion |

`CommandSpecs.problems` must be empty; the harness enforces it.

`requires:` means one of the listed flags has to be there too. `conflicts:` is for a pair the tool
refuses (an error); `overrides:` is for a pair it accepts where only one takes effect (a warning).
Add either only after trying the pair on macOS or reading it in the man page.

## What the answer means

- **Known command, known flag**: checked against the table.
- **Known command, unknown flag**: a warning, "is not a flag X lists".
- **Unknown command**: an info issue, "not in the Command Center", and the command
  is listed in `risk.unassessed`.
- **Syntax the lexer reads as one word** (`$(…)`, backticks, `eval`,
  `sh -c`): a note that the inner command is not checked.
- **`risk.level == .normal`** means no danger was found, never that the
  command is safe. It is a reading of the text, not a verdict.

## Two readings of risk

There are two, with different jobs. Do not add a third.

| | `RiskAssessment` (`CommandExplainer`) | `CommandRisk` (`AI/CommandRisk.swift`) |
| --- | --- | --- |
| Answers | normal, careful or destructive, with reasons and what was not assessed | a list of short warnings |
| Knows | the table's flags and the whole parsed line | a handful of well-known dangers, no table |
| Used by | the Command Center Workbench and `CommandDraft` | `AutomationsView`, the AI fixes in `ErrorAssistViews`, the composer's notes (`CommandNotes`) |

Neither claims a command is safe. Where they differ today:

| Line | Explainer | `CommandRisk` |
| --- | --- | --- |
| `rm notes.txt` | destructive | silent |
| `git push --force-with-lease` | careful | silent |
| `git push --force --dry-run` | normal | warns of overwritten history |
| `git clean -d` (no `-f`) | careful | silent |
| `sed -i …`, `chmod 777`, `chmod a+rwx`, `sh -c …` | careful | silent |
| `rm -rf '$HOME'` | destructive, not called the home folder | calls it a very broad location |
| `rm -rf .` | destructive | also calls it a very broad location |
| `git branch -D` | careful | warns |
| `git restore <file>`, `git checkout -- <file>` | destructive | silent unless the file is `.` |

`checkRiskParity` in the harness pins both outputs for these lines. A change that moves either one
updates the corpus and this table together.

## Values: literal or expanded

A value written into a line is literal by default: `shellQuote` makes it one word the program receives
unchanged, except that a leading `~` is left for the shell, as the home folder. With `expand: true`
(`fillPlaceholder`, `CommandDraft.filling`, `written`) it is left for the shell: as typed outside
quotes, with only `"` and `\` escaped inside double quotes. That escaping also reaches quotes inside a
`$(…)` there. `shellMeaning` says what a value would mean if written as typed.

## What has not been checked

[command-metadata-coverage.md](command-metadata-coverage.md) lists value flags with no `kind:` and tools
with no `arg` or `does` lines.

## Clauses still written in code

`scripts/explainer-clauses-check.py` lists the tools whose sentence is built
in `CommandExplainer.phrase` because it depends on how flags combine or on what
a value means. The list is closed: a new command goes in the table. Move a tool
off the list only when its golden sentences can stay as they are or change on
purpose; most of the goldens pin wording the table cannot yet produce
(`wc -l -w -c` reads "lines and words and bytes").

## `CommandDraft` and the form

`CommandDraft` is the explainer's parse made public and editable: stages, each with a command, a
subcommand, flag uses and positional arguments. The text of the line stays the truth: every edit
(`toggleFlag`, `setValue`, `setArgument`, `fillPlaceholder`, `useSubcommand`) splices it and reads it
again. `CommandDraft.forms()` lists each step's controls from the table (label, kind, section, on or
off, why a flag is ruled out), so a view only renders them. An argument slot has no name of its own;
a field refers to it by its place among the tool's `arg` lines. An `arg` line's `start:` is one word
the builder puts in that place when it starts the command, as `find` starts by looking in `.`. The Command Studio is a view on this,
not a second parser.
