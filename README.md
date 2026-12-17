# iTERMiNAL

iTERMiNAL is a native macOS terminal built with SwiftUI, AppKit, and [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) (`v1.20.0`). There is no Electron runtime and no web wrapper — it ships as a Universal (`arm64` + `x86_64`) binary for macOS 14.0 (Sonoma) and later.

It combines a terminal workspace with a chat-style **Spaces** sidebar, a floating syntax-highlighted composer, an offline **Command Studio** workbench, **Web Studio** (HTTP requests, Site Explorer, and 13 Network views), a `#HEX` binary and digital-forensics inspector, a 33-tool **Bytes** toolkit, SSH/Mosh/SFTP/VNC/Proxmox remote workflows, a **Local-only AI** assistant with mandatory request review, and a scoped local scripting API.

> **Download:** Grab the latest versioned release from [`releases/latest`](https://github.com/JUPiTER-JVCK/iTERMiNAL/releases/latest) (currently `v7.0.4`). Builds are ad-hoc signed with Hardened Runtime, not notarized, so clear the browser quarantine attribute before opening: `xattr -dr com.apple.quarantine iTERMiNAL.app` (or Right-click → Open). See [Running it](#running-it).

[Wiki Home](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Home) · [Screenshot Tour](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Screenshot-Tour) · [Web Studio](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Web-Studio) · [Command Studio](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Composer-and-Command-Studio) · [#HEX & Bytes](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/HEX-Binary-Inspector-and-Forensics) · [Security Model](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Security-Privacy-and-Backup) · [Scripting API](#scripting-api)

<p align="center">
  <img src="docs/images/workspace.png" alt="iTERMiNAL main window showing the Spaces sidebar, terminal pane, floating composer, and icon rail" width="900">
</p>

<table>
  <tr>
    <td width="50%">
      <img src="docs/images/split-panes.png" alt="Recursive split panes showing two terminals, an embedded Files pane, and a minimized composer pill" width="100%">
      <br><sub>Recursive split panes (terminals, embedded Files pane, and minimized composer pill)</sub>
    </td>
    <td width="50%">
      <img src="docs/images/http-client.png" alt="Web Studio Requests mode with Library drawer, Headers and Params, Authorization, and formatted JSON response" width="100%">
      <br><sub>Web Studio: Requests (Headers, Params, Authorization), Collections, Extract, Site Explorer, and Network</sub>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/images/ai-assistant.png" alt="Floating composer with AI assistant response and reviewable command output" width="100%">
      <br><sub>Local-first AI assistant with mandatory request review and per-Space policies</sub>
    </td>
    <td width="50%">
      <img src="docs/images/terminal-tools.png" alt="Bundled CLI tools running in the terminal: imgcat inline image, bat syntax-highlighted source, and ripgrep matches" width="100%">
      <br><sub>Bundled tools: imgcat, bat, and ripgrep (plus superfile, btop, and Symbols Nerd Font Mono)</sub>
    </td>
  </tr>
</table>

See all 34 screenshots in the full [Screenshot Tour](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Screenshot-Tour) on the Wiki.

---

## Features

### Terminal, Spaces & Window
- **Spaces, tabs, and recursive splits:** Group tabs into color-accented **Spaces** with pinned tabs, 4 leaf pane types (`terminal`, `browser`, `files`, `http`), pop-out panes and panels (`820×520`), a bottom terminal dock, and a customizable icon rail (**15** side panels, **7** pinned by default: Tasks, Browser, Files, Notes, Web Studio, `#HEX`, Command Studio).
- **SwiftTerm engine with opt-in extras:** Powered by SwiftTerm `v1.20.0`, with opt-in experimental Metal GPU rendering, HDR cursor glow on HDR displays, 20%–100% background opacity, 6 cursor styles, 9 `TERM` profiles, and local-only Terminal Profiles.
- **zsh shell integration and Terminal Session History:** Opt-in `ZDOTDIR` wrapper emits 128-bit nonce-signed OSC 633 markers (`A`, `C`, `D`, `E`, `P`) plus OSC 7 working-directory updates. The Session History window tracks commands, up to 100 bookmarks, side-by-side output comparison, Block AI inspection, opt-in 4 Hz plain-text in-memory recording (capped at 600 s and 2 MiB), and per-session resource budgets (`Compact`, `Standard`, `Expanded`).
- **Command Palette, Task Manager, and macOS integration:** `⌘K` searches actions, Spaces, tabs, and files; `⌥⌘T` monitors running processes and tasks; Menu Bar Extra, Finder `Open With` / Services, and 8 macOS Shortcuts App Intents (never auto-executing Return).
- Read more → [Spaces, Panes & Window Layout](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Spaces-Panes-and-Window-Layout) · [Terminal, Shell Integration & History](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Terminal-Shell-Integration-and-History)

### Floating Composer & Command Studio
- **Floating Composer:** Draggable command card (collapses to a 32 pt pill with `⇧⌘M`) targeting the active terminal, the composer's own shell, or the AI assistant. Includes live syntax highlighting, optional auto-pairing, `⌃R` fuzzy history (5,000 in-memory entries + 512 KiB tail of shell history), tab completion, inline `CommandNotes` / `CommandRisk` advisories, reusable Skills (up to 4,000 chars), and private `ComposerLog` retention.
- **Command Studio:** Unified 7-section offline workbench (`Reference`, `Build`, `Explain`, `Validate`, `Learn` [2 offline lessons], `History`, `Saved` [Skills + Favorites/Collections/Notes]).
- **Deep offline command catalog:** **224** curated programs with **1,626** recipes, **223** `CommandSpecs` tools (**3,621** top-level + **439** subcommand = **4,060** option definitions, **271** subcommands, **447** OS/implementation variants), **1,175** `CommandSamples`, dual-mode `Auto`/`Letters`/`Words` BM25 search, `/usr/bin/man` reader, offline dry-run preview, stream routing, BSD/GNU/BusyBox variant comparison, and local prerequisite checks.
- Read more → [Composer & Command Studio](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Composer-and-Command-Studio)

### Web Studio (Requests, Site Explorer & Network)
- **Requests mode:** 7 preset HTTP methods plus custom RFC 9110 tokens (≤32 chars), plain `http://` blocked off loopback, `BuilderReplacementGate`, Library drawer (`.http`/`.rest` collections, `http-client.env.json`, Postman v2.0/v2.1 up to 20 MB, cURL import, redacted History & Browser Visits), byte-preserving **Params**, Keychain-only **Authorization** (`No Auth`, `Basic`, `Bearer Token`, `API Key (header)`) with conflict refusal and redirect host pinning, and Copy as cURL / Python / JS / Go / Swift.
- **Response & Extract:** 4 response tabs — **Body** (with Response Comparison), **Headers**, **Extract** (Content/Resources/Analysis, CSS/XPath/JSONPath/Regex queries up to 5,000 rows, CSV/XML parsing, opt-in Image Previews, quarantined Asset Downloads, 12,000-char AI Extraction), and **Connection** (TLS/cipher details, timing waterfall, X.509 PEM/DER export, PKCS #12 trust store, Open in `#HEX`, security headers).
- **Site Explorer (3 pages):** Non-brute-forcing **Console**, polite RFC 9309 **Crawl** (1 per pane, `robots.txt` enforced, sequential concurrency 1, configurable ceilings up to 200 pages / depth 4), and read-only **Site Map** tree.
- **Network (13 pages in 4 groups):** `Summary` (`Overview`), `Diagnostics` (`Host Lookup`, `IP Calculator`, `Port Reference`), `Local Network` (`Interfaces`, `Routing Table`, `Neighbors` [ARP/NDP], `Sockets`, `Activity Log`), and `Infrastructure` (`Assets`, `SSH`, `Tunnels`, `Proxmox`).
- Read more → [Web Studio](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Web-Studio)

### Binary Forensics (`#HEX`), `Bytes`, Data & Developer Panels
- **`#HEX` binary inspector:** 8 modes (`Hex`, `Bits`, `Structure`, `Map`, `Files`, `Strings`, `Compare`, `Bookmarks`), lazy random-access over arbitrary regular files, piece-table editing with atomic saves (APFS clone-patch when overwrite-only, `.bak` backups, write-protection for hard-linked/stale/empty/`pcap`/`pcapng` files), **27** registered structure parsers, **40+** magic signatures, **19** embedded file carvers, **11** PDF caution rules, Hilbert-curve Byte Map, Shannon entropy, and 256×256 Digram.
- **Digital Forensics Evidence Packages:** Immutable `.iterminal-evidence` bundles (`0400` payload + `record.json` ≤4 MiB) with double-read SHA-256 verification under `flock` + `RENAME_EXCL`, POSIX `stat` + xattr metadata, hash-chained chain-of-custody logs, interrupted-capture recovery, signature mismatch detection, synchronized paired hex comparison, local UTC log timeline, and AI Evidence Summary.
- **`Bytes` & Data Explorer:** **33** in-memory developer tools across 5 groups in **Bytes** (with 4 KiB tool-to-tool carry), plus **Data Explorer** for **JSON, JSONL, YAML, and TOML** (up to 50 MB decimal, 10 tabs, JSONPath, lossless-warning conversions).
- **Browser, Files, Environment, Containers, and Notes:** Built-in WebKit Browser (pinned tabs, 8 User-Agent presets, DevTools, Network/Visit logs), local + SFTP File Browser (Quick Look staging ≤50 MB, 3-layer sanitized Markdown preview ≤5 MB, `Analyze Log…`), local Environment Inspector (`KERN_PROCARGS2` + OSC 633 PATH audit), local Containers monitor (Docker/Podman/nerdctl with live `events`), and multi-tab Space-independent Notes.
- Read more → [#HEX Binary Inspector & Forensics](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/HEX-Binary-Inspector-and-Forensics) · [Bytes Toolkit & Developer Panels](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Bytes-Toolkit-and-Developer-Panels)

### Remote Sessions, SFTP, VNC & Proxmox
- **SSH, Mosh, and Custom transports:** Reads `~/.ssh/config` via `ssh -G`, guards against leading-`-` injection, supports jump hosts (`-o ProxyJump=`, ≤5 hops), 4 agent-forwarding modes, `ControlMaster` sign-in sharing (`0700` socket directory), SFTP (`BatchMode=yes` with safe hard-link upload staging), `HostShorthand` brace/range expansion (≤32 targets), SSH public-key listing + `ssh-copy-id`, and opt-in `AutoReconnect` (exit `255` only, exponential backoff).
- **Tunnels, ports, and discovery:** Per-host, background (`ssh -N`), and on-demand local port forwards (`127.0.0.1`, ports `1024–65535`), remote listening-ports scanner (512 ports, 60+ services), and browse-only Bonjour discovery (`_rfb`, `_ssh`, `_sftp-ssh`, `_http`).
- **Built-in VNC/RFB & Proxmox VE:** Native VNC/RFB 3.3–3.8 viewer (`None` + DES `VNC Auth`, `Raw`/`CopyRect`/`DesktopSize`, SSH-tunneled) and Proxmox VE client (port 8006, SHA-256 certificate pinning shared with Browser/noVNC, QEMU/LXC control).
- Read more → [Remote Sessions, SSH, SFTP, VNC & Proxmox](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Remote-Sessions-SSH-SFTP-VNC-and-Proxmox)

### Local-First AI Assistant & Automations
- **Providers & Local-only AI:** 5 presets (`OpenAI`, `Claude`, `Ollama`, `LM Studio`, `Custom`) with loopback `/models` discovery, endpoint-scoped Keychain storage (`assistant.endpoint.<baseURL>`), `AssistantNoRedirects`, and a hard **256 KiB** payload cap. Per-Space policies support **Local-only AI** (`127.0.0.1` / `[::1]` literal hosts only, zero remote fallback, imported-endpoint re-approval).
- **Mandatory review across 9 entry points:** Every outgoing prompt (`@ai`, Composer Chat, Explain/Fix it, Command Comparison `"Review Change…"`, Terminal Block AI, Log Analysis, Web Studio AI Extraction, Command Studio Ask AI, `#HEX` Evidence Summary) opens the **Assistant Request Review** window showing the exact serialized wire JSON after best-effort `SecretRedactor` pass. Nothing executes automatically.
- **Automations:** 5 triggers (`commandFinished`, `sessionEnded`, `attention`, `outputMatches`, `schedule`) and 4 non-executing actions (`notify`, `mark`, `offerSkill`, `openTab`), with cooldowns (`10s–86,400s`), a global limiter (**20 firings / 60s**), missed-schedule logging, and Emergency Stop.
- Read more → [AI Assistant & Local-Only AI](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/AI-Assistant-and-Local-Only-AI) · [Automations & Scripting API](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Automations-and-Scripting-API)

### Bundled Tools, Themes & Customization
- **Bundled CLI tools:** Ships SHA-256-verified copies of `superfile 1.6.1`, `btop 1.4.8` (built from source with dynamic theming), `ripgrep 16.0.0`, `bat 0.27.0`, `imgcat 1` (25 MiB cap), and `Symbols Nerd Font Mono 3.5.1` (process-only font cascade).
- **Themes, Workspace Frame, and Ghostty:** **10** WCAG-checked App Themes (AAA `7.0` primary / AA `4.5` secondary), **12** Accent colors + Custom, **34** built-in Terminal Themes + 16-color Theme Editor, Ghostty theme import (≤64 KiB), app-local font import (≤50 MiB), and `contrib/ghostty/` with 34 exported `iterminal-*` themes plus companion configs (`starship`, `btop`, `yazi`, `fzf`, `fastfetch`).
- Read more → [Appearance, Themes, Fonts & Ghostty](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Appearance-Themes-Fonts-and-Ghostty) · [Bundled Tools & Keyboard Shortcuts](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Bundled-Tools-and-Keyboard-Shortcuts)

---

## Requirements

- **Running iTERMiNAL:** macOS 14.0 (Sonoma) or later on Apple Silicon (`arm64`) or Intel (`x86_64`).
- **Building from source:** Xcode 26 or later (required to compile `Resources/AppIcon.icon` Icon Composer artwork on macOS 26 for release builds) and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`2.49.0` pinned in `scripts/tools.env`).

---

## Running it

### Download a build (no Xcode needed)

Download the latest versioned release from [`releases/latest`](https://github.com/JUPiTER-JVCK/iTERMiNAL/releases/latest) or a recent per-commit **Build _n_** prerelease from [Releases](https://github.com/JUPiTER-JVCK/iTERMiNAL/releases):

```sh
unzip iTERMiNAL-*.zip
xattr -dr com.apple.quarantine iTERMiNAL.app
open iTERMiNAL.app
```

Every published build is **ad-hoc signed** with Hardened Runtime enabled, and CI verifies the bundle signature before publishing. Because the project does not yet hold an Apple Developer ID certificate, builds are not notarized and macOS Gatekeeper blocks browser-downloaded copies until you clear `com.apple.quarantine` (or use Right-click → Open). An unsigned copy is unsupported because macOS ties per-app permissions (such as Local Network) to a signature.

### Build from source

```sh
brew install xcodegen
xcodegen generate
xcodebuild -project iTERMiNAL.xcodeproj -scheme iTERMiNAL -configuration Release build
```

Or open `iTERMiNAL.xcodeproj` in Xcode 26 and run the `iTERMiNAL` scheme. CI pins `XcodeGen 2.49.0` in `scripts/tools.env`; if a newer Homebrew XcodeGen causes project-generation issues, use the pinned version.

A fresh checkout builds without the optional bundled tools (`superfile`, `btop`, `ripgrep`, `bat`, `Symbols Nerd Font Mono`) and notes their absence where each would appear. To bundle them into `Vendor/`, see [Installation & Getting Started](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Installation-and-Getting-Started) and [Bundled Tools & Keyboard Shortcuts](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Bundled-Tools-and-Keyboard-Shortcuts).

### Cutting a release

CI sets the app's About-box version from the release tag or workflow input (keep `MARKETING_VERSION` in `project.yml` aligned with the latest stable release for local builds). This repository uses **immutable GitHub releases**, so every tag can back one release permanently and cannot be reused.

- **From GitHub Actions:** Run the **Build** workflow with a `version` input (for example, `7.1.0` or `v7.1.0`). CI builds and verifies the universal bundle first, then creates the unused tag and release.
- **Or push a version tag:**

```sh
git tag v7.1.0 && git push origin v7.1.0
```

CI attaches the universal `.zip` and generates release notes from the previous `v*` tag.

---

## Scripting API

The local scripting API is **disabled by default**. Enable it in **Settings → Security**, install the bundled `iterminalctl` CLI to `~/.local/bin/iterminalctl`, and issue a scoped **Client Grant** (`APIGrant`, up to 64 grants, TTL 60 s to 30 days, optional Space/workspace scope). Terminal input and browser control each require their own global switch, and **Emergency Stop** immediately disconnects API clients, pauses Automations, and persists across launches.

```sh
iterminalctl --keychain ping
iterminalctl --client CLIENT_UUID tab.list
iterminalctl --client CLIENT_UUID terminal.capture session=SESSION_UUID
iterminalctl exec --client CLIENT_UUID web1 uptime
```

| Command | Parameters |
| --- | --- |
| `help`, `ping`, `app.info` | — |
| `workspace.list`, `workspace.create` | `name` |
| `tab.list`, `tab.create`, `tab.select`, `tab.close` | `id`, `workspace`, `directory`, `connection` (saved host by name or UUID) |
| `pane.list`, `pane.split`, `pane.close` | `direction` (`horizontal` or `vertical`), `kind` (`terminal`, `browser`, `files`, `http`), `connection` |
| `terminal.send`, `terminal.capture` | `text`, `newline`, `session` |
| `terminal.reconnect` | `session` |
| `browser.open` / `newTab` / `navigate` / `eval` / `click` / `fill` / `text` / `html` / `wait` / `screenshot` | `url`, `selector`, `value`, `script`, `timeout`, `path`, `pane` (browser pane UUID or `panel`), `direction` (for `browser.open`) |
| `files.list` | `path`, `connection`, `hidden` |
| `connection.list` | — |
| `host.exec` | `host`, and `command` (shell line) or `argv` (word list, each quoted), `timeout` (default 30 s, max 120 s) |
| `subscribe` / `unsubscribe` | `events` |
| `automation.list`, `automation.setEnabled` | `id`, `enabled` |
| `data.open` | `text` or `path`, `format` (`json`, `jsonLines`, `yaml`, `toml`), `title` |

The wire protocol is newline-delimited JSON (NDJSON) over a `0600` Unix domain socket (`api.sock` inside a `0700` directory, locked with `flock`):

- **Request size:** Maximum **1 MiB** (`1,048,576` bytes, excluding newline); oversized lines receive an error and close the connection.
- **Connections:** Maximum **32** concurrent connections (subscriptions included); a 33rd connection is **closed immediately without an error reply**.
- **Reply timeout:** **150 seconds** per request (exceeding the 120 s cap on `host.exec` and `browser.wait`).
- **`host.exec` guardrails:** Requires an explicit all-workspaces grant and per-host *Allow scripted commands* opt-in (off by default and stripped on `.iterminal` import); runs non-interactive `BatchMode` SSH only, max 3 concurrent, 200,000-char stdout/stderr caps, exit codes `124` (timeout), `125` (could not run), `255` (SSH or remote exit 255).

See [Automations & Scripting API](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Automations-and-Scripting-API) for the complete grant model, Keychain token options, `host.exec` rules, and `iterminalctl` CLI reference.

### Event stream

Clients with `subscribe` receive NDJSON events scoped to their grant (workspace-scoped grants receive only the 16 events whose workspace ownership can be verified):

```sh
iterminalctl --client CLIENT_UUID subscribe
iterminalctl --client CLIENT_UUID subscribe events=session.exited,tab.created
```

| Event | Fires when |
| --- | --- |
| `session.started` / `session.exited` | A terminal session launches or exits (`exitCode` matches `$?`, `128 + signal`, or `-1` if unknown) |
| `session.directory` / `session.title` | The shell reports a new working directory or title |
| `session.activity` | A session repaints (debounced to 4/sec) |
| `session.attention` | Bell, OSC 9, or OSC 777 arrives from a pane (debounced ~1 s) |
| `session.command.finished` | A command finishes in a zsh tab with shell integration (`exitCode` and `seconds`, never the command text) |
| `session.link` | The user clicks a link in a terminal |
| `automation.fired` | An Automations rule triggers (`rule`, `name`, `action`, and `session` when terminal-scoped) |
| `tab.created` / `tab.closed` / `tab.selected` | Tab lifecycle changes |
| `workspace.created` / `pane.split` / `pane.closed` | Space and split-pane layout changes |
| `browser.navigated` | A browser pane finishes loading |
| `browser.tab.created` / `browser.tab.closed` | Browser panel tab lifecycle changes |
| `dock.session.created` / `dock.session.closed` / `dock.session.moved` | Bottom terminal dock lifecycle or pane-to-dock move |
| `composer.session.created` | The composer starts its own shell |
| `tool.started` / `tool.stopped` | A bundled tool panel (`btop` or `superfile`) starts or leaves the layout |
| `http.sent` | A Web Studio request finishes (`pane`, `method`, redacted `url`, optional `status` or `error`) |
| `host.exec` | A scripted `host.exec` command finishes (`host`, optional `exit`, never the command text) |
| `remote.service.opened` | A VNC or RDP service opens in the built-in viewer or an external handler |

---

## Keyboard shortcuts

**Help → Keyboard Shortcuts** (`⌘/`) opens a searchable window covering all 147 entries in the shortcut catalog (30 customizable menu bindings, 7 system shortcuts, 26 view-level keys, and 84 `btop`/`superfile` keys). Rebind or reset any of the 30 menu shortcuts below in **Settings → Shortcuts**, or open the context-aware Quick Reference strip for the active terminal program with `⌥⌘/`.

| Action | Default keys |
| --- | --- |
| Command palette | `⌘K` |
| Keyboard shortcuts | `⌘/` |
| Keys for the program in front (Quick Reference) | `⌥⌘/` |
| Task manager | `⌥⌘T` |
| Show or hide the sidebar | `⌃⌘S` |
| `btop` / `btop` in full view | `⌥⌘P` / `⌥⇧⌘P` |
| `superfile` / `superfile` in full view | `⌥⌘S` / `⌥⇧⌘S` |
| New terminal tab | `⌘T` |
| New Space | `⇧⌘N` |
| Split right / Split down | `⌘D` / `⇧⌘D` |
| Split with browser | `⇧⌘B` |
| Close pane / Close tab | `⇧⌘W` / `⌃⌘W` |
| Terminal dock | `⌘J` |
| Browser panel / Files panel / Notes panel | `⌥⌘B` / `⌥⌘F` / `⌥⌘N` |
| Web Studio panel | `⌥⌘R` |
| `#HEX` panel / Bytes panel | `⌥⌘Y` / `⌥⌘K` |
| Bigger text / Smaller text / Actual size | `⌘+` / `⌘-` / `⌘0` |
| Focus the composer | `⇧⌘R` |
| Minimize or expand the composer | `⇧⌘M` |
| Explain the last output / Suggest a fix | `⌥⌘E` / `⌥⌘X` |

See [Bundled Tools & Keyboard Shortcuts](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Bundled-Tools-and-Keyboard-Shortcuts) for the full 147-entry catalog and all 24 Quick Reference program sections.

---

## Security & privacy

- **Nothing runs automatically:** Command suggestions, AI responses, Automations, Skills, and macOS Shortcuts populate text or open prompts without pressing Return; saved scripts are written non-executable.
- **Hardened Runtime ON, App Sandbox OFF:** Terminal children inherit an app's sandbox, which would break access to `~/.ssh`, Homebrew, and local repositories. iTERMiNAL enables Hardened Runtime, keeps App Transport Security narrow (`NSAllowsArbitraryLoadsInWebContent` and `NSAllowsLocalNetworking` only), and offers opt-in Secure Keyboard Entry.
- **Keychain-only secrets & Local-only AI:** All credentials live in macOS Keychain under `com.jupiterjvck.iterminal` (never in `UserDefaults` or `.iterminal` exports). HTTP Authorization requires host-pinned Keychain secret variables and strips credentials on cross-origin redirects. Local-only AI spaces restrict endpoints to `127.0.0.1` / `[::1]` literals with zero remote fallback, and every AI call passes through the mandatory **Assistant Request Review** window.
- **Honest redaction & backup boundaries:** `SecretRedactor` (14 patterns, fail-closed) is explicitly best-effort, not a guarantee, and opt-in Terminal Session History recording can capture displayed secrets in memory. `.iterminal` v2 backup exports exclude all Keychain items, Notes, Composer logs/chats, HTTP history/visits, local fonts, and Terminal Profiles; importing resets `allowScriptedCommands = false`, `confirmBeforeConnecting = true`, requires AI endpoint re-approval, and writes a pre-import recovery checkpoint.
- **Passive, polite network defaults:** Bonjour discovery is browse-only, Site Explorer Console never brute-forces paths, Site Explorer Crawl enforces `robots.txt` at concurrency 1, and Open-Meteo weather makes zero requests until configured.
- Read the full threat model → [Security, Privacy & Backup](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Security-Privacy-and-Backup)

---

## Architecture

iTERMiNAL comprises **512** Swift files (**511** across 19 top-level directories in `Sources/iTERMiNAL/` plus `Sources/iterminalctl/main.swift`):

```text
Sources/
├── iTERMiNAL/
│   ├── AI/                # Providers, Local-only policy, review window, redaction
│   ├── API/               # Unix socket NDJSON server, APIRouter, APIGrant, EventBus
│   ├── App/               # SwiftUI scenes, MenuBarExtra, AppIntents, Finder/Services
│   ├── Automations/       # Triggers, cooldown/rate limits, non-executing actions
│   ├── Backup/            # .iterminal v2 export/import sanitization & checkpoints
│   ├── ByteTools/         # 33 in-memory developer tools powering the Bytes panel
│   ├── Bytes/             # #HEX engine, piece-table editing, parsers, carvers
│   │   ├── Evidence/      # Forensic .iterminal-evidence packages & custody logs
│   │   ├── Map/           # Hilbert Byte Map, Shannon entropy, 256x256 Digram
│   │   └── Structure/     # 27 registered binary structure parsers & magic signatures
│   ├── Chrome/            # Spaces sidebar, rail, composer UI, ShortcutCatalog, Quick Reference
│   ├── CommandCenter/     # Command Studio workbench, BM25 search, recipes, lessons
│   ├── Data/              # Data Explorer (JSON, JSONL, YAML, TOML) & JSONPath
│   ├── Files/             # FileSystemProvider protocol, local & SFTP backends
│   ├── HTTP/              # Request engine, query/auth/TLS, Extract, Site Crawler
│   ├── Input/             # ShellTokenizer, CommandSpecs (223 tools), CommandSimulator
│   ├── Panels/            # Side panels, Browser, #HEX, Bytes, Containers, Notes
│   │   └── WebStudio/     # Requests, Site Explorer, and 13-page Network workspace
│   ├── Remote/            # SSH/Mosh/Custom, ControlMaster, tunnels, VNC/RFB, Proxmox
│   ├── Security/          # Keychain store, Secure Keyboard Entry, redaction helpers
│   ├── Settings/          # 14 Settings pages across Workspace, Panels, and System
│   ├── Terminal/          # TerminalEngine seam, SwiftTermEngine, OSC 633, History
│   └── Workspace/         # WorkspaceStore, Spaces, tabs, recursive split tree
└── iterminalctl/          # Standalone CLI client for the local scripting API
```

- **Core seams:** `TerminalEngine` isolates the terminal backend (`SwiftTermEngine` today) from workspace/pane orchestration; `FileSystemProvider` unifies local and SFTP file browsing.
- **Verification & CI:** 8-job macOS GitHub Actions pipeline (`.github/workflows/build.yml`) running **165** XCTest methods (`EvidenceTests`: 22, `NetworkingTests`: 143), **9** `ui-qa/` snapshot suites, the **255-file** `input-logic-check` harness (6,424 `check(` sites / ~41,942+ runtime assertions), and standalone Linux/macOS parity scripts (`scripts/api-lists-check.py`, `scripts/imgcat-check.py`, `scripts/explainer-clauses-check.py`).
- Read more → [Architecture, Development & Roadmap](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Architecture-Development-and-Roadmap)

---

## Documentation

Full guides live in the [GitHub Wiki](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Home):

| Guide | What it covers |
| --- | --- |
| [Home](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Home) | Wiki hub and role-based entry paths |
| [Installation & Getting Started](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Installation-and-Getting-Started) | Downloads, Gatekeeper, source builds, Finder, Shortcuts, 14 Settings pages |
| [Spaces, Panes & Window Layout](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Spaces-Panes-and-Window-Layout) | Spaces, splits, pop-outs, 15 side panels, dock, rail, Command Palette, Tasks |
| [Terminal, Shell Integration & History](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Terminal-Shell-Integration-and-History) | SwiftTerm, Metal GPU, HDR glow, zsh OSC 633, Session History, Recording |
| [Composer & Command Studio](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Composer-and-Command-Studio) | Floating Composer, Skills, 224-program Command Studio, simulator, variants |
| [Web Studio](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Web-Studio) | Requests, Params, Authorization, Collections, Extract, Site Explorer, Network |
| [#HEX Binary Inspector & Forensics](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/HEX-Binary-Inspector-and-Forensics) | 8 `#HEX` modes, 27 parsers, carvers, Hilbert map, `.iterminal-evidence` |
| [Bytes Toolkit & Developer Panels](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Bytes-Toolkit-and-Developer-Panels) | 33 Bytes tools, Data Explorer, Browser, File Browser, Environment, Containers, Notes |
| [Remote Sessions, SSH, SFTP, VNC & Proxmox](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Remote-Sessions-SSH-SFTP-VNC-and-Proxmox) | SSH/Mosh, ControlMaster, jump hosts, tunnels, Bonjour, VNC/RFB, Proxmox VE |
| [AI Assistant & Local-Only AI](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/AI-Assistant-and-Local-Only-AI) | 5 presets, endpoint Keychain keys, Local-only AI, request review, 9 entry points |
| [Automations & Scripting API](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Automations-and-Scripting-API) | 5 triggers, 4 actions, `api.sock`, `APIGrant`, `host.exec`, `iterminalctl` |
| [Appearance, Themes, Fonts & Ghostty](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Appearance-Themes-Fonts-and-Ghostty) | 10 App Themes, 34 Terminal Themes, frame options, fonts, `contrib/ghostty/` |
| [Bundled Tools & Keyboard Shortcuts](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Bundled-Tools-and-Keyboard-Shortcuts) | Pinned bundled tools, licenses, full 147-entry shortcut catalog, Quick Reference |
| [Security, Privacy & Backup](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Security-Privacy-and-Backup) | Threat model, Keychain inventory, redaction limits, `.iterminal` v2 snapshots |
| [Architecture, Development & Roadmap](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Architecture-Development-and-Roadmap) | Source layout, CI pipeline, test suites, Roadmap, *Considered and left out* |
| [Screenshot Tour](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Screenshot-Tour) | All 34 application screenshots organized by product area |

---

## Roadmap

- **Optional `libghostty` terminal engine** behind the `TerminalEngine` protocol (currently design-only; `SwiftTermEngine` is the sole shipping engine).
- **Apple Developer ID signed and notarized releases** so browser-downloaded builds open without clearing `com.apple.quarantine`.

For items intentionally omitted — including why CloudKit sync was removed and why native Swift SSH or `mtr` are not shipped — see *Considered and left out* in [Architecture, Development & Roadmap](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Architecture-Development-and-Roadmap).

---

## License

Released under the [MIT License](LICENSE). Third-party licenses and pinned versions for bundled tools (`superfile`, `btop`, `ripgrep`, `bat`, `imgcat`, `Symbols Nerd Font Mono`) are listed in [Bundled Tools & Keyboard Shortcuts](https://github.com/JUPiTER-JVCK/iTERMiNAL/wiki/Bundled-Tools-and-Keyboard-Shortcuts).
