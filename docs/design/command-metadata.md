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
| Sourced OS and implementation observations | `variant` | coverage report |
| Stream formats, file and network effects, typical permissions | `stream`, `effect`, `access` | coverage report |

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
with no `arg` or `does` lines. Use `no-args | source or rationale` for an intentionally
empty operand model. Argument roles for `ls`, `git`, and `scp` depend on the invocation
and are described by `CommandExplainer.positionalRole`. The explainer also owns the
sentence clauses listed in the check below.

## Variant behavior

A tool may have multiple `variant OS | implementation | source` lines, one for each
OS and implementation pair. Use `unknown` for an unverified OS or implementation.
Identify the source by manual, binary or fixture and record its build, commit
or image digest with `revision:`. Use `verified: YYYY-MM-DD` for the date examined
and `tested:` for the observed implementation release. For a bundled binary
without its own release identifier, use the operating-system release.
Add `min:` or `max:` only when the source establishes an inclusive bound on the
implementation's version. A single observed version leaves both bounds unknown.

The catalog inventory checks macOS system executables and zsh built-ins, the
pinned Debian and BusyBox images, and third-party executables or Debian package
file lists where needed. These sources establish availability for the recorded
release. The stream, effect and access rows use separate behavior evidence.

The behavior lines apply to the preceding variant.

- Write a stream as `stream stdin | bytes | condition`, using `stdin`, `stdout`, or
  `stderr`. The formats are `none`, `bytes`, `text`, `json`, and `unknown`. Give a
  stream one unconditional format or list its formats under distinct conditions.
  Unlisted streams and modes are unknown.
- Write an effect as `effect read | conditional | condition`. The effect kinds are
  `read`, `write`, `delete`, and `network`. Each can be `none`, `expected`, or
  `conditional`. File effects cover resources the command opens or mutates directly.
  Shell redirection is described by the streams it routes. Network effects describe
  direct IP communication. A missing effect stays unknown.
- Write access as `access | resource | required permission`. Use `ordinary` for
  normal user access, `resource` when access depends on a named resource, and
  `elevated` when the documented operation typically requires elevation.
  This field describes the requirement. The caller's identity and actual permissions
  depend on the invocation.

Record an observed option result under its implementation with
`variant-flag -P | Perl patterns supported in the tested release`. Use an exact
value key such as `variant-flag -n=-1 | A count of -1 omits the final line` for
a value-specific fixture. Studio tries the exact value first, then the general
flag entry. Unrecorded flags stay unverified. The parent variant supplies the
source, tested release, revision, and verification date.

## Example and variant checks

The reference audit fills placeholders using the workbench's quoting logic,
then passes each fixture to zsh in syntax-check mode. CI identifies individual
examples with workbench limitations. A syntax pass covers shell grammar.

The variant fixtures use temporary input files and check the same operations
against macOS BSD, GNU and BusyBox. The common `grep -x` case passes everywhere.
The tested GNU `grep` accepts `-P`, while the tested BSD and BusyBox versions
reject it. The tested BSD `stat` uses `-f %z` for file size, while GNU and
BusyBox use `-c %s`. GNU and BusyBox accept `head -n -1` to omit the final
line. BSD rejects that count and accepts `tail -r` to reverse the lines.
The tested GNU and BusyBox versions reject `tail -r`. CI runs the Linux
fixtures in the images recorded in the coverage report.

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
