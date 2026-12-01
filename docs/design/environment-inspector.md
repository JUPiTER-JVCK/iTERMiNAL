# Design: the Environment inspector (variables and `PATH`)

Status: **implemented**. Kept as the design record; see *What shipped
differently* at the end.

## Goal

For the terminal in focus, answer three questions:

1. **What is on `PATH`, in what order, and what is wrong with it?** Duplicates,
   folders that don't exist, relative entries, folders anyone can write to.
2. **Which `python` runs?** Every match on `PATH`, in order, with the one that
   wins marked and links resolved — `which -a`, explained.
3. **What environment does this shell have?** Names and values, with
   secret-looking values hidden until clicked, and the variables iTERMiNAL
   itself set marked as such.

The inspector says exactly how it knows each thing. A list that looks complete
but is stale is worse than a short one with a date on it.

## What exists today

- **`ForegroundProcess`** reads a process's arguments with `KERN_PROCARGS2`.
  The same buffer also holds the process's **environment as it was when it
  started** — no help from the shell is needed, but changes made after start
  aren't there.
- **`ProcessDirectory`** reads a shell's working folder from the kernel
  (`proc_pidinfo`), for any local shell.
- **What the app puts in a new shell's environment** (`SessionLaunch`):
  `TERM`, `COLORTERM` (or removes it), `LANG` when unset, `TERM_PROGRAM`,
  `PATH` with the bundled tools' folder **appended** (`ToolsPath.appending`,
  so the person's own `rg` and `bat` win), and the colour variables from
  `OutputColors` (`LS_COLORS`/`LSCOLORS`, `LESS_TERMCAP_*`). With shell
  integration it also sets `ZDOTDIR` and `ITERMINAL_NONCE`
  (`ShellIntegration`); the wrapper `.zshenv` puts `ZDOTDIR` back and removes
  the nonce from the shell's environment at once.
- **The zsh hooks** (`__iterminal_preexec`, `__iterminal_precmd`) send OSC 633
  marks: `A`, `C`, `D;<status>`, and `E;<nonce>;<line>` for the command line,
  signed with the nonce so printed text can't pose as it.
- **`SecretRedactor`** masks values shaped like credentials, best effort.
- The quick reference strip already **follows the focused terminal**, local or
  remote, and knows which is which.

## Approach

### 1. Where each fact comes from

| Fact | Source | Holds for |
| --- | --- | --- |
| `PATH`, live | zsh hook: a new signed mark, sent only when `PATH` changed | Local zsh with shell integration on |
| `PATH`, at start | `KERN_PROCARGS2` of the shell | Any local shell |
| Environment, at start | `KERN_PROCARGS2` of the shell | Any local shell |
| Environment of the running program | `KERN_PROCARGS2` of the foreground process (via `ForegroundProcess`) | A local program running in front, such as `python app.py` |
| Remote sessions | — | Nothing: the far end is out of the kernel's sight |

Every list is headed with its source: "As this shell started, 14:02 — changes
made by `.zshrc` and later `export`s are not shown", or "Live, from the shell,
updated at the last prompt". A remote tab shows one line, "The environment on
`host` can't be read from this Mac", and nothing else.

**Why the program in front matters.** At a prompt, the shell's start
environment misses everything `.zshrc` did. But a program started from that
prompt inherited the shell's *current* exports, so for a running `python`,
`node` or `make`, its start environment **is** what that program sees. The
inspector shows it as its own section, "What `python3` was started with",
which is often the question being asked.

### 2. A live `PATH` from the hook

The zsh integration gains one mark. In `__iterminal_precmd`, after `D`, the
hook compares `$PATH` with what it last sent and, only if it changed, sends:

```
ESC ] 633 ; P ; <nonce> ; Path=<value, escaped as E's line is> BEL
```

- **Signed with the nonce, as `E` is.** A `PATH` read from output would let any
  printed text change what the inspector says runs.
- **Only `PATH`.** It isn't a secret, and it is the one variable people most
  often need live. Other variables are not sent — see §5.
- **Changed-only,** so a prompt costs one string comparison.
- `ShellIntegration.parse` gains a `.path(String)` mark, with the same
  strictness as the others (size cap, escapes, no trailing fields). It is
  checked in the logic check, and in a real zsh by
  `scripts/shell-integration-check`, including `PATH` changed by `rehash`, a
  `path+=` in a function, and a `PATH` containing `;` and non-ASCII.

### 3. `PATH` analysis (`PathAnalysis`, Foundation only)

Given a `PATH` string and a file system to ask (a protocol, so the checks can
fake one):

- **Entries** in order, numbered, each with notes:
  - *Missing* — no such folder.
  - *Not a folder.*
  - *Duplicate of #3* — the later copy never decides anything.
  - *Relative* — `.`, an empty entry (`::`, a leading or trailing `:`) or
    `bin/`, which all mean "wherever the shell is", so a program dropped in a
    project folder can stand in for a system one. Shown in the warning colour.
  - *Writable by others* — the folder or a parent is group- or world-writable
    by someone other than you: anyone with that access could put a program
    there.
  - *Added by iTERMiNAL* — the bundled tools' folder, with the note that it
    comes last on purpose.
  - *From `/etc/paths`* or *`/etc/paths.d/<file>`* — the entries `path_helper`
    adds, read from those files, so the person can see why `/usr/local/bin` is
    there without having written it anywhere.
- **Which runs:** a field taking a command name and listing every executable
  of that name along `PATH`, in order. The first is marked **runs**, the rest
  **shadowed**, each with its link target resolved and, for a Homebrew path,
  the formula's folder. A bundled tool is marked "bundled with iTERMiNAL".
  Underneath, plainly: "Aliases, shell functions, builtins and zsh's command
  hash come before `PATH`, and can't be seen from here — `type -a <name>` in
  the shell shows them."

### 4. Environment list

- Name, value, and a source tag: *set by iTERMiNAL* (from the list in §"What
  exists today", computed by the same code that sets them, not a copied list),
  or nothing.
- **Hidden by default** when the name says secret (`*TOKEN*`, `*SECRET*`,
  `*PASSWORD*`, `*_KEY`, `*CREDENTIAL*`, `AWS_SESSION_TOKEN`, …) or the value
  is something `SecretRedactor` would mask. A hidden value shows as dots and
  its length. **Reveal** shows it in place, for that row, until the panel
  closes. **Copy** copies the real value, and the row says so.
- **`ITERMINAL_NONCE` is never shown,** not even as dots. It is still in the
  shell's start environment as the kernel reports it, though the shell
  removed it at once. Leaving it off the list keeps the app from displaying the
  code the integration's marks are signed with.
  (That a process running as the same user can read it through
  `KERN_PROCARGS2` is a property of the existing design: the nonce guards
  against text printed to the terminal, not against local processes, which
  could already write to the terminal anyway. This is recorded here so it
  isn't rediscovered as a surprise.)
- Values that are `PATH`-like (`PATH`, `MANPATH`, `INFOPATH`, `PYTHONPATH`,
  `DYLD_*`) open in the §3 entry view.
- Filter by name or value (values only for visible rows, so a filter can't be
  used to confirm a hidden secret one guess at a time).

### 5. What is deliberately not live

The full environment is shown **at start** only, never live, in v1. Sending it
from the hook at each prompt would put every secret in the environment through
the terminal's data stream each time, where a recording, `tmux` passthrough or
a future feature could catch it. Only `PATH` goes that way.

A live environment on request is possible later: the hook would send it once,
signed, only when the app has created a per-shell request file in the
integration's private folder, which the hook checks with one `stat` per prompt.
It needs its own security review first, so it is listed under *Out of scope*.

### 6. Where it appears

- **A panel,** `SidePanel.environment`, titled **Environment**, that follows
  the focused terminal as the quick reference does. Sections: `PATH`, Which
  runs, Program in front (only when there is one), Environment. It has a rail
  item, a Settings → Panels page, and an entry in the panels menu and the
  command palette, and no default shortcut in v1.
- **The terminal's right-click menu:** *Inspect Environment…* opens the panel
  on that terminal. *Which `<word>`?* appears when the selection is a single
  word, and opens the panel with that word in Which runs.
- **No API command in v1.** An API call that returns environment values would
  give any script with the API token every secret in every tab. If it is
  added, it should return names and `PATH` only.

## Implementation order

1. `PathAnalysis` with a fake file system in the logic check: every note, the
   `path_helper` sources, relative and empty entries, duplicates with trailing
   slashes, `which`-style resolution with links.
2. Start environment from `KERN_PROCARGS2` (extending `ForegroundProcess`'s
   reader, never surfacing `ITERMINAL_NONCE`), the iTERMiNAL-set tags, and
   secret hiding.
3. Panel following focus: `PATH` (at start), Which runs, Environment, Program
   in front.
4. The `P` mark: hook, parser, zsh checks, the live `PATH` replacing the start
   one when present.
5. Right-click entries; README (a feature paragraph, and the shell-integration
   section gains a line about the `P` mark: what is sent, and that it is
   `PATH` only).

## Out of scope for v1

- A live full environment (§5), and any API command that returns environment
  values (§6).
- bash and fish. The `P` mark needs their hooks, which shell integration
  doesn't have yet.
- Remote hosts. That would mean running `env` over `ssh`, which is
  `host.exec`'s business and would want the same secret handling.
- Editing variables or `PATH` here. The inspector explains what is set; your
  shell's files are where it is changed.
- Aliases, functions and the command hash (§3) — the shell alone knows them.

## What shipped differently

- **"Set at launch" is worked out, not listed.** A variable is tagged *this tab*
  when its value is not what the app itself was started with, and *iTERMiNAL*
  when it is one of the names `ProcessEnvironment.namesSetByApp` gets by asking
  `OutputColors.environment` and `ShellIntegration.zshEnvironment` — the code
  that sets them — plus `TERM`, `COLORTERM` and `TERM_PROGRAM`.
- **Writable by others** counts a folder anyone can write to, a folder above it
  anyone can write to without the sticky bit, and a folder owned by someone who
  is neither root nor you. A folder only its group can write to is not counted:
  Homebrew's `/usr/local/bin` on Intel Macs is one, for the admin group.
- **The `P` mark's checks** run in a real zsh in `scripts/shell-integration-check`:
  once at the first prompt with `PATH` as `.zshrc` left it, not again while it
  stays the same, exactly (spaces, backslashes, UTF-8, semicolons) when it
  changes, under hostile options (`KSH_ARRAYS`, `NO_UNSET`, …), and not at all
  over 4000 characters. The command-line scenarios set `P` aside when they
  compare their own marks.
- **The panel reads on demand** — on appearing, on a change of focus, when a new
  `PATH` arrives, and on its refresh button — rather than on a timer.
- **No Settings → Panels page:** there is nothing to set.

