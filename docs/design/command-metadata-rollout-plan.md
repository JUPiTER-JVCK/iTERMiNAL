# Plan: command metadata for the 1,000 cheatsheet programs

Run this on a Mac, in a Claude Code session in the repo root. The macOS man pages and the tools
themselves are the source of truth, and they cannot be checked from Linux.

## Goal

Every program in `scripts/cheatsheet-programs.txt` (about 930 beyond the 70 in `CommandSpecs`) shows
its flags and subcommands in the Cheatsheet Workbench, is explained in a sentence, and is checked
by the validator, without wrongly warning about valid commands.

Read first: `docs/design/command-metadata.md`, `docs/design/command-metadata-coverage.md`, the
format comment above `enum CommandSpecs` in `Sources/iTERMiNAL/Input/CommandSpecs.swift`, and
`scripts/tldr-convert.py`.

## Rules that must not be broken

1. **Never guess.** `kind:`, `risk:`, `conflicts:`, `overrides:` and `requires:` go in only after
   checking the man page and trying the tool. If unsure, leave them out. A wrong "must be a number"
   costs more trust than the check earns.
2. **Do not mix confidence levels.** The hand-checked table (`CommandSpecs.text`) stays as it is.
   Generated specs go in a separate file and are marked as unverified.
3. **Generated tools must not warn on unknown flags.** A flag the generator missed would otherwise
   make a valid command look wrong. Give them a lower tier (see Phase 1).
4. `CommandSpecs.problems` must stay empty, and CI (`input-logic-check`, the golden sentences and
   `checkRiskParity`) must stay green. Do not edit golden or parity corpora to make a run pass.
5. Do not add a third risk reading. Do not add a command to `CommandExplainer.phrase`; the table is
   where commands go.

## Phase 0: measure (about 1 hour)

- Run `input-logic-check --report-metadata` and note the current counts.
- Write a script `scripts/metadata-coverage.py` that lists, for the 1,000 programs: has a spec,
  has tldr examples, is installed locally (`command -v`), has a man page (`man -w`).
- Decide the ordering: installed + man page first, then the rest. Programs not installed locally
  (brew-only tools, `kubectl`, `terraform`) get their flags from `--help` output or are done last.

## Phase 1: tiers in the code (about half a day)

- Add a second table, `CommandSpecsGenerated.swift`, parsed by the same `parse` function and
  looked up after `CommandSpecs.table`. A spec found only there is `tier: generated`.
- For a generated spec: flags and subcommands complete and explain, but an unknown flag gives no
  warning, and `risk.unassessed` still lists the tool, because nothing was assessed.
- Extend the `CommandSpecs.problems` check to cover both tables and to forbid the same tool in both.
- Add tests: a generated tool accepts an unlisted flag silently; a hand-checked tool still warns.
- Update `command-metadata.md` to describe the two tiers.

## Phase 2: the generator (about 2 days)

`scripts/gen-command-specs.py`, run by hand on the Mac, never in CI (its output is committed).

For each program:
1. **Flags** from `man -P cat <tool> | col -b` (or `<tool> --help` when there is no man page).
   Parse the OPTIONS or FLAGS section: names, aliases (`-n, --line-number`), the `<value>`
   placeholder, and the one-line description (at most `maxDetailLength` = 64 characters, no full
   stop, as the table requires).
2. **Subcommands** from the man page's command list or `--help`; for tools with subcommand pages
   (`git-reset`, `docker-run`), from the tldr section titles that already exist.
3. **`does`** from the first sentence of the man page NAME line or the tldr page title.
4. **`arg`** only when tldr's examples agree on the shape (for example `{{path/to/file}}` last).
5. Leave `kind:` as plain text, from the placeholder name only, as `ValueKind.inferred` already does.
6. Emit lines in the existing format, sorted, into `CommandSpecsGenerated.swift`.
7. Log every tool the parser could not read into `scripts/metadata-gaps.txt`, with the reason.

Validate with `CommandSpecs.problems` and the existing parse. Fix the generator, not the output.

## Phase 3: pilot on 50 tools (about 1 day)

- Pick 50 across kinds: simple (`wc`), many flags (`rsync`), subcommand tools (`brew`, `docker`),
  GNU-style (`jq`), odd man formats (`ffmpeg`).
- Review every generated line against the man page. Record the error rate and minutes per tool.
- **Decision gate.** If more than about 10% of lines are wrong, improve the parser before scaling.
  Report the numbers; do not continue past this point without them.

## Phase 4: scale (about 2-3 days, mostly review)

- Run on all 930. Commit in batches of 100 so each diff is reviewable.
- Spot-check 1 in 10 per batch, plus every tool in `metadata-gaps.txt`.
- Fix the table where the parser is wrong; fix the parser when the same mistake repeats.

## Phase 5: hand-curate the risky and most-used tools (ongoing, about 100-150 tools)

Move a tool from the generated table into `CommandSpecs` only after full verification, with `kind:`,
`risk:`, `conflicts:`, `overrides:` and `arg` lines. Order of priority:
1. Destructive or system-changing: `dd`, `rm`, `diskutil`, `kill`, `sudo`, `chmod`, `chown`, `launchctl`.
2. Cloud and infra: `kubectl`, `terraform`, `gcloud`, `az`, `aws`.
3. Package managers and VCS: `brew`, `npm`, `pip`, `cargo`.
4. The rest by tldr popularity.

Also work down the existing gaps in `command-metadata-coverage.md` (135 value flags with no `kind:`).

## Done means

- `CommandSpecs.problems` is empty and CI passes.
- Every program in `scripts/cheatsheet-programs.txt` has a spec in one of the two tables.
- A random sample of 20 generated tools, opened in the Workbench, shows correct flags with no false
  warnings.
- `command-metadata.md` and the coverage report are regenerated and current.

## Total effort

About 6-8 working days for Phases 0-4 (the generator and the review), then Phase 5 spread over time.
The review time per tool is the number to measure in Phase 3 and to re-estimate from there.

## Prompt to give Claude Code

> Read `docs/design/command-metadata-rollout-plan.md` and the docs it links. We are on a Mac.
> Start with Phase 0 and Phase 1, then stop and show me the results before writing the generator.
> Follow the rules section exactly: never guess `kind:`, `risk:`, `conflicts:` or `overrides:`.
