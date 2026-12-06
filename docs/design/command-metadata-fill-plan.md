# Plan: fill command metadata from the Mac itself

A brief for a Claude Code session running **on a Mac** in this repo. Goal: give the cheatsheet's
~1,000 programs the flag / subcommand / argument metadata the Workbench reads, using what is
installed locally instead of writing it from memory.

Read first: `docs/design/command-metadata.md`, `docs/design/command-metadata-coverage.md`, the
format comment above `enum CommandSpecs` in `Sources/iTERMiNAL/Input/CommandSpecs.swift`, and
`scripts/cheatsheet-programs.txt` (the 1,000 programs).

## Ground rules (from the existing design; do not break them)

1. **Verified beats complete.** A `kind:`, `conflicts:`, `overrides:` or `risk:` goes in only after
   the macOS man page *and* running the tool agree. When unsure, leave it out. A wrong "must be a
   number" or a wrong conflict costs more trust than the check earns.
2. **Never claim safety.** `risk:` is only ever added, never used to say a command is fine.
3. **`CommandSpecs.problems` must stay empty**, and CI checks every line parses, no tool or flag is
   twice, and `unless:` / `requires:` / `conflicts:` / `overrides:` name flags that exist beside them.
4. **No new third risk reading.** Reuse `RiskAssessment` via `risk:` lines.
5. The hand-checked 70 tools stay untouched except to fill gaps listed in
   `command-metadata-coverage.md`.
6. Use the macOS (BSD) behaviour, not GNU. If a tool is GNU (Homebrew coreutils, `gsed`), say so in
   the description or skip the GNU-only flags.

## Phase 0: inventory (about 30 min)

Write `scripts/metadata-inventory.py` (stdlib only) that, for each name in
`cheatsheet-programs.txt`, records into `build/metadata/inventory.json`:

- installed? (`command -v`), path, and whether it is Apple/system (`/usr/bin`, `/bin`, `/usr/sbin`,
  `/sbin`) or Homebrew (`/opt/homebrew`, `/usr/local`) or other
- has a man page? (`man -w NAME`), has `--help` / `-h` output that exits quickly (run with a 3 s
  timeout, `stdin=/dev/null`, **never** run a tool with arguments other than `--help`, `-h`, `help`)
- is it in `CommandSpecs.toolNames` already?
- tldr page exists (from `Vendor/Cheatsheets` after `scripts/fetch-tldr.sh`)

Report counts per bucket. This sets the real scope: expect the ~70 existing, a few hundred system
tools, and whatever Homebrew tools are installed. Programs not installed locally are **out of scope**
for generation; list them in `build/metadata/not-installed.txt` rather than guessing.

## Phase 1: generator (about 1 to 2 days)

Write `scripts/metadata-generate.py` that emits table lines in the exact `cmd` / `opt` / `sub` /
`sopt` / `arg` / `does` format, one file per tool under `build/metadata/generated/NAME.spec`.

Sources, in order of trust:

1. **`man NAME | col -bx`**: parse the SYNOPSIS and the option list (`-x, --long <arg>` followed by
   an indented description). Take the first sentence as the description, 64 characters at most
   (`CommandSpecs.maxDetailLength`), no trailing full stop, matching the style of existing lines.
2. **`NAME --help` / `NAME help`** for tools without a man page (Homebrew CLIs, Go and Rust tools).
   For subcommand tools (`git`-style), read the subcommand list from help and each subcommand's
   own `--help` for `sopt` lines. Cap depth at one level.
3. **tldr examples** in `Vendor/Cheatsheets`: use `{{...}}` placeholders only to *name* a value
   (`<file>`, `<count>`) and as a cross-check that a flag exists. Never to infer `kind:`.
4. **Shell completions** if present (`/opt/homebrew/share/zsh/site-functions/_NAME`,
   `NAME completion zsh`) as a second list of flags to diff against the man page.

Conservative defaults for generated lines:

- A value flag gets a `<placeholder>` taken from the man page and **no `kind:`** (falls back to the
  placeholder-name inference, which only ever yields file, folder, glob, regex or text).
- Add `kind:` only when the man page names a closed set (`kind: choice a=... b=...`) and a probe
  confirms it. Probe = run the tool with each value in a throwaway temp directory, read-only
  variants only.
- No `risk:`, `conflicts:`, `overrides:`, `requires:`, `place:`, `group:` from the generator. Those
  are Phase 3, by hand.
- `arg | ROLE` lines: only from the SYNOPSIS (`[file ...]`, `source target`), in order.
- `does | VERB`: only when the man page NAME line gives a clean verb phrase; otherwise omit.
- Drop any flag the parser cannot attribute to a description. Drop duplicates. Flag aliases go on
  one line (`opt | -n, --line-number | ...`).

The generator must be deterministic and re-runnable: same machine, same output. Record the macOS
version and tool versions in the file header comment (`# generated on macOS 15.x, ...`).

## Phase 2: merge and validate

- Keep generated tools **out of the hand-checked literal.** Add a second literal
  `CommandSpecsGenerated.text` (new file `Sources/iTERMiNAL/Input/CommandSpecsGenerated.swift`) and
  have `table` parse both. A tool in both: the hand-checked one wins, and the generated duplicate is
  dropped by the generator, not by the parser.
- Add a per-tool `confidence`: `.checked` or `.generated`. For `.generated` tools the validator
  must **not** warn "is not a flag X lists" on an unknown flag (the man-page parse may have missed
  one), and the explainer must not claim a flag is unknown. Known flags still complete, explain and
  appear in the form. State this in `command-metadata.md`.
- Run the harness: `swiftc -o /tmp/input-logic-check <the sources listed in .github/workflows/build.yml
  around line 337> scripts/input-logic-check/main.swift && /tmp/input-logic-check`. Fix every
  `problems` entry by fixing the generator, not by hand-editing output, so a re-run stays clean.
- Regenerate `docs/design/command-metadata-coverage.md` with
  `input-logic-check --report-metadata`.
- Build the app and open the Cheatsheet Workbench on 15 sampled generated tools (a mix of system
  tools, Homebrew tools, subcommand tools). Check: flags list, form controls, explain sentence,
  Tab completion, no false "unknown flag" warnings. Note any parser failure pattern and fix the
  generator.

## Phase 3: hand-curate the high-impact tools (ongoing)

Promote tools from `.generated` to `.checked` by hand, in this order:

1. Destructive or system-changing tools: `dd`, `diskutil` (already there; fill gaps), `rm`-like
   (`srm`, `trash`), `kill`-like (`pkill`, `killall`), `chflags`, `csrutil`, `nvram`, `launchctl`
   subcommands, `brew` (uninstall, cleanup), `docker`/`kubectl`/`terraform` subcommands
   (delete, destroy, prune).
2. Most-used developer tools by tldr popularity: `kubectl`, `terraform`, `gh`, `aws`, `npm`/`yarn`/
   `pnpm`, `pip`, `go`, `cargo` gaps.
3. For each: man page plus a real run of every `kind:`, `conflicts:`, `overrides:` and `risk:` you add.

Add a `golden` explainer sentence for each promoted tool in the harness corpus, as the existing 70
have.

## Deliverables

- `scripts/metadata-inventory.py`, `scripts/metadata-generate.py` (committed)
- `Sources/iTERMiNAL/Input/CommandSpecsGenerated.swift` (committed; header says how to regenerate)
- parser + `confidence` change in `CommandSpecs.swift`, validator/explainer behaviour for
  `.generated`
- updated `command-metadata.md` and `command-metadata-coverage.md`
- `build/metadata/not-installed.txt` summarised in the PR description: which of the 1,000 got specs,
  which could not
- `input-logic-check` passes and CI is green. Split into several PRs: (1) tooling and parser,
  (2) system tools, (3) Homebrew tools, (4) hand-curated promotions.

## Safety while probing

- Run only `man`, `--help`, `-h`, `help`, `--version` on tools you did not write. No other
  arguments, no stdin, 3 s timeout, run in a scratch directory.
- Skip anything interactive or long-running (`top`, `vim`, `less`, `ssh`, `nc`, installers).
  Keep a skip list in the inventory script.
- Probing `kind:` values means running the tool: only on tools that are read-only for the probe
  (`wc`, `sort`, `head`), never on `rm`, `dd`, `diskutil`, `launchctl` or anything that writes.
