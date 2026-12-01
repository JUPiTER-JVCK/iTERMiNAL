# Design: the Containers panel

Status: **implemented** (the local list; remote hosts and stats are not).
Kept as the design record; see *What shipped differently* at the end.

## Goal

A right-hand panel that lists the containers on this Mac, through Docker, Podman,
OrbStack, Colima or nerdctl, grouped by Compose project. Each row shows state
and ports, and one click starts, stops or restarts it, follows its logs in a real
terminal, or opens a shell inside it. Later, the same list for a saved SSH host.

It is the container counterpart of the Proxmox VE list. It reads what the
engine's own tools report, and it hands anything interactive to a terminal
rather than imitating one.

## What exists today

- **Running programs without a keyboard:** `ProcessRunner.run` (in
  `Remote/PortScanner.swift`) runs a program from an argument array, with no
  shell, stdin from `/dev/null`, a timeout, and both pipes read at once and
  capped at 2 MB. It is what port scans and `host.exec` use.
- **Finding programs:** `SessionLaunch.resolveExecutable` tries
  `/opt/homebrew/bin`, `/usr/local/bin`, `/usr/bin`, `/bin`, then the app's own
  `PATH`. A Finder-launched app gets a minimal `PATH`, and OrbStack's
  `~/.orbstack/bin` and Docker Desktop's `Docker.app/Contents/Resources/bin`
  are not in the list.
- **Container shells are understood:** `ActiveProgram` treats `docker`,
  `podman` and `nerdctl` with `exec -it` / `run -it` (and `kubectl exec -it`)
  as a shell somewhere else, so the quick reference and the tab name already
  behave inside one. `docker logs -f` is recognised as not a shell.
- **Running non-interactively on a host:** `ScriptedCommandRunner` runs one
  command over `ssh` with `BatchMode`, a connection timeout, and the open
  sign-in of a terminal tab to the same host if there is one. Each run is
  logged in `ScriptedCommandLog`.
- **Opening tabs:** `WorkspaceStore.newTab(directory:running:)` and the dock's
  session creation.
- **Panels:** `SidePanel` lists the panels. Each has a rail item, a default dock
  size, a Settings → Panels page, and an entry in `ShortcutCatalog` if it has a
  shortcut (the logic check keeps that catalog, the menus and the README's
  table in step).

## Approach

### 1. Engines, by their own CLIs

The panel talks to an engine through its command-line tool, never to the socket
directly. The CLIs already handle contexts, `DOCKER_HOST`, TLS and rootless
setups, and they report errors in the engine's own words.

| Engine | Binary | List | Notes |
| --- | --- | --- | --- |
| Docker (Desktop, Colima, OrbStack) | `docker` | `ps -a --no-trunc --format '{{json .}}'` | One JSON object per line |
| Podman | `podman` | `ps -a --format json` | One JSON array |
| nerdctl (Lima, Rancher Desktop) | `nerdctl` | `ps -a --format '{{json .}}'` | Docker's shape |

- **Finding the binary.** `resolveExecutable` plus three candidates:
  `~/.orbstack/bin`, `/Applications/Docker.app/Contents/Resources/bin` and
  `~/.rd/bin` (Rancher Desktop). The panel's footer names the binary in use
  and its `docker context show` / `podman system connection default`, so it's
  never a mystery which daemon you're looking at.
- **Several engines:** a picker in the header when more than one binary is
  found, remembered per Mac.
- **Parsing** lives in a Foundation-only `ContainerListing.swift`: the three
  shapes, Compose labels (`com.docker.compose.project`, `…service`,
  `…container-number`), and port strings (`0.0.0.0:8080->80/tcp, :::8080->80/tcp`).
  It is checked with fixtures captured from each CLI and added to the logic
  check.
- **Not running.** A CLI that's present but can't reach its daemon gets a
  plain message ("Docker isn't running") and a hint for the engine found:
  open Docker Desktop / OrbStack, or `colima start`, put in a new tab's input,
  not run. The panel **never starts an engine itself**.

### 2. Keeping it current

- **Events, not polling.** While the panel is visible, one long-lived
  `docker events --format '{{json .}}'` (or `podman events --format json`)
  process runs. Each container event triggers one debounced `ps`. When the
  panel is hidden or the app goes to the background, the process is stopped.
  If events aren't available, the panel falls back to a `ps` every 5 s, only
  while visible.
- **Stats on demand.** CPU and memory come from `docker stats --no-stream`,
  run when a row is expanded and every 3 s while it stays open. Never for the
  whole list, because `stats` is the expensive call.

### 3. The list

- Grouped by Compose project, then standalone containers; within a group,
  running first.
- A row shows a state dot (running, paused, exited, restarting; `exited (1)`
  in the error colour), the name, the image (its tag dimmed), uptime or "exited
  2h ago", and published ports as chips.
- **A port chip** opens `http://localhost:<port>` in the browser panel, with
  **Open in HTTP client** in its context menu.
- A filter field that matches name, image and project as plain text, like the
  Task manager's filter, and an **All / Running** switch.

### 4. Actions

| Action | How | Asks first |
| --- | --- | --- |
| Start, Stop, Restart, Pause/Unpause | `ProcessRunner`, argv array | No: all reversible |
| Compose project: Stop all / Start all | `docker compose -p <name> stop/start` | No |
| **Logs** | A new **dock terminal** running `docker logs -f --tail 500 <id>` | — |
| **Shell** | A new **tab** running `docker exec -it <id> sh -c 'command -v bash >/dev/null && exec bash \|\| exec sh'` | — |
| **Inspect** | `docker inspect <id>`, shown as a JSON tree (see `json-explorer.md`), or the Notes panel until that exists | — |
| Copy ID / name / image | Clipboard | — |
| **Remove** | `docker rm <id>`, stopped containers only | Yes, naming the container and any anonymous volumes that go with it |

- **Logs and shells are terminals,** not views in the panel. Scrollback,
  find, copy, colours and the quick reference all work because they are
  terminals. They are opened with `newTab(directory:running:)`
  and the dock's equivalent, so they show up in the Task manager like any
  other shell.
- **Arguments are never put into a shell by the panel.** `ProcessRunner`
  takes an array. For the commands typed into a new terminal, the container is
  referred to by its **ID**, which is checked to be 12–64 lowercase hex
  characters before it is used. A container's name, which its creator chose,
  never appears in a command line, so a name like `x;rm -rf ~` can't become
  part of a command.
- **No prune, no image or volume deletion in v1.** These are the destructive
  ones, and `docker system prune` from a terminal is one line away.

### 5. Remote hosts (after v1's local list)

A host picker in the header lists the saved SSH hosts. For a host, `ps` and
the actions run through `ScriptedCommandRunner` (BatchMode, timeout, logged),
and Logs and Shell open an SSH tab to that host with the same command. Events
are not streamed remotely; the list refreshes when the panel opens and on a
Refresh button. A host that wants a password shows the existing
"needs a sign-in in a terminal" message, as tunnels and scans do.

### 6. Panel plumbing

`SidePanel.containers`, a rail item (the `shippingbox` icon), a default dock
size, a Settings → Panels page (*Engine*, *Show stopped containers*, *Refresh
when hidden: never*), and an entry in the panels menu and the command palette.
No default shortcut in v1. If one is added later, it goes into `ShortcutCatalog`
and the README's table together.

## Implementation order

1. `ContainerListing` parsing for all three CLIs, with captured fixtures in the
   logic check; port and Compose-label parsing.
2. Binary discovery and the panel list (local, `ps` on open plus Refresh).
3. Start / Stop / Restart / Pause, Logs and Shell terminals, port chips.
4. The `events` stream while visible; stats on expand.
5. Inspect; Remove with confirmation; Compose group actions.
6. Remote hosts through `ScriptedCommandRunner`.
7. README paragraph, screenshot scene, Settings page.

## Out of scope for v1

- Images, volumes and networks as lists of their own. A later tab could follow
  the same pattern.
- Kubernetes (`kubectl get pods`): a different model (namespaces, contexts,
  RBAC) and its own design.
- Building images, editing Compose files, or `compose up` with a file picker.
- Talking to the Docker socket's HTTP API directly.
- Starting an engine that isn't running.

## What shipped differently

- **Local only.** Remote hosts (§5) were not built; the panel lists what the
  tool on this Mac reaches, through whatever context or connection it is set to.
- **No stats.** `stats --no-stream` on a row's expansion was left out; rows do
  not expand.
- **Logs open in a new tab,** like Shell, not a dock terminal: both go through
  `newTab(directory:running:)` with a line `ContainerListing` built from the
  tool's path (shell-quoted) and the container's hex ID.
- **Inspect opens in the Data panel** as a JSON document named after the
  container.
- **The events process stops when the panel leaves the screen,** not when the
  app goes to the background. If `events` exits (an engine that isn't running,
  for one), the panel lists every 5 s while it is on screen instead.
- **The footer names the Docker context** (`docker context show`); Podman's
  default connection is not shown.
- **No Settings → Panels page.** The engine picker in the header is remembered;
  **Running** is a toggle in the header and is not saved.
- **Remove's confirmation** says the image and volumes stay: `rm` without `-v`
  keeps anonymous volumes too, so there is none to name.
- **Compose group actions** are Start, Stop and Restart All, run as
  `compose -p <project> …` only for a project name Compose would have made.
- The image is shown whole, its tag not dimmed.
