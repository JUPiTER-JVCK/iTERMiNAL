# iTERMiNAL

A native macOS terminal with a chat-app shell: a conversation-style sidebar of
workspaces and tabs, a rounded composer bar, sliding side panels for an
embedded web browser and a file browser (local or remote over SFTP), split-pane
layouts that survive relaunch, and a local scripting API so agents and scripts
can drive it.

Built in Swift with SwiftUI/AppKit on top of
[SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) — a real VT100/xterm
terminal (vim, htop, and ssh all work), not a command runner. No Electron.

> **Just want to run it?**
> [**Download the app**](https://github.com/JUPiTER-JVCK/iTERMiNAL/releases)
> — the newest build is at the top of that page. For the newest *version*
> rather than the newest build, [releases/latest](https://github.com/JUPiTER-JVCK/iTERMiNAL/releases/latest).
> The green **Code** button above gives you the source tree, not the app.

## Screenshots

<p align="center">
  <img src="docs/images/workspace.png" width="900" alt="The iTERMiNAL window: an icon rail and a Workspaces sidebar with a pinned tab, a terminal showing a git history graph, and the floating composer with a command typed into it, coloured as it is typed.">
</p>

A tour of the app in thirty-four pictures, in five groups.

### The window

<p align="center">
  <img src="docs/images/split-panes.png" width="880" alt="One tab split into three panes: a terminal listing git history, a terminal showing a request log, and the file browser.">
</p>

**Split panes** — terminals and the file browser side by side in one tab. The layout is saved and comes back when you relaunch.

<p align="center">
  <img src="docs/images/dock.png" width="880" alt="The window with the terminal dock open along the bottom: two tabs, the first showing git status and the last five commits, under the main terminal and the composer.">
</p>

**Terminal dock** — a row of shells along the bottom, each its own tab, under whatever is open above.

<p align="center">
  <img src="docs/images/tasks.png" width="880" alt="The task manager listing seven running shells, each with the command it is running, where it lives, how long it has been going, and Go to and Stop buttons.">
</p>

**Task manager** — every shell the app is running, wherever it lives, with how long it has been going and one click to jump to it or stop it.

<p align="center">
  <img src="docs/images/command-palette.png" width="632" alt="The command palette: a search box over a list of actions — New Terminal Tab, New Workspace, Split Right, Split Down, Split with Browser, Split with Files — each with its shortcut.">
</p>

**Command palette** — every action in one searchable list, with its shortcut beside it.

### The terminal

<p align="center">
  <img src="docs/images/terminal-context-menu.png" width="300" alt="The menu a right-click on a terminal opens: Copy, Paste and Select All, then Find and Clear Scrollback, then Split Right, Split Down, New Tab and Close Pane, each with its shortcut.">
</p>

**Right-click menu** — Copy, Paste, Select All, Find… and Clear Scrollback, and, for a terminal that is a tab or a pane, the split, new-tab and Close Pane commands. Copy is greyed out until something is selected.

<p align="center">
  <img src="docs/images/terminal-colors.png" width="880" alt="A terminal after ls -AF: folders in bold blue, a symbolic link in bold cyan, a script in bold green, and the other files plain.">
</p>

**Colored `ls`** — folders, links and programs, in the colors of the terminal theme. Nothing to install: the app sets the variables `ls` reads. See [Colored output](#colored-output).

<p align="center">
  <img src="docs/images/terminal-colors-man.png" width="880" alt="The ls man page in less: headings and option names in red, the words you fill in in green.">
</p>

**Colored man pages** — headings and options in red, what you fill in in green, from the same environment.

<p align="center">
  <img src="docs/images/terminal-tools.png" width="880" alt="A terminal after imgcat, bat and rg: a green-to-blue picture with a white disc drawn in the terminal itself, then main.rs listed by bat with line numbers and syntax colours, then the line rg found with the match in red.">
</p>

**Command-line tools** — `rg`, `bat` and `imgcat` ship inside the app and are on every terminal's `PATH`. Here: a picture drawn in the terminal, a source file with syntax colours, and a search hit. See [Command-line tools](#command-line-tools).

### The composer and the assistant

<p align="center">
  <img src="docs/images/composer-history.png" width="880" alt="The composer with “git” typed into it and a list of earlier git commands above, with the keys that work in the list underneath.">
</p>

**History search** — ⌃R lists earlier commands that match what you have typed; ↑↓ choose, and ↩ puts the choice in the input without running it.

<p align="center">
  <img src="docs/images/ai-assistant.png" width="880" alt="A reply from the assistant above the composer: a sentence of explanation, two git commands in a block with a warning that they throw away uncommitted changes, Insert and Copy buttons, and a closing tip.">
</p>

**Ask the assistant** — start a line with `@ai` and the reply appears above the composer. A command in it can be put in the input or copied; only you pressing ↩ runs anything.

<p align="center">
  <img src="docs/images/error-help.png" width="880" alt="A failed make command in the terminal and, above the composer, a line reading “That looked like an error” with Explain and Fix it buttons.">
</p>

**Explain / Fix it** — when a command prints something that reads like an error, the composer offers to explain it or suggest a fix. Nothing is sent until you choose one.

<p align="center">
  <img src="docs/images/settings-ai.png" width="1012" alt="Settings, AI page: the provider preset (Ollama, local), its base URL and model, and the API key, which a local address does not need.">
</p>

**AI settings** — any OpenAI-compatible endpoint, a model on this Mac included. A local one needs no key; a key, when there is one, is kept in the Keychain.

### Panels and tools

<p align="center">
  <img src="docs/images/http-client.png" width="880" alt="Web Studio, Requests, after a GET request: the method and address, two headers, and the 200 response with its timing, size and pretty-printed JSON body.">
</p>

**Web Studio** — build a request, send it, and read the status, timing and formatted body.

<p align="center">
  <img src="docs/images/site-explorer.png" width="880" alt="The site explorer in the HTTP panel: a command-line session that opens a local site, lists its top-level paths with where each was declared, and prints a tree of /docs.">
</p>

**Site explorer** — walk what a site publishes (its `robots.txt`, its sitemaps and the links in pages you fetch) like a directory. It never guesses at paths.

<p align="center">
  <img src="docs/images/extract-images.png" width="880" alt="The Extract tab on the Images list of a fetched page: six images, each with a small picture, its description, address and size, three ticked, and Filter, Previews, All, Download and Export controls beneath.">
</p>

**Extract** — read a response into lists you can filter, copy, save and download from: links, images (with previews, if you turn them on), video and audio, files, tables, text.

<p align="center">
  <img src="docs/images/extract-query.png" width="880" alt="The Extract tab's query box: a CSS selector, img::attr(src), and the four image addresses it found, each with its element.">
</p>

**Query** — ask the response a question in CSS selectors, XPath, JSONPath or a regular expression, and take the answers as a list. See [Extract](#extract).

<p align="center">
  <img src="docs/images/extract-crawl-confirm.png" width="572" alt="The crawl sheet: the site, up to 25 pages, 2 links deep, a second between requests, an option to stay under the page's folder, and four lines on what it will and won't do.">
</p>

**Crawl** — from a fetched page's Extract tab, follow its own links to the rest of its site, after a sheet that says how far, how fast, and what it will and won't do. The crawl is shown in Site Explorer › Crawl.

<p align="center">
  <img src="docs/images/extract-crawl.png" width="880" alt="Site Explorer's Crawl page: what the crawl is of, and each address it reached with its status, title and depth, the one robots.txt rules out listed as left alone.">
</p>

**What a crawl reached** — in Site Explorer › Crawl, one page at a time, `robots.txt` first and obeyed: the page it rules out is listed, not fetched. See [Extract](#extract).

<p align="center">
  <img src="docs/images/extract-ask-confirm.png" width="592" alt="The Ask sheet: a request, the question that would be sent and where, and a disclosure for every character of it.">
</p>

**Ask the assistant** — says where the page's text would go, and shows every character of it, before anything is sent.

<p align="center">
  <img src="docs/images/extract-ask.png" width="880" alt="The assistant's answer as a table of regions with revenue and costs, labelled as written by the assistant.">
</p>

**Rows from a page** — the answer as a table of text, labelled as a model's. It is only ever shown: nothing in it is run, opened or fetched.

<p align="center">
  <img src="docs/images/extract-download-confirm.png" width="552" alt="The download sheet: four files from localhost, the folder they will go in, the size limit, and a line saying one more will not be fetched.">
</p>

**Download** — says which sites, which folder, and what will not be fetched (and why) before anything is requested.

<p align="center">
  <img src="docs/images/extract-crawl-links.png" width="880" alt="Site Explorer's Crawl page listing the links found on the crawled pages, each once with how often it came up and the first page it was found on.">
</p>

**What a crawl found** — every link, image, video and file on the pages it reached, each once, with the page it was first found on, in the same lists as Extract's.

<p align="center">
  <img src="docs/images/browser.png" width="880" alt="The browser panel beside a terminal: three tabs with the pages' titles, an address bar, and the sample site's home page.">
</p>

**Browser** — a tabbed web view in a panel or a split pane, which the local scripting API can drive. In the panel, right-click a tab and choose **Pin Tab** (the `…` menu has the same for the tab in front): pinned tabs sit together at the left, shorter and with no close button, so a stray click can't close one. A pinned tab's right-click menu has **Unpin Tab** and **Close Tab**. Pins last as long as the app runs — the panel's tabs are not saved across a relaunch.

<p align="center">
  <img src="docs/images/files.png" width="880" alt="The file browser panel beside a terminal, listing the sample project's folders and files with their modification times.">
</p>

**File browser** — this Mac or any saved SFTP host, in a panel or a split pane.

<p align="center">
  <img src="docs/images/files-sftp-denied.png" width="880" alt="The file browser after a refused sign-in: Couldn't sign in to deploy@127.0.0.1, why, five numbered steps with commands to copy, and the buttons Try Again, Set Up Key, Sign In in a Terminal and Connection Settings.">
</p>

**When a host won't let you in** — what went wrong, what to do in order, and a button for the next move. See [When a host can't be reached](#when-a-host-cant-be-reached).

<p align="center">
  <img src="docs/images/files-sftp-shared.png" width="880" alt="The file browser listing a host after a terminal tab signed in to it, with a link icon beside the path.">
</p>

**A host that wants a password** — sign in once in a terminal tab, where the password goes to `ssh` and not to the app, and the file browser uses that connection. See [A host that wants a password](#a-host-that-wants-a-password).

<p align="center">
  <img src="docs/images/superfile.png" width="880" alt="superfile, the terminal file manager, in a panel: a sidebar of places, the sample project's files with icons, and process, metadata and clipboard panels underneath.">
</p>

**superfile** — a terminal file manager, built in and wearing the terminal's colours. See [Bundled tools](#bundled-tools).

<p align="center">
  <img src="docs/images/btop.png" width="880" alt="btop, the resource monitor, in a panel: CPU, memory, disk, network and process boxes in the terminal's colours.">
</p>

**btop** — a resource monitor, built in the same way.

### Look, keys and settings

<p align="center">
  <img src="docs/images/light-theme.png" width="880" alt="The same window in the light theme: sidebar, terminal and composer in light colours, with the same git history.">
</p>

**Light theme** — the window follows the system's light and dark appearance, or is set to one by hand.

<p align="center">
  <img src="docs/images/custom-look.png" width="880" alt="The window with the Catppuccin Mocha terminal theme, a purple accent, a rounder frame and a rounded interface typeface.">
</p>

**Make it yours** — a terminal theme, an accent colour, the frame's tint and corner radius, and the interface typeface.

<p align="center">
  <img src="docs/images/keyboard-shortcuts.png" width="632" alt="The Keyboard Shortcuts window: a search box over the shortcuts, grouped as General and Tabs and panes, each drawn as key caps.">
</p>

**Keyboard shortcuts** — every shortcut in one searchable window, opened with ⌘/.

<p align="center">
  <img src="docs/images/settings-appearance.png" width="1012" alt="Settings, Appearance page: theme, accent colours, terminal opacity, and a preview of the workspace frame.">
</p>

**Appearance settings** — theme, accent colour, terminal opacity and the workspace frame. The whole Settings window is one colour, the rail and the page alike.

<p align="center">
  <img src="docs/images/settings-security.png" width="1012" alt="Settings, Security page: the local scripting API switch, off, and a list of how the app handles your data.">
</p>

**Security settings** — the local scripting API stays off until you turn it on, and the page says how your data is handled.

<sub>These pictures are taken from the app itself by the [Screenshots workflow](.github/workflows/screenshots.yml), on a macOS runner, against an invented project (`hello-api`), a small web site on localhost, a stand-in for an AI model on localhost, and two SSH servers on localhost — one that lets no one in, and one that takes a single key made for the run — so nothing in them is real data, and the assistant's replies are canned ones, not a model's answers. The superfile and btop pictures show the runner's own files and processes, and the shared-sign-in picture the path of the sample project in its home folder, under its generic `runner` account. The status line at the foot of each window shows that account and the runner's machine name, which are generated for each run. Every picture is kept at the full 2× Retina size the app draws it at (a window is about 2,200 pixels wide) and the page scales it to fit, so it stays sharp on a high-resolution display. To retake them after the interface changes, run that workflow (Actions → Screenshots → Run workflow), download its artifact, and run `python3 scripts/screenshots/publish.py <folder>` on it: that writes these thirty-four into `docs/images/`.</sub>

## Features

- **Real terminal emulation** — PTY-backed login shell, full ANSI/xterm
  support, alternate-screen apps, configurable scrollback, cursor style,
  inline images, and an opt-in Metal GPU renderer. On a display that can show
  HDR (an XDR MacBook Pro, a Studio Display XDR, an HDR monitor with HDR on), the
  focused terminal's steady block cursor is drawn brighter than white, as a
  fixed glow that never blinks. A blinking cursor style, an unfocused pane, the
  Metal renderer and an ordinary display keep the plain cursor. To turn the glow
  off: `defaults write com.jupiterjvck.iterminal hdrCursorGlow -bool NO`.
- **Right-click menu** — right-click a terminal (or the margin around it) for
  Copy, Paste, Select All, Find… and Clear Scrollback, and, for a terminal that
  is a tab or a pane, Split Right, Split Down, New Tab and Close Pane. Copy is greyed out
  until something is selected; Paste goes to the terminal you clicked, even if
  another one had the keyboard; Clear Scrollback drops only the history above
  the screen, so it is safe while a program is running. A program that has
  switched on mouse reporting does not receive the right button (the terminal
  engine never reported it), so the menu takes nothing from it.
- **Drop onto a terminal** — drag files from Finder onto a local terminal and
  their paths are typed at the prompt, each one quoted as a single word, with a
  space after and never a Return, so nothing runs. Drag text and it goes in the
  way ⌘V would: framed as a bracketed paste when the program asked for that, and
  refused when it has several lines and the program did not (they would run one
  by one). Control characters are removed from text first, so it cannot end the
  paste early. A remote session takes text only — a path on this Mac means
  nothing there — and a bundled tool such as btop takes nothing. A file name
  with a control character in it is refused, as is a drop of more than 100 files
  or 64 KB of text, and a bare UUID is ignored because that is how a tab is
  dragged in the sidebar.
- **Quick reference** — a line above the status bar shows the keys for the
  program in front of the focused terminal: `:w`, `:q` and `:help` in Vim and
  Neovim; Write Out, Exit, Cut and Paste in nano, in nano's own words; q,
  search and the sections in `man` (1 user commands, 2 system calls, 3 C
  library, with `man -k` to search them); and the same for Helix, Emacs, micro,
  less, tmux, screen, top, htop, btop and superfile, the Python, Node and Ruby
  prompts, psql, mysql and sqlite3, fzf, lazygit, and `git add -p` asking about
  each hunk — how to quit first. At a shell prompt it shows the shell's own keys
  (⌃R, ⌃A, ⌃E, ⌃W, ⌃U, `!!`, `cd -`), and once a command's name is typed — at
  the prompt or in the composer — that command's flags or subcommands, from the
  composer's completion list, still after Tab completes a word or ↑ brings a
  command back: the line is then read off the screen. Not over ssh, where the
  flags of this Mac's tools could mislead. Click a key and it is typed into the
  program, with a brief flash; a Return at the end is left for you to press,
  Vim's and Helix's commands start from normal mode, and a key that needs your
  own words, such as a search, types only the part before them (`/`). Keys
  that are shown but never typed — ssh's escapes, which start with a Return
  that would run whatever is half typed, and man's sections — have a dashed
  edge. ⌃, ⌥, ⇧ and ⌘ each have a shade of their own, from the text's own colour
  down to grey, so they tell apart without standing out. The program's name
  sits at the end of the line; click it, or press ⌥⌘/, for the full list, which
  you can search (Return types the first key found), and for a typed command a
  link to its Command Studio page. A program with no keys listed but a Command Studio
  page — docker, say — opens that page instead. While the [site
  explorer](#site-explorer)'s prompt has the keyboard the line lists its
  commands instead, in the same way: see there.

  On this Mac the program is found the way Terminal.app names its tabs, by
  asking the system which process has the terminal — `git log` is less, `sudo
  vim` is Vim, and macOS's `man`, a shell script, is man — so it needs nothing
  from the shell. Inside tmux, tmux itself is asked which program its pane
  runs, and which prefix key is set, so a `~/.tmux.conf` that makes it ⌃A is
  shown as ⌃A; screen's escape key is read from `~/.screenrc`. `sudo -i`, `docker
  exec -it`, `kubectl exec -it`, `vagrant ssh` and mosh are taken for the shells
  they are. Over ssh it goes by the program you typed and its switch to the full
  screen. The line stays while a program runs, so the terminal never resizes
  under it. Keys a program's own config has rebound are not reflected, apart
  from tmux's and screen's prefix. Settings → Appearance → Status → Quick
  reference turns it off, and the work of finding the program with it; Shell
  keys at a prompt leaves the line empty at a prompt; View → Quick Reference is
  the same switch. The design is in
  [`docs/design/quick-reference.md`](docs/design/quick-reference.md).
- **Option as Meta** — Settings → Terminal → Keyboard. On, the default, Option
  sends Escape plus the key, so Option-B and Option-F move by word in zsh and
  bash. Off, Option types the character your layout gives it, such as `@` or
  `€`. A bundled tool keeps the default.
- **Colored output** — `ls` prints folders, links and programs in color, and
  `man` pages (and anything read through `less`) get colored headings, options
  and placeholders, with no shell plugin to install: the app gives each local
  shell the environment those plugins set. See
  [Colored output](#colored-output).
- **Links** — ⌘-click a web address in a terminal and it opens in this app's own
  browser pane. Right-click one and the menu leads with the address as it will
  really be opened — a program can print a hyperlink whose text says one thing
  and whose address is another — then **Open Link** (the ⌘-click route), **Open in
  Default Browser** and **Copy Link**. Only `http` and `https` addresses are
  offered for opening; any kind of link can be copied.
- **Selected text** — select some text in a terminal and right-click: the menu
  leads with what can be done with it. A web address can be opened or copied. A
  file or folder that is really there — a name in the terminal's folder, a `./`,
  `../` or `~/` path, with or without the `:12:3` a compiler adds — can be
  revealed in Finder, opened in a new tab (a file opens its folder) or copied as
  a shell-quoted path; a remote session looks for no paths, since they would be
  on another machine. And any selection can be sent to the assistant with
  **Explain Selection**: it asks first unless *Include recent terminal output*
  is on in Settings → AI, shows exactly what would go, sends only the selected
  text (secrets masked, cut to 6,000 characters) and, if that switch is on, the
  workspace name, and runs nothing.
- **Your own fonts** — Settings → Terminal → Font has an **Import Font…** button
  for `.ttf`, `.otf`, `.ttc` and `.otc` files. What you import appears in the
  picker under **Imported**, grouped by family — a family spread over several
  files is one entry — and is listed under the preview with its file name and
  how many styles it holds, each with a Remove button. The preview draws sample
  text — letters, digits, ligature candidates, box drawing and two icon glyphs —
  in the font and size the terminal will use, so a choice shows before it is
  made. An imported font is copied into the app's own folder and registered for
  this app only: nothing is installed on your Mac, it is not in Font Book, and
  removing it here deletes the copy. A file is refused before anything reads it
  if it is not one of those four kinds or is over 50 MB.
- **Terminal opacity** — Settings → Appearance → Window → Terminal opacity
  (20–100 %) lets the desktop show through a terminal's background, softly
  blurred. Text and the cursor stay solid, and so do the chrome, the panels,
  btop and superfile; the frame has its own *Translucent frame* switch.
- **Chat-style shell** — sidebar with New terminal / Automations / Skills rows
  and workspaces whose tabs read like conversations (blue activity dots for
  live background sessions; drag a tab to put it where you want it, or onto
  another project to move it there); a Home page with a greeting, the weather
  for a city you choose (see the Security model), and a list to start from — a terminal, split
  panes, each panel and the two bundled tools, btop and superfile, which open in
  a panel or in full view — each showing its shortcut; and a floating composer that types
  into whichever terminal has focus — drag it anywhere, minimise it to a pill,
  and recall earlier commands with the arrow keys. It colours what you type —
  commands, flags, strings, variables, pipes — in your terminal theme's colours,
  switching to a palette tuned for the input wherever a theme's own colours
  would not read on it (4.5:1 contrast, checked in CI). A command word is
  coloured if it is a shell builtin, an executable on this app's `PATH` or in
  `~/.local/bin`, `~/.cargo/bin`, `~/bin` or `~/go/bin`, or a path such as
  `./script` that points at an executable file (checked against the terminal's
  directory, for local terminals only). Anything else — an alias or a shell
  function, say — is left plain, never marked wrong. As you type, the rest of
  a command you have run before shows in grey after the caret (→ or ⇥ takes it,
  esc waves it away); ⌃R searches your history, ↑↓ choose and ↩ puts the choice
  in the input without running it; and ⇥ completes file names — filling in what
  the candidates share first, then listing the rest — for terminals on this
  Mac, never for a remote session. At a flag, or at the subcommand after a tool
  such as `git`, `docker`, `npm`, `brew` or `cargo`, ⇥ lists what could go
  there with a line on what each does (`git commit -⇥` shows `-m`, `-a`,
  `--amend`…). That comes from a short table of fifty-four common tools
  (`git`, `ls`, `grep`, `sed`, `find`, `tar`, `curl`, `ssh`, `docker`, `npm`,
  `brew`, `cargo`, `swift`, `open`…), written by hand for the versions macOS
  ships and not read from the tools — nothing is run to find out — so a tool or
  a flag that is not in it simply gets no completion, and, like file names, it
  is for terminals on this Mac only. Suggestions come from what the composer has
  run and from the tail of your shell's history file (`~/.zsh_history` or
  `~/.bash_history`, up to 512 KB, read locally); the
  suggestions are held in memory and never sent anywhere (what the composer
  keeps on disk is the session history, below), and a setting turns the file
  off. Only
  single-line commands are suggested. The arrow beside the composer's **+**
  opens a tray with a three-way switch — **Terminals** (whichever has focus),
  **Composer's shell** (a private one, with its output inline) and **AI** (the
  composer becomes a chat) — and a chip for where that is: the host of a remote
  terminal, the shell's folder, or the model. The shell's name shows beside the
  send button only while it means something: the composer's own shell once it
  is running, or a remote host.
- **The composer's transcript, sidebar and pill** — a button in the card's
  header folds the transcript (the shell's output or the chat) away, leaving the
  input on its own — the shell's output shows only while the switch is on
  **Composer's shell**; the shell or chat keeps running, and sending brings it back.
  The **+** menu is about the line and the transcript: the last few commands and
  your first few skills (each goes into the input, unrun), copy and clear for
  the transcript, and Explain / Fix it. Once the composer's shell has run a
  command, the sidebar gains a **Composer** section under Workspaces — the shell
  and the last few commands — and once you have sent the AI a message, an **AI**
  section lists the conversation kept for each space, newest first, with a
  search that looks through what was said. Choosing one opens that space and the
  composer on its chat; right-click deletes it. The minimised pill shows where
  input goes, a spinner while the AI is replying, and a dot while the shell is
  alive; drag it anywhere, as you can the card, and right-click it to change the destination without opening it.
- **Composer session history** — each stretch of composer use is kept until it
  ends and can be looked back at from **+ → Session history** or the command
  palette: a run of the composer's own shell with what it printed, the commands
  sent to your terminals, and each AI conversation, grouped by day, searchable
  and filterable, with copy and delete per session. **This is the one place what
  you type in the composer is written to disk.** Values that look like passwords
  or tokens are masked first, which is best effort, not a guarantee. The files
  are readable only by you, stay out of exports, and are removed after a week, a
  month, three months or a year as Settings → Composer → History says (or kept
  until you delete them); the same section switches it off.
- **Closing brackets and quotes** — Settings → Composer → Typing, off by
  default. Typing `(`, `[`, `{`, `"`, `'` or a backtick in the composer also
  types the closer, with the caret between; typing the closer steps over it, and
  ⌫ straight after an opener removes both. It reads the line the way a shell
  does, so nothing is closed inside another kind of quote, in a comment, after a
  backslash, or (for `'`) after a letter, where it is an apostrophe: typing
  `git commit -m "it's done"` or `echo "$(date)"` leaves exactly that. It acts
  only on keys you press — not on paste or on a suggestion you pick.
- **Notes on a command before you run it** — Settings → Composer → Typing, on by
  default. A moment after you stop typing, a line above the input names the
  well-known dangers in what you typed (deleting folders, administrator rights,
  piping a download into a shell, overwriting a file, force-pushing) and says
  when a quote or bracket is still open or the line ends in a backslash. It is
  advice, not a check: it never stops or delays a command, a fast Return can
  beat it, and a line with no note is not thereby safe.
- **Framed window with an icon rail** — one top bar and an icon rail down the
  left edge frame the content, which sits in a rounded card. The rail always
  holds Home and Workspaces, and by default a button for each of Tasks, the
  Browser, Files, Notes, Web Studio and #HEX. A `···` menu lists every
  panel that can be pinned — those six, Automations, Skills, Command Studio,
  superfile, btop, Bytes, Environment, Data and Containers — each with a
  pin that puts its icon on the rail or takes it off. Every panel is also in
  the panels menu at the top right. The Workspaces panel opens beside the
  content and can be pinned there, or left unpinned to float over it until you
  pick something or click away (⌃⌘S shows or hides it). A button at the bottom
  left of the frame toggles the terminal dock. Settings → Appearance sets the frame's tint, corner radius and edge
  thickness, whether it is translucent or outlined, and the interface
  typeface; a preview there shows the change as you make it.
- **App themes and accents** — Settings → Appearance → Theme recolours the whole
  window — frame, rail, cards, panels, menus and the composer — in one of ten
  themes: iTERMiNAL (the original look), Midnight, Nord, Solarized, Catppuccin,
  Gruvbox, Tokyo Night, Rosé Pine, GitHub and Everforest. Each has a light and a
  dark variant, and System / Light / Dark still picks which you see. Text is held
  to 7:1 contrast and secondary text to 4.5:1 on every surface of every theme,
  checked in CI. A terminal set to *Match app theme* takes the theme's own colour
  scheme. Twelve accent colours, or any colour of your own. The command palette
  switches themes too (type "App Theme"). The terminal has thirty-four colour
  schemes of its own (Settings → Terminal), among them GitHub, Ayu and Night Owl,
  and light variants of Nord, Tokyo Night, Rosé Pine, Kanagawa and Everforest.
- **Dockable panels** — a terminal dock along the bottom and a browser, file,
  notes, HTTP or tool panel down the right, opened from the one button at the
  top right (each can also open in a window of its own, or in full view across
  the whole content area, from the two buttons on its row there and in the list
  an empty region offers),
  with draggable dividers whose sizes persist. That menu, the tabs along the
  top of the region, what an empty region offers and the rail's `···` menu list
  the panels in alphabetical order. The panels down the right can be tiled:
  open one beside another, or below it. With two or more side by side,
  drag a panel's title onto another panel's side to put it beside that one, onto its
  middle to swap places, or to the edge of the region to run it along that whole
  side (Esc cancels); or use the panel's ··· menu, which moves it to the left,
  right, top or bottom edge of the region, or has it fill the region or the
  window. A new panel goes below the one in front in a narrow region and beside
  it in a wide one; "Reset Panel Layout" in the command palette puts them back
  in one column. A dock tab can be a local shell, a
  saved connection, or a running shell moved down from a pane, and it reopens
  as whatever it was.
- **Task manager** — a panel on the right (⌥⌘T): every shell the app is running, wherever it lives: tab
  panes, the terminal dock, and the composer. Uptime while alive, exit code
  once it isn't, and one click to jump to it or stop it.
- **Menu bar item** — Settings → General → **Show in menu bar** (off by
  default) adds a terminal icon to the menu bar, filled while a terminal wants
  attention. Its panel lists the terminals that need attention, every running
  shell with its uptime (Go to, Stop — the Task manager's own), saved tunnels
  with a switch each and the app's own forwards, and saved hosts to connect to;
  then New Tab, New Tab at Folder…, Open iTERMiNAL, Settings and Quit. Nothing in
  it polls while it is closed. **Keep running with no window**, beside it, takes
  the Dock icon away when the main window is closed, while shells and tunnels go
  on; opening the window brings it back.
- **Shortcuts actions** — Open iTERMiNAL, New Tab (in a folder), New Tab with
  Text, Connect to Host, Open Workspace, Start / Stop Saved Tunnel and Get
  Running Tasks, for the Shortcuts app and Spotlight; Open iTERMiNAL, New Tab
  and Connect to Host are there without setting anything up. **None of them
  runs a command or types into a terminal**: a shortcut can be shared from a
  link, so an action that ran one could arrive inside a shortcut and run unread. *New Tab with Text* puts the
  text at a new tab's prompt for you to read and run. A host is offered by its
  name and address only. Whether Shortcuts lists these actions for the builds on
  the Releases page, which are ad-hoc signed rather than signed with a
  Developer ID, has not been checked yet.
- **System monitor** — live CPU, memory, GPU and network for the machine along
  the bottom right of the window; hover for the detail, including the app's own
  footprint. Switch it off in Settings → Appearance and the sampling stops too.
- **Workspaces → tabs → splits** — arbitrary horizontal/vertical split trees
  per tab, snapshotted to Application Support and restored on launch. A tab
  with one pane renders flush; focus rings appear only once it is split.
  A new terminal opens in a Space of its own; a split stays in the Space of the
  pane it was split from, and every terminal of a split is listed under that
  Space in the sidebar. Drag any listed terminal onto another Space to move it
  there — a pane of a split leaves it and arrives as a tab, its shell still
  running. Drop it on the middle of another terminal's row instead (the top edge
  of a row still means "put it here in the list") and it joins that terminal's
  tab as a split. A Space left with nothing in it goes away (the last one stays). To
  put a new tab in an existing Space, use **New Tab Here** on its folder row,
  or `iterminalctl tab.create workspace=<name>`.
- **Scriptable browser** — an embedded WKWebView usable as a tabbed right
  panel (tabs can be pinned) or a split pane, with page zoom, print and a scoped "clear browsing
  data", and drivable from the API (navigate, click, fill, read text, wait for
  a selector, screenshot) for testing a web UI from an agent.
- **Remote sessions and files** — SSH/Mosh terminal sessions to saved hosts
  (with reconnect, and an opt-in automatic one: see
  [Reconnecting a dropped session](#reconnecting-a-dropped-session)), plus a Finder-style file pane that browses this Mac or any
  saved host over SFTP, with upload, download, and drag-and-drop. A saved host
  can be reached **through jump hosts** — a bastion, or several in a row — by
  the terminal and the file browser alike, and has a choice about **forwarding
  your ssh-agent**: see [Jump hosts and the SSH agent](#jump-hosts-and-the-ssh-agent).
  When a host turns the file browser away it says why and what to do about it — see
  [When a host can't be reached](#when-a-host-cant-be-reached) — and one that
  wants a password can be browsed through a terminal tab you sign in to, without
  this app ever being given the password: see
  [A host that wants a password](#a-host-that-wants-a-password). Your keys are
  listed under Settings → Connections, with their fingerprints and whether the
  agent holds them: see [SSH keys](#ssh-keys).
- **Edit in Terminal** — right-click a file in the file browser, on this Mac, and
  the menu has **Edit in Terminal**: a new terminal tab in the file's folder,
  with the file open in your editor. Settings → General → Editor chooses which:
  *Automatic* takes the first of Helix (`hx`), Neovim, Vim and Nano that this Mac
  has, or pick one, or write a command of your own (the file's path goes at the
  end). Helix and Neovim are not bundled; the setting says where to get them
  (`brew install helix`, `brew install neovim`) and, under the picker, which
  program it will run — Vim and Nano come with macOS. The line typed into the tab
  names the editor by the absolute path found for it and quotes the file's, and a
  file whose name has a control character in it is refused.
- **Markdown preview** — right-click a `.md` file in the file browser, on this
  Mac or on a host, and **Preview Markdown** shows it rendered, in a sheet. It is
  built not to trust the file: see [Markdown preview](#markdown-preview).
- **Profiles** — Settings → General → Profiles. A profile is a named way to start a
  local shell: which shell and its arguments, extra environment variables, the
  folder it starts in, and optionally one command typed once the shell is up.
  Choose one for new tabs, or open a tab with a particular one from the command
  palette (**New Tab with Profile: …**) or its **Open a Tab** button. A profile's
  startup command is typed only when you open a tab yourself — ⌘T, New Tab, the
  palette — and never when a workspace is restored at launch, when a tab is
  reopened from Recents, or in a split; a split of a profile's tab uses the same
  shell and environment. Deleting a profile leaves its tabs as ordinary ones.
  A profile can also have its own **colors**, **font** and **font size**, each
  following Terminal settings until you choose one; and a saved host can name a
  profile in Settings → Connections to draw its tabs with those two (a host uses
  only the colors and font — its shell, variables and startup command are for
  shells on this Mac). A profile with its own size does not follow Bigger Text and
  Smaller Text, which change the size in Terminal settings.
  Profiles are not part of an exported archive (see
  [Backup and restore](#backup-and-restore)); a host's choice of profile is, but
  it is only an id, and on a Mac without that profile the host follows Terminal
  settings.
- **Quick Look** — right-click a file in the file browser and choose **Quick Look**,
  or select it and press Space, to see it in the system's own Quick Look panel,
  the one Finder uses. A file on this Mac is previewed where it is. A file on a
  host is fetched to a temporary copy first — up to 50 MB; a bigger one is left
  for **Download to Downloads** — and the copy is deleted when the panel closes.
  Folders and anything that is not a plain file are not previewed. Nothing is
  opened or run.
- **Skills** — the Skills page in the sidebar keeps saved commands and snippets:
  a name, an optional note, and text of up to 4,000 characters, several lines
  if you like. **Use** on the page, or **Skill: …** in the command palette, puts
  the text in the composer's input — after anything already typed there, never
  over it — and nothing more: it is not sent, and Return is still what runs it,
  with the warnings about risky commands applying as they do to anything typed.
  Text with a control character in it (an escape, say) is refused. Skills stay
  on this Mac.
- **Automations** — the panel next to Skills: rules of the form *when* something
  happens, *only if* some conditions hold, *do* something. When: a command
  finishes (needs [shell integration](#shell-integration)), a terminal ends, a
  terminal asks for attention, a line of output contains some text, or a time of
  day or interval while the app is running. Only if: it succeeded or failed, it
  ran at least so long, the command matches a wildcard (`make *`), the terminal
  is local, over ssh or to one saved host, and you are not looking at it. Do:
  notify (through Pane attention, so its setting is the master switch), mark the
  tab, offer a skill, or — on a schedule — open a tab with a skill's text at its
  prompt. **Nothing a rule does runs a command**: an offered skill waits under
  Activity until you press Use, which puts it in the composer's input, and a
  tab's prompt is left for Return. A rule started by output can only notify or
  mark, because output is text anyone can write — a file you `cat`, a page you
  `curl`, a server at the far end of ssh. Each rule waits at least ten seconds
  between firings, all of them together fire at most twenty times a minute, and
  a scheduled time missed while the Mac slept is listed as missed, not run late.
  The Activity list is kept in memory and names rules and tabs, never output or
  commands. Rules stay on this Mac and are not in exported snapshots. Design:
  [`docs/design/automations.md`](docs/design/automations.md).
- **Command Studio** — a panel on the right, from the rail's `···` menu (pin it to
  the rail, or open it from the panels menu or the command palette). **Reference**
  shows program flags and examples. **Build** gives the workbench the full panel,
  **Explain** breaks down the draft, and **Validate** shows its risks and checks
  and can jump to the text that needs editing. These views share the same draft.
  **Learn** grades a `grep` exercise against a simulated log. **History** shows
  recent completed commands from the focused local zsh session when Shell
  Integration is enabled. It shows the command's first line, exit status, and
  duration. **Saved** uses the same skills as the Skills panel and can save the
  draft or open the reference page for a skill's command.
  224 programs have pages written for this app,
  for the BSD versions of the tools macOS ships; for any other program the **Manual** section shows the manual
  page installed on this Mac. The **Flags** list is the table the composer
  completes from when you press Tab, so a flag is written down once: it covers
  223 tools, among them the macOS network and system ones (`ipconfig`,
  `networksetup`, `scutil`, `pmset`, `launchctl`, `diskutil`, `tmutil` and
  others), written from Apple's own manual pages and checked against them, and
  `nmap`, `tshark` and `wireshark`, written from their projects' own manual
  pages (they are not installed with macOS). For
  everything else the page has a **Manual (from this Mac)** section: the
  synopsis, commands and options of the program's manual page as installed on
  this Mac, read when you open the section. It runs `/usr/bin/man`, which only
  reads a file, never the program itself; sends nothing anywhere; and reads
  nothing until opened. A program with no page there says so, and **Open in
  terminal** puts `man <name>` in the composer's input, unrun. A dock under the
  page previews a command without running it, on made-up files and processes:
  `rm *.jpg` shows a folder before and after, `kill 4213` does the same with a
  process list, and what cannot be worked out is shown as example output,
  labelled as such. Typing narrows the
  list as fzf does — `gitcm` finds
  `git commit -m` — with the best match already open and its matching letters
  emphasised; ↑ ↓ move down the list, Return inserts the best command, Esc
  clears. Typing a sentence — "undo my last commit", "find big files" — searches
  by what the words mean instead, offline: nothing leaves the Mac. A control sets
  Letters, Words or Auto, and Auto says which it chose. **Insert** takes a command
  back to the terminal and puts it in the composer's input, as Skills does: it is
  not run, Return is still what runs it, and a `{{placeholder}}` is left in place
  for you to fill in, so an unedited Return fails rather than guesses. Measured on
  45 questions it had not been tuned on, before fixing what they showed, the
  offline search put the right program first 78% of the time and in the top
  three 87% (measured while tldr-pages examples were still bundled, so it is
  not a figure for the hand-written pages alone); the method, and what the
  misses were, are in
  [`docs/design/command-center.md`](docs/design/command-center.md).
  **Ask AI** is optional and never happens by itself: with an assistant set up
  (Settings → AI), it asks that assistant to choose among the 40 commands the
  search found closest — it is not asked to write one — after a sheet that names
  the host and can show every character. What goes is your question, with keys
  and passwords masked, and those 40 lines; nothing from your terminal. A number
  the assistant answers with that is not on the list is dropped, and the picks are
  only ever shown.
- **Quick connect** — the sidebar's Connect menu lists saved hosts, saved
  screen-sharing endpoints, and whatever the local network is advertising right
  now. VNC and RDP open through the system's own client; SSH, SFTP and web open
  in the app.
- **Environment panel** — from the panels menu, the command palette, or
  **Inspect Environment** on a terminal's right-click menu: for the terminal in
  focus, every folder on its `PATH` in order, with what is wrong with each — a
  folder that is not there, a duplicate that never decides anything, `.` or an
  empty entry (wherever the shell is, so a program in a project folder can stand
  in for a system one), a `~` PATH does not expand, a folder others can write to
  — and where each came from (`/etc/paths`, `/etc/paths.d/…`, iTERMiNAL's own
  tools folder, added last on purpose). **Which runs** takes a name and lists
  every executable of it along `PATH`, the first marked as the one that runs,
  links followed to their Homebrew formula. Then the environment the shell
  started with, read from the kernel, each variable marked when iTERMiNAL set it
  or the tab's launch did, and — when a program is running in front of the
  shell — the environment *it* started with, which has everything the shell had
  exported by then. Each part says how current it is: the shell's own
  environment is as it started, so a later `export` and anything `.zshrc` did
  are not in it; with [shell integration](#shell-integration) on, `PATH` is the
  live one. Values that look like credentials are hidden until **Show**, and the
  filter matches only values that are shown. The shell integration's code is
  never shown. A remote tab's environment is on another machine and is not read.
  Design: [`docs/design/environment-inspector.md`](docs/design/environment-inspector.md).
- **Data panel** — JSON (and JSON Lines), YAML and TOML as a tree: paste it,
  drop a file on it, choose **Inspect Data** on an HTTP response, or choose
  **Open in Data** on a terminal selection that is an object or a list, or a file in the file browser
  (`iterminalctl data.open path=…` too). The tree opens a page of a level at a
  time, so an array of a hundred thousand items opens at once; ⌥-click opens or
  closes everything below. **Source** shows the text with the selected value
  selected, and a click in the text finds its value. A **JSONPath** box lists
  what matches, to copy or open as a document of its own, and the path of what
  is selected is one click to copy. **Convert** writes it as JSON, YAML or TOML
  in a new tab and says what did not survive — TOML has no null, comments do not
  carry over, dates become strings in JSON. YAML is read as configuration files
  write it: block and flow collections, every kind of scalar, anchors and
  aliases (kept as references; expanding them stops at a million nodes, so a
  "billion laughs" file cannot run the Mac out of memory), merge keys, tags
  shown as labels, and the core schema's types, under which `yes` and `on` stay
  strings. What it does not read, such as complex `?` keys, is an error with its
  line. TOML is read in full, with its rules on redefining keys and tables.
  Documents are kept in memory, ten at most, and written only by Save As.
  Design: [`docs/design/data-explorer.md`](docs/design/data-explorer.md).
- **Containers panel** — the containers Docker, Podman or nerdctl knows about,
  grouped by Compose project, with a state dot, the image, the tool's own status
  line and a chip per published port (it opens `http://localhost:<port>` in the
  browser panel, or in Web Studio from its menu). It finds the tool on
  PATH, in the usual folders, and where OrbStack, Docker Desktop and Rancher
  Desktop keep theirs, offers a picker when there is more than one, and names
  the tool and Docker context in use in its footer. While the panel is on
  screen it follows the engine's `events` and lists again when something
  changes; when it isn't, nothing runs. **Start**, **Stop**, **Restart**,
  **Pause** and **Resume** run the tool directly, and so do a Compose
  project's **Start / Stop / Restart All**. **Logs** and **Shell** open a new
  tab running `logs -f` or `exec -it … sh`, so find, copy and scrollback work
  as in any terminal. Those commands name the container by its ID, checked to
  be hex, never by its name. **Inspect** opens the result in the Data panel.
  **Remove** asks first and only offers a stopped container. An engine that
  isn't running is reported, never started. No prune, no images or volumes.
  Design: [`docs/design/containers-panel.md`](docs/design/containers-panel.md).
- **Notes panel** — a scratchpad beside the terminal (⌥⌘N), saved as you type
  and kept out of exported snapshots.
- **Web Studio** — a request builder and response viewer, as a split pane or
  a right-hand panel (⌥⌘R): method, URL, headers, body; pretty-printed JSON;
  ⌘Return sends from anywhere in the pane; "Copy as cURL"; per-pane history.
  Requests only ever go out over HTTPS, or plain HTTP to this Mac itself —
  never a relaxed ATS exception for an arbitrary host. History is run
  through this app's best-effort secret masking (values that look like
  credentials, not a guarantee) before it touches disk, and stays out of
  exported snapshots.

  *Pages and sizes.* Web Studio has three modes — **Requests**, **Site Explorer**
  and **Network** — and the same pane keeps its request, history and crawl when
  you move between them, resize it, dock it or pop it out. It fits a split pane
  from 280 pt wide, a docked panel from 360 × 340 pt, and a pop-out window is
  never smaller than 360 × 384 pt. When it is narrow or short, the Network and Extract page lists become a menu
  above the page, and a results footer's buttons become icons with the same
  names for VoiceOver. ⌘Return sends from the
  pane that has focus, not from another one. Closing a pane stops its crawl;
  hiding, docking or popping it out does not.

  *Connection.* Beside Body, Headers and Extract, the **Connection** tab says how the
  response came: each hop's protocol (HTTP/1.1, h2, h3), TLS version and cipher,
  the address reached and what kind it is, and a bar of where the time went —
  DNS, connect, TLS, request, waiting, download, a part that did not happen
  shown as such. Then the certificates the server presented, the server's own
  first, read field by field (names covered, validity, key, usages, where to
  check revocation, Certificate Transparency timestamps counted), whether they
  cover the host asked for, the system's verdict in its own words, fingerprints,
  and PEM or DER to copy or save or open in the #HEX panel. **Copy Chain PEM**
  and **Export Chain** take the whole chain at once: as one PEM file, or as a
  PKCS #12 trust store that Java's `keytool` and `openssl pkcs12` both read — each
  certificate marked as trusted, the way `keytool` marks one it imports, and no
  private key, since there is none to hold. Its password (`changeit`, Java's own,
  unless you change it; ASCII only, because Java refuses anything else) guards
  against changes, not against reading. The chain is exactly the one the server
  presented: nothing is fetched to complete it. The verdict is recorded and
  never changed: the request is trusted or refused exactly as before. Last, notes
  on the response's security headers — HSTS, CSP, framing, `nosniff`, cookies by
  name and flags, never their values — which are notes, not a grade. A padlock
  beside the status (`TLS 1.3 · 61 days`) opens the tab. All of it is held in
  memory with the response and never written down.

  *Collections.* The column beside the builder switches between **Collections**,
  **Request History** and **Browser Visits**. Collections are folders of `.http` files — the format JetBrains' HTTP
  Client and VS Code's REST Client share — chosen with **Add Folder…**, or
  **Open in Web Studio** on a `.http` file in the file browser, plus *Saved
  Requests*, the app's own. A click loads a request into the builder and sends
  nothing. **Save** — or **⌘S** while Web Studio has focus — writes it back into its file, changing only that request's
  lines: comments, spacing and anything not understood — a JetBrains response
  script, which is kept and never run — come back exactly as they were, and a
  request saved unchanged leaves the file byte for byte the same. **Save to
  Collection…** adds a request to the end of a file, or starts a new one.
  `{{variables}}` are filled in when a request is sent, from the chosen
  environment (`http-client.env.json` in the collection's folder, JetBrains'
  file), the file's own `@name = value` lines, and `{{$uuid}}`,
  `{{$timestamp}}`, `{{$isoTimestamp}}` and `{{$randomInt}}`;
  `{{login.response.body.$.token}}` and `{{login.response.headers.X-Token}}`
  read the last response of a named request in the same file, held in memory
  only. A name with no value stops the request, with the reason; it is never
  sent as braces. **A secret's value is kept in the Keychain**, its name in the
  environment file with an empty value, and **it is sent only to the hosts
  listed for it**: a `.http` file pulled from a repository with a new address in
  it cannot carry your token there. History keeps `{{token}}` where a secret was
  sent, not its value. `{{$processEnv}}` and `{{$dotenv}}` are refused, so a
  file from elsewhere cannot read this Mac's environment. A body of
  `< ./file` sends a text file beside the `.http` file, never one outside its
  folder. **Copy as cURL** copies the request as written; **Copy as cURL,
  Variables Filled In** copies it as it would be sent, secrets and all, and says
  so. **Copy as Code** does the same as a Python (`requests`), JavaScript
  (`fetch`), Go (`net/http`) or Swift (`URLSession`) snippet that prints the
  status and the body, every value escaped as that language's string literal; the
  browser's Network view offers it beside Copy as cURL. Design:
  [`docs/design/http-collections.md`](docs/design/http-collections.md).

  *Importing from Postman.* **Import…**, under the collections, reads a Postman
  collection (v2.0 or v2.1, exported as JSON) into one `.http` file in a
  collection you choose, or a Postman environment into a collection's
  `http-client.env.json`. A sheet shows what will be written, and where, before
  anything is; nothing is sent. Folders become part of each request's name, and
  `{{variables}}`, path variables, raw, form and GraphQL bodies, and Bearer, Basic
  and API-key sign-in come across. **Credentials do not go into the file**: a token,
  password or key the collection held as plain text becomes `{{token}}`,
  `{{basicAuth}}` or `{{apiKey}}`, with a note to set it in an environment, as a
  secret, and a collection variable that looks like a credential is left out the
  same way. An environment's secrets — Postman's own, and values named or shaped
  like one — go to the Keychain, sent only to the hosts you list (filled in from
  the environment's addresses). What is not carried over is listed, never dropped
  in silence: scripts (this app runs none), multipart and file bodies, other
  sign-in schemes, switched-off headers, and Postman's random-data variables. Each
  request is read back after it is written, and one whose body has a line the
  `.http` format would read as something else is left out, with its name, rather
  than corrupting the file.

  *Building a request.* The method menu's **Other…** takes any method
  (`PROPFIND`, `REPORT`), refusing one with a space or other character that
  could end the request line early. Each header row has a checkbox: switched
  off, it stays in the builder and is not sent. The chevrons beside a header's
  name and value offer common ones (`Content-Type`, `Bearer `…); choosing one
  fills the field and sends nothing. The **Content-Type** menu above the body
  picks JSON, text, XML or a URL-encoded form and writes that header. For
  JSON, a mistake is shown with its line and column once the body has been
  still for a moment, and **Format JSON** indents it keeping the keys in the
  order typed and numbers as written. Pasting a `curl` command into the
  address field — or **Paste cURL** in the ⋯ menu — loads it into the builder
  and sends nothing; options this client does not apply (`-k`, a proxy, a
  multipart form, a body read from a file) are named, not silently dropped.
  What you were building (method, headers, body, and the address when it has
  nothing to hide) is kept across a relaunch beside the history, under the
  same masking, outside exported snapshots: a header whose value looks like a
  credential comes back empty and switched off, and a note says so.

  *Reading the response.* The status is coloured by class — a 3xx is blue,
  not green — beside the content type, and a redirect shows where the
  response came from. The body is searchable (**Find**, or ⌘F while it has the
  keyboard) and wraps or scrolls sideways. A response that is not text says
  what it is; a picture is drawn only when you press **Show Image**, within
  the Extract tab's size and pixel limits, and **Open in #HEX** shows the
  bytes in the #HEX panel. An error that has a fix offers it: **Use
  https://** for a blocked plain-HTTP address (it changes the field; you
  press Send), or a way to the setting for a timeout or a response over the
  limit.

  *History.* A filter box (every word must match: `post 404 api`), a pin that
  keeps a request past the 200-entry limit and a Clear History, Delete for the
  selected row, and an age on each row. The column hides itself in a narrow
  pane, and the sidebar button at the left of the toolbar shows or hides it.
- **Site explorer** — the HTTP pane's second mode (Request | Explore): type an
  address and walk what the site publishes like a directory, with `ls`, `cd`,
  `tree`, `find`, `get` and Tab completion. See
  [Site explorer](#site-explorer) for what it reads and what it won't.
- **Extract** — the response area's third tab reads the response in hand into
  lists you can filter, copy, save and open: a page's links, images, video and
  audio, files, headings, tables, metadata, structured data and readable text
  (plain or Markdown), and the rows of JSON, CSV and feeds — with a query box
  that speaks CSS selectors, XPath, JSONPath and regular expressions. Images,
  media and files can be downloaded, after a sheet that says from where, into
  which folder, and what will not be fetched. Image previews (off until you turn
  them on), a same-site crawl that obeys `robots.txt`, and **AI Extraction…**, which has your
  AI assistant read the page into rows, are each one click, after a sheet that says
  what they will do. See [Extract](#extract).
- **#HEX panel** — drop any file on it (⌥⌘Y), or choose one, and see every byte:
  as hex, decimal or octal with the text beside it, or as the bits. It reads only
  the part you are looking at, so a multi-gigabyte video opens as quickly as a
  note. Click or drag to select; the inspector reads the selection as numbers of
  each size (little- or big-endian), a character, text, a time and an address.
  Find bytes or text (the magnifier, or ⌘F while the dump has the keys; ⌘G and ⇧⌘G for the next
  and the one before): hex such as `DE AD ?? EF` where `??` is any byte, or text in UTF-8, UTF-16
  or Latin-1, with A to Z in either case if you like; or a **number**: a value such as `100`,
  `-5`, `0x1F` or `3.14`, or a range such as `100..200`, stored as an 8- to 64-bit integer, signed
  or not, or a 32- or 64-bit float, in either byte order, anywhere or only at offsets that are a
  multiple of its size. It wraps round the file, and a big file is
  searched in the background and can be stopped by searching again.
  Select bytes and the **Selection** menu under the dump hashes them (MD5, SHA-1, SHA-256,
  SHA-512 and CRC-32, up to 64 MB) or sends them, up to 4,096 bytes, to a tool of the Bytes
  panel; the bookmark beside it marks them.
  Go to an offset (`0x1F40`, `+16`, `end-0x20`, `50%`), and copy the selection as
  hex, a C array, Python bytes or Base64. Folders, pipes and devices are refused, as they
  are not a fixed set of bytes.
  A file you can write to can be **edited**: click the dump and type hex digits in the
  cells (two to a byte, when the cells are shown as hex), 0s and 1s in the Bits outlook
  (one bit at a time, from the highest; click one of a cell's eight digits to start at that
  bit, which is how to flip one flag), or characters in the text column; the heavier outline
  shows what takes the typing. A file that is
  read-only, or in a folder that is, or that has other names (hard links, which a save
  would leave with the old bytes) opens with a Read-only badge that says why. **Overwrite** changes the bytes
  under the cursor, so nothing moves, which is what you want when studying a format;
  **Insert** puts new bytes in before the cursor and lets Backspace and Delete take bytes
  out, and moves everything after them (the Edit menu's "Add bytes at the end" is how to
  add to the end). Undo and redo (⌘Z, ⇧⌘Z) step back through what you typed, a run of typing
  being one step; the Edit menu also fills the selection with 00 or FF. ⌘S saves, and a save
  is never in place: the new content is written to a file of its own beside the original,
  checked (its length, and the room in the folder, before), and only then swapped in, so a
  crash or a full disk leaves the original as it was. When only bytes were overwritten the file
  is copied first (which APFS does without writing the data) and just the changed bytes are
  written, so one byte changed in a multi-gigabyte video is not a multi-gigabyte write, and
  needs no more room than the bytes that changed. The old
  file is kept as `name.bak` unless you turn that off, and a save is refused if the file was
  changed by something else since it was opened. Changes you have not saved are asked
  about before another file replaces them, before the file is closed, and before the app quits.
  The **Structure** outlook takes a PNG, a JPEG, a GIF, a BMP, an icon, a WebP, a TIFF,
  a HEIC or AVIF, a JPEG 2000 or JPEG XL image, an MP4 or QuickTime movie, a PDF,
  a ZIP archive (or a .docx, .xlsx, .jar, .apk), a Word 97–2003 document (.doc) or another
  compound file (.xls, .ppt, .msg, .msi), a CSV or TSV table, any text file, an ELF,
  Mach-O or Windows (PE) program or library, a Java class file, a gzip or tar archive, a WAV,
  AVI or other RIFF file, an MP3 or FLAC, a binary property list, a `.DS_Store`, a pcap or a
  pcapng capture apart into its fields, each tied to its bytes: click a field and its bytes are selected
  in the dump below, select bytes and the field that holds them is shown. A PNG
  is its chunks, with their CRCs checked (the first 512 MB of chunk data; past
  that a CRC is shown, not checked). A capture is its packets, and a packet is
  opened down through its link layer (Ethernet with VLAN tags, Linux cooked,
  loopback or raw IP), ARP, IPv4, IPv6 and its extension headers, TCP with its
  options, UDP, ICMP and ICMPv6; checksums in a capture are shown, not checked,
  as a capture taken on the sending machine often holds ones the network card
  had not filled in yet. A JPEG is its segments (the tables, the frame header,
  Exif and the other application data, each scan of the compressed image) and an
  MP4 its tree of boxes, with the movie, track and sample headers, the codec
  setup, the tables that index the samples and the tags decoded, and the
  media data itself left unread. A GIF is its blocks, with each frame's delay, how long
  one loop of an animation takes, and the loop count, and each frame's pixels are
  decompressed when it is opened to check they are as many as its size says, that none
  uses a colour its table does not have, and that the data is not damaged; a BMP its headers (of any of the seven sizes), colour masks and
  table; an icon its directory and each image, PNG or bitmap; a WebP its RIFF chunks,
  animation frames included; and a TIFF its directories with every tag named and
  its values worked out, including the Exif, GPS and interoperability directories
  the tags point at, with the strips or tiles of pixels and an embedded thumbnail
  found. A HEIC or AVIF is its boxes, the items listed with where each one's bytes
  are, and the properties of the picture (size, crop, turn, bit depth, colour,
  codec setup); a JPEG 2000 is its boxes and the size in its codestream; a JPEG XL is
  its size header, bare or in its box container. A ZIP is read from the central
  directory at its end, and each entry is shown where it lies: its local header, its
  compressed data (when it is opened, a stored entry is read and a deflated one
  decompressed, up to 64 MB, and its CRC-32 and size checked against what the archive
  records, so a damaged entry is found), and its data descriptor, with the extra fields (Zip64, timestamps, Unix ids) opened and any program
  in front or bytes between entries named. An ELF is its header, program headers and
  section headers, with the symbols, dynamic table, notes and relocations of each
  section opened, in either class and byte order; a Mach-O is its header and load
  commands (segments with their sections, symbols, libraries, build version, entry point,
  code signature), and a universal binary shows each architecture where it lies. A
  Windows program is its DOS header and stub (with the Rich header named), its PE and
  optional headers, data directories and sections laid out in file order, with each DLL it
  imports and the functions it takes from it, and any certificate table and data after the
  program; a section that can be both written and run is pointed out. A Java class file is
  its constant pool, with every entry resolved to what it names, then its fields and methods,
  each method's bytecode and exception table. A gzip file is its members, each decompressed
  to check its CRC-32 and size; a tar archive its headers, with their checksums checked,
  PAX and GNU long names applied, and each file's data. A WAV is its RIFF chunks, with the
  format read and the length worked out; an MP3 its ID3 tags (pictures included), its
  Xing, Info or VBRI header and its frames, with junk between frames named; a FLAC its
  metadata blocks (stream info, seek table, Vorbis comments, pictures), then its audio. A
  binary property list is its objects with every reference resolved, and a `.DS_Store` its
  B-tree of records (icon positions, window settings, the property lists inside).
  Pictures and files inside these can be saved or opened on their own. A
  compound file, the container of the old Office formats, is a small file system in a
  file, and is shown as it lies on disk: its header, then its sectors in runs, each named
  by what it belongs to (the FAT, the DIFAT, the directory with every entry's fields,
  the mini FAT, the mini stream and the small streams in it, or a stream such as
  WordDocument), with every chain of sectors checked for loops and for sectors two
  streams claim; a Word document adds its file information block and its text, piece
  by piece, and the summary gives its opening words, its length, and the title and
  author. A CSV is its rows and fields, read as Python's `csv` module reads them (quotes,
  doubled quotes, delimiters and line ends inside quotes): the delimiter (comma, tab,
  semicolon or bar) is found from the rows, the header is found when there is one and
  names each field, and rows with the wrong number of fields, quotes that are never
  closed and stray quotes are pointed out. A file is taken for a table by its name
  (.csv, .tsv) or when its first rows agree. Any other text (scripts, XML, HTML and RTF
  included) is its lines, in groups of a thousand: the encoding (UTF-8, UTF-16 or UTF-32
  from a byte order mark or without one, or 8-bit Windows-1252), how its lines end
  (LF, CRLF or CR, and whether they are mixed), and every run of bytes that is not a
  valid character, shown in the line it is in. A PDF is read from the front, as it was
  written: the header, every object with its dictionary and its stream, the
  cross-reference tables checked against the objects they point at, the trailers,
  `startxref` and each `%%EOF`, so a file saved again by appending shows every
  revision. Open a stream and it is decoded through its filters (Flate, LZW,
  ASCIIHex, ASCII85 and RunLength, with PNG and TIFF predictors), up to 16 MB, with
  a look at what came out; JPEG, JPEG 2000, JBIG2 and fax images are left as they
  are, and nothing is decoded in an encrypted file. An object stream lists the
  objects packed in it. Above the tree, what is worth a look before the PDF is
  opened in a reader is listed, in the way peepdf and pdfid list it: JavaScript,
  Launch actions, embedded media, actions run when it is opened or on events,
  attached files, form submission, links to other documents and web addresses,
  XFA forms, JBIG2 images, and names spelt with `#` escapes so that a search misses
  them. They are found by name, in every object and every object stream that can
  be decoded, and nothing is run; click one to go to the object it is in. Any
  field that is a whole file or a stream (a stream as stored or decoded, an
  attached file) can be saved, or opened in the panel on its own, from the line
  under the tree or its context menu. A packet cut short by the capture, or a file cut off
  or lying about its lengths, ends in a field that says so. Any other file is
  named by its first bytes where they say what it is, and the dump still shows it
  all. At most the first 100,000 packets, chunks, segments or boxes are listed; the rest of the
  file is in the dump.
  The **Map** outlook shows what is where in a file you know nothing about. A
  graph along the top plots how random each part is, from 0 bits a byte for
  zeros and padding, through about 4 for text, to nearly 8 for compressed or
  encrypted data. Below it the whole file is laid out as a picture along a
  Hilbert curve, so a run of bytes is one patch and not a thin line: zeros,
  0xFF, text, control codes and everything else each in a colour, or coloured by
  entropy. Point at either for the numbers and what they are typical of; click or
  drag to put the cursor there, and the dump follows. A file up to 1 GiB is read
  whole; a bigger one is sampled, 64 KiB from each of 16,384 places, and the
  panel says so.
  The **Files** outlook lists the files found inside the open one, the way
  hachoir-subfile and binwalk find them: a picture in a document, an archive
  appended to an image, a program in a firmware dump. PNG, JPEG, GIF, BMP, ZIP
  (and so Office files, JARs and APKs), PDF, gzip, RIFF (WAV, AVI, WebP), SQLite,
  7z, ELF, Mach-O and universal binaries, PE, MP4 and other files with an `ftyp`
  box, and PEM blocks are found by their signatures and measured by their own
  headers, so each comes with
  its length and what it says it is (a size, a number of entries); one found inside
  another is listed under it, and bytes left over after the file's own format ends
  are pointed out. Click one to select its bytes in the dump, then **Save As…** or
  **Open in #HEX** to look at it on its own. A file found is never run or unpacked
  beyond what measuring its length needs.
  The **Strings** outlook lists every run of text in the file, as `strings` prints them but
  with where each one is: ASCII and UTF-8, and UTF-16 in either byte order (taken for text
  only in Latin, Greek and Cyrillic, since random bytes make runs of anything else). Set
  the shortest run to list (4 characters at first), filter by what the text holds, and click
  one to select it in the dump; the first 5,000 that match are listed.
  The **Compare** outlook takes a second file and lists where the two differ, offset by
  offset, run by run, with the bytes only the longer one has; the runs are coloured in the
  dump, and the arrows go from one to the next. A file is compared a megabyte at a time,
  and at most 100,000 runs are listed, though every byte that differs is counted.
  The **Bookmarks** outlook keeps named, coloured runs of bytes to come back to, drawn in
  the dump; they are kept by offset for each file (by its full path) between launches, up
  to 1,000 in a file and for the 200 files changed last.
  The Map's **Byte pairs** switch shows, in place of the picture of the file, how often each byte
  is followed by each other byte, as Veles drew it: text is a block in the middle, machine
  code a scatter along its common opcodes, compressed or encrypted data an even grey
  square; point at it for the pair and its count.
- **Bytes panel** — thirty-three small converters in one panel (⌥⌘K), each live as you type:
  the **Universal Converter** takes anything (text, hex, binary, octal, decimal bytes or a
  big decimal number, Base64, Base64 URL-safe, Base32, Base58, Ascii85, URL-encoded text,
  HTML entities, `\u` escapes, Punycode, a hexdump) — it guesses which, and you can say —
  and writes it every other way at once. Beside it: the Binary, Decimal, Hex, Octal and
  **Base** (2 to 36, any size of number) converters; **File Permissions** (a mode in octal or as
  `ls -l` shows it, as switches you click, written every way, changed by `chmod` clauses such as
  `g+w,o-rx` as coreutils' `chmod` changes it, and what a `umask` leaves a new file and folder); **Bits & Bytes** and **Two's Complement**
  as rows of switches you click, with the weight of each bit and how negation works;
  a **Bitwise calculator** (AND, OR, XOR, NAND, NOR, XNOR, NOT, shifts and rotates, at 8
  to 64 bits, bit by bit); **IEEE 754** at 16, 32 and 64 bits with the sign, exponent and
  mantissa coloured and every bit clickable, and what is really stored (0.1 is
  0.10000000149011612 as a 32-bit float); **Varint / ZigZag** (LEB128, as Protocol Buffers writes it);
  a **Text Converter** with a From and a To; **Text → UTF-8**, a card per code point with
  its bytes; an **ASCII table** you can search by character, number or name; **Base64** step by step, three bytes to four
  characters; Base32 / Base58 / Ascii85; **URL encoding** (strict, `encodeURIComponent`,
  `encodeURI`, form) and **URL anatomy** (RFC 3986, each part coloured, the query as a table,
  with a warning for credentials in a URL and look-alike hosts); **Punycode (IDN)**; HTML entities;
  **Hexdump** (writes `hexdump -C` and `xxd` layouts, and reads them back); **ASN.1 / DER**
  (reads hex, Base64 or PEM into a tree with offsets, names well-known OIDs and opens
  OCTET and BIT STRINGs that hold more DER, and builds elements); a **Symbol Demangler** that reads
  C++ names mangled by GCC and Clang (`_ZN…`) and Rust's, legacy and v0, as `c++filt` prints
  them, one at a time or every one in a pasted backtrace or `nm` listing, with Rust's hashes left
  out if you like; hashes and checksums
  (MD5, SHA-1, SHA-224/256/384/512, HMAC, the common CRCs, Adler-32, FNV-1a, with a box to paste an expected
  hash into); Unix **timestamps** (seconds to nanoseconds, ISO 8601, FILETIME and more), **UUIDs**
  (any spelling, version, variant and the time in a v1, v6 or v7 one), a **JWT decoder** that can
  check an HS256, HS384 or HS512 signature, XOR and the classic ciphers (with a one-byte-XOR breaker),
  Morse code, byte order (endianness), data sizes (KB against KiB), and **IP & CIDR** (IPv4 and
  IPv6 in every form, what kind of address it is, subnet masks, ranges and reverse-DNS names).
  Every tool has **Send to…**: it hands its result to any other tool, which opens with those bytes
  as its input, so any format reaches any other. Everything is computed here, on this Mac, and
  what you type is kept only while the app runs, never written to disk.
- **superfile and btop, built in** — two icons at the top right, left of the
  panel toggles, open [superfile](https://github.com/yorukot/superfile) (a
  terminal file manager, ⌥⌘S) and [btop](https://github.com/aristocratos/btop)
  (a resource monitor, ⌥⌘P) in the side panel. Both ship inside the app,
  nothing to install, and both wear the terminal's colours — light, dark, and
  every change between. See [Bundled tools](#bundled-tools).
- **ripgrep, bat and imgcat, built in** — `rg` (fast regular-expression search),
  `bat` (`cat` with syntax highlighting, paged through `less` when it is longer
  than the screen) and `imgcat` (shows a PNG, JPEG, GIF, HEIC or TIFF in the
  terminal itself) are on the `PATH` of every local terminal, after whatever you
  have installed yourself, so yours is the one that runs. See
  [Command-line tools](#command-line-tools).
- **Open a folder from Finder or the Dock** — drop it on the Dock icon, choose
  iTERMiNAL under Open With, or use Services → New iTERMiNAL Tab at Folder; each
  folder gets a tab and nothing is run. See
  [Opening folders from Finder and the Dock](#opening-folders-from-finder-and-the-dock).
- **Proxmox VE** — list the VMs and containers on a cluster over its API, open
  a guest's console in the browser panel, and save a guest as an SSH host. The
  API token's secret half stays in the keychain; a self-signed certificate is
  handled by pinning one you confirm, never by relaxing trust.
- **Local scripting API + CLI** — a Unix-socket JSON API and the `iterminalctl`
  command for creating workspaces, splitting panes, sending input, and driving
  the browser, plus an event stream plugins and agents can subscribe to.
- **Command palette** — ⌘K, fuzzy search over every command in the
  menus, your saved hosts, the themes, the workspaces and the tabs that are open.
  It also finds files: type two or more characters of a name and the files under
  the focused terminal's folder follow the commands (start with `/` to search
  files alone), and Return opens one in your editor, in a new tab beside it. The
  search lists at most 20,000 files, six folders down, and does not go into
  folders that start with a dot or are generated or vendored (`node_modules`,
  `build`, `dist`, `target`, `Pods`, `DerivedData`, `venv`, `Library`…); when it
  stops short, the palette says so. It does not search your home folder or the
  top of the disk (macOS would ask to allow Desktop, Documents and Downloads), or
  a remote tab.
- **Log analysis** — right-click a file in the file browser (on this Mac) and
  choose **Analyze Log…**, or **Analyze a Log File…** in the command palette. It
  reads the *end* of the file, at most 200 KB, masks anything that looks like a
  key or a password, and asks the assistant about it a part at a time (about
  12,000 characters each, so a small local model can cope) before combining the
  notes into one answer — about 21 requests for 200 KB of ordinary lines, more
  when the lines are very long (the sheet gives the exact number). A sheet comes first
  and asks every time: the file, how much of it, which server it goes to (and
  plainly when that is not this Mac), how many requests, how many values were
  masked, and — one click away — every character that would be sent. The model is
  told the log is data and not instructions, and its answer is shown as text:
  nothing in it is run. Masking is best-effort, like the rest of the assistant's:
  it knows the shapes of common tokens and `password=…`, not every secret, so
  don't send a log that is private to a service you don't trust. A file on a host
  is not offered yet.
- **Gentle motion** — panels, the dock, banners and the sidebar's sections
  move on springs, and hover and selection in the sidebar, toolbar and dock
  fade instead of flashing. With Reduce Motion on (System Settings →
  Accessibility → Display) the sliding panels, dock and banners fade in place
  and the springs behind them become a short ease. The app follows the setting
  live, so changing it applies without a relaunch. Splitting or closing a pane
  is not animated.
- **Settings for everything** — grouped as Workspace (General, Appearance,
  Terminal — theme, font, cursor, scrollback, GPU — and Composer), Panels (a
  page for each panel with settings of its own: Browser, Command Studio,
  Files, and Web Studio), and System (Connections, Security, AI, Backup, Shortcuts, and
  Advanced), all applying live.
- **AI assistant** — type `@ai …` in the composer to ask an OpenAI-compatible
  endpoint (OpenAI, Claude, Ollama, or any `/v1` proxy). Keys stay in the keychain;
  replies appear above the input and are never auto-run in a PTY. When a
  command you ran from the composer prints something that reads like an error,
  an **Explain / Fix it** offer appears; a suggested command goes into the
  input for you to review, with a note if it is the kind that is easy to
  regret.

## Requirements

- macOS 14 (Sonoma) or later, Intel or Apple Silicon (universal binary)
- Xcode 26 or later to build it. The app's icon is an Icon Composer file, which
  only Xcode 26 can compile; it is what lets the icon follow the Mac's light or
  dark appearance in the Dock, Finder and Launchpad on macOS 26 and later.
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)

## Running it

It's a native macOS app, so it needs a Mac (14+, Intel or Apple Silicon).
There are two ways to get it running.

### Download a build (no Xcode needed)

From [Releases](https://github.com/JUPiTER-JVCK/iTERMiNAL/releases), where the
newest is at the top. Every green build of `main` publishes its own
**Build _n_** — an optimised Release build, the same configuration a shipped
copy would be — and version tags get a release of their own with a changelog.

Version releases are the only ones with a fixed link:
[`releases/latest`](https://github.com/JUPiTER-JVCK/iTERMiNAL/releases/latest)
resolves to the newest of them, since they are the releases *not* marked as
prereleases. Per-build downloads have no rolling link — this repository has
immutable releases enabled, so a tag can back exactly one release for all time
and cannot be reused, which is why each build gets a tag of its own.

```sh
unzip iTERMiNAL-*.zip
xattr -dr com.apple.quarantine iTERMiNAL.app   # see note below
open iTERMiNAL.app
```

These builds are **ad-hoc signed**: they carry a signature, but not a
Developer ID one, and they are not notarized. macOS quarantines anything
downloaded through a browser — so without that `xattr` line Gatekeeper still
refuses to open it ("damaged or can't be verified"). Right-click → Open works
too. Notarizing needs an Apple Developer ID, which this project doesn't have
yet.

Every build is signed before it is published, and CI fails the build if the
bundle's signature does not verify. An unsigned copy is not a supported way to
run the app: macOS ties per-app permissions, such as Local Network, to a
signature.

To try a branch that hasn't merged, the same app is attached to every CI run
as the **iTERMiNAL-app** artifact under the
[Actions tab](https://github.com/JUPiTER-JVCK/iTERMiNAL/actions). Prefer a
release where one exists: artifacts expire after 90 days and are buried inside
a workflow run, while a release keeps its link forever and sits in the repo
sidebar.

This repository is public, so a release opens for anybody. An Actions artifact
still needs a GitHub account to download.

### Build from source

```sh
brew install xcodegen
xcodegen generate
open iTERMiNAL.xcodeproj
```

Then build and run the `iTERMiNAL` scheme. CI builds pull requests, main pushes,
and version releases on macOS (`.github/workflows/build.yml`), using the XcodeGen release pinned in
`scripts/tools.env`. Homebrew's may be newer; if a generated project misbehaves,
that pinned version is the one CI has proven.

That build leaves out the bundled tools (superfile, btop, ripgrep, bat), the
icon font, and says so where each one
would appear. [Bundled tools](#bundled-tools) has the commands that fetch them
into `Vendor/`, which the build copies in when it is there.

### Cutting a release

CI sets the About box version from the release input or tag. Keep
`MARKETING_VERSION` in `project.yml` aligned with the latest stable release for
local builds and CI snapshots.

**From the Actions tab.** Run the **Build** workflow with a `version` input
(`0.112` or `v0.112` — the `v` is optional). It builds first and only then
creates the tag and the release, using `GITHUB_TOKEN` from inside the run.

**Or push a tag**, if you have a checkout and the access:

```sh
git tag v0.112 && git push origin v0.112
```

Either way CI publishes the zip with a generated changelog, and the changelog
runs from the previous `v*` tag — stated explicitly, because the default
baseline would be the `build-*` prerelease published minutes earlier at the
same commit, which is no range at all.

The workflow validates the version before compiling the app. A manual run
also requires an unused version tag.

## Shell integration

### Command results, built in for zsh (opt-in)

Settings → Terminal → **Shell integration**, off until you turn it on. A new zsh
tab on this Mac is then started with two small hooks that tell iTERMiNAL when a
command starts, which command it is, and what status it ends with. Nothing in your home folder is
changed: iTERMiNAL points zsh's `ZDOTDIR` at a private folder
(`~/Library/Application Support/iTERMiNAL/ShellIntegration/zsh`) holding one
`.zshenv`. zsh reads it first; it adds the hooks, puts `ZDOTDIR` back exactly as
you had it — a `ZDOTDIR` you set yourself included — and loads **your**
`.zshenv`. Every other startup file, yours and the system's, is then read from
where it really is, as if iTERMiNAL had not been involved, so nothing that uses
`ZDOTDIR` (the place your history file is kept, say) is pointed at the app's
folder.

- A tab whose last command failed shows `exit 1` (or whatever it was) in the
  sidebar in place of the time, until the next command starts.
- **Notify when a long command finishes**, in the same section: when a command
  that ran for as many seconds as you choose ends in a tab you are not looking
  at, you get an in-app mark or a system banner — whichever *Pane attention*
  is set to — naming the command when it could tell what you typed, with its
  status and how long it ran.
- The tab is named after a command even when Tab finished it or ↑ brought it
  back, which keystrokes alone cannot follow, and the quick reference knows what
  was run the same way — `sudo vim`, `docker exec -it`, `git add -p`. A command
  typed with a space in front still never names the tab.

What it is not: it works for **zsh only**. bash, fish, ssh sessions, and a tab
that was already open are left exactly as they were. The folder is made private
to your account and checked every time; if it is a link, someone else's, or open
to others in a way that cannot be fixed, the shell starts the ordinary way
instead. Besides a status and the start and end of a command, the hooks send
the first line of each command as you typed it, a thousand characters at most —
to this tab only, over the same terminal that already carries your keystrokes
and the shell's echo of them. It is signed with a random code made for that shell
as it starts and taken back out of its environment at once, so nothing the shell
runs inherits it and nothing printed to the terminal — a file you `cat`, a
program over ssh — can pass for a command. iTERMiNAL keeps it in memory where a
typed line goes, under the same rules: the tab's name and the quick reference's
record of what ran. Before a prompt, when it has changed, the hooks also send
`PATH` — only `PATH`, nothing else from the environment, signed with the same
code, and not at all when it is over 4000 characters — for the Environment
panel, which can then show `PATH` as it is after your `.zshrc`. They use OSC 633, the code VS Code's integration uses,
because SwiftTerm already handles OSC 133 itself and keeps no exit status; and
the marks are believed only from a tab started with the hooks. A program running
in such a tab can still print a start, an end or a status, which could change
that tab's status line or raise the long-command notice — no more than it can
already do with a bell or an OSC 777 notification — but not a command line,
which needs the code.

These files run inside your own login shell, so they are tested as one: CI
writes them exactly as the app does and runs them in the runner's real zsh, on a
pseudo-terminal, for login and non-login shells, with a `ZDOTDIR` of your own,
with a `.zshenv` that moves it, with a `precmd` of yours that fails, and with
options such as `NO_UNSET` and `KSH_ARRAYS` set — and checks that anything
reading `ZDOTDIR` afterwards, the system's own startup files included, sees
yours, that each command's first line arrives exactly as typed (UTF-8, a
backslash, a leading space and `!!` included), that the code reaches nothing
the shell starts, and that the same shell started without them reports nothing. See
[`scripts/shell-integration-check`](scripts/shell-integration-check/check.py).

### Working directory (OSC 7)

The sidebar and file panel follow your working directory via OSC 7. zsh
doesn't emit it by default — add this to `~/.zshrc`:

```zsh
# Report the working directory to iTERMiNAL (OSC 7)
if [[ "$TERM_PROGRAM" == "iTERMiNAL" ]]; then
  _iterminal_cwd() { print -Pn "\e]7;file://%m%d\a" }
  precmd_functions+=(_iterminal_cwd)
fi
```

## Colored output

Settings → Terminal → **Colored output**, on by default, applies to terminals
opened after you change it. It does what the zsh plugins
[zsh-colored-man-pages](https://github.com/ael-code/zsh-colored-man-pages),
[zsh-colorls](https://github.com/Kallahan23/zsh-colorls) and
[zpm-zsh/colors](https://github.com/zpm-zsh/colors) do, with nothing to install
and for whichever shell the terminal starts — bash and fish get it too. It
wraps and intercepts nothing: it adds a few environment variables, the ones
those commands already read, to each **local** shell.

| Setting | Variables | What you see |
|---|---|---|
| **ls: directories, links and scripts** | `CLICOLOR=1`, `LSCOLORS` | macOS's `ls`: folders in bold blue, symbolic links in bold cyan, programs in bold green, and sockets, pipes, devices, set-id files and writable folders in the usual extra colors. macOS's `ls` colors by kind of file and has no way to color by ending: an archive or a picture is plain there. |
| | `LS_COLORS` | GNU `ls --color` and eza read this instead, and add archives (red), pictures and video (magenta) and audio (cyan) by their ending. |
| **More file types in ls (GNU ls, eza)**, off by default | `LS_COLORS` | Adds source code (bright yellow), config and data (green), documents (blue) and logs and temp files (grey) by their ending. Only the theme's own sixteen colors, so these follow a theme change too. Needs the ls setting above; macOS's `ls` ignores it. |
| **man pages and less** | `LESS_TERMCAP_*`, `GROFF_NO_SGR=1` | Headings, command names and option names in bold red; what you fill in (`file`) in green; `less`'s own status line in yellow on blue. These are the choices zsh-colored-man-pages made. |

- **The theme decides how they look.** Every color is an ANSI palette number,
  never an RGB value, so the output follows a theme change and reads on a light
  theme and a dark one alike. The terminal draws bold in the bright variant of
  a color, so "bold blue" is whatever bright blue the theme has.
- **Anything you set wins.** The variables are set before your shell's startup
  files run, so a `LSCOLORS` or `LESS_TERMCAP_md` in `.zshrc` replaces ours, and
  a variable already present in the environment the app was started with is
  left alone. A non-empty `NO_COLOR` — the convention for "no color, anywhere"
  — switches the whole thing off.
- **Local shells only.** SSH and Mosh sessions, superfile and btop are not
  given any of it.
- **Some commands only color when asked.** `grep` prints its matches plain
  unless it is given `--color`, whatever the environment says, and iTERMiNAL
  does not edit your shell's startup files. Settings → Terminal → *grep, GNU ls
  and other commands* shows the three aliases to add and has a Copy button.
- **What it is not.** The terminal never rewrites output after the fact, and
  nothing here wraps commands in a colorizer the way zpm-zsh/colorize wraps
  them with `grc`. What you type in the composer is colored separately — see
  the composer in [Features](#features). What you type at your shell's own
  prompt is drawn by the shell, so coloring commands, functions and paths there
  is the shell's job: fish does it out of the box, and for zsh it is
  [zsh-syntax-highlighting](https://github.com/zsh-users/zsh-syntax-highlighting)
  (`brew install zsh-syntax-highlighting`, then the `source` line Homebrew
  prints, in your `.zshrc`).

## Opening folders from Finder and the Dock

Two ways to get a tab in a folder without opening the app and typing `cd`:

- **Drop a folder on the Dock icon**, or choose iTERMiNAL under **Open With** in
  Finder. Each folder gets a tab. A file that reaches it, as with
  `open -a iTERMiNAL notes.txt`, gets a tab in the folder it is in, the rule the
  file browser already follows.
- **Services → New iTERMiNAL Tab at Folder**, for a folder selected in Finder.
  It also takes a path written out as text: select `~/Projects/app` in any app
  and it is offered. A line is one path; quotes around it and a leading `~` are
  understood, and anything that is not an absolute path to something that exists
  is left out.

Neither runs anything. The tab is an ordinary new tab, started in that folder,
and what you type there is up to you.

Some limits, so none of them is a surprise:

- **At most 8 tabs from one request.** A tab is a shell, which is a process;
  selecting a few hundred files and choosing the service should not start a few
  hundred. When some are left out, an alert says how many.
- iTERMiNAL is listed under Open With as an *alternate* handler for folders. It
  does not become what folders open with: that stays Finder, and the build checks
  the rank it ships with.
- macOS decides where a Service appears and whether it is switched on. It is
  registered from the app's Info.plist, so it can take a first launch from
  `/Applications`, or logging out and in, to show up; **System Settings →
  Keyboard → Keyboard Shortcuts → Services** is where to look if it does not.
- A button in Finder's toolbar is not part of this: it needs a Finder extension,
  which is a separate piece of the app that does not exist yet.

The pure part (which folders, how many, a file standing for its folder, what is
ignored) is checked in CI. What macOS does with the Info.plist entries — whether
the Dock icon lights up, where the Service shows — was not exercised on a Mac
when this was written.

## Ghostty configuration

The same thirty-four palettes, exported for [Ghostty](https://ghostty.org), with a
config that carries the rest of the design — muted slate-green background over
the usual black, Nerd Font, padding, translucency, tinted split dividers — plus
matching btop, starship, yazi, fzf and fastfetch configs.

```sh
cd contrib/ghostty && ./install.sh --extras
```

The themes are generated from `TerminalTheme.swift`, so a scheme looks the same
in both terminals — and `--theme` re-themes the companions too, so btop and
starship follow the terminal rather than staying one palette behind:

```sh
./install.sh --extras --theme iterminal-tokyo-night
```

See [`contrib/ghostty/README.md`](contrib/ghostty/README.md).

## Markdown preview

Right-click a Markdown file (`.md`, `.markdown`, `.mdown`, `.mkd`, `.mkdn`,
`.mdwn`) in the file browser and choose **Preview Markdown**. On this Mac it is
read in place; on a host it is fetched to a temporary copy first, like **Open**.
A file over 5 MB is not previewed.

A README is someone else's text, so the preview does not trust it, in three
layers, any one of which would be enough:

- **The converter writes only what it knows.** Everything in the output is
  escaped text or a tag the converter wrote itself, from a short list (headings,
  paragraphs, emphasis, lists, quotes, code, tables, rules, links). A tag in the
  source — `<script>`, `<img onerror=…>`, `<iframe>` — is shown as the text it
  is, never passed through. A link is made only for `http`, `https`, `mailto` or
  a `#fragment`; any other address, `javascript:` and `data:` and a relative path
  included, becomes plain text that shows the address on hover and goes nowhere.
- **An image is a caption.** There is no `<img>`: a README's badges would
  otherwise fetch from wherever they like, and say who is reading. You see
  *Image: the alt text* in its place.
- **The page and the view are locked down too.** The page carries a policy that
  allows no scripts, no fetches and no frames, and the web view that shows it
  has scripting off, keeps no data, and approves no navigation of its own: a link
  to the web opens in your default browser, and a link within the page scrolls.

What it does not do: reference-style links (`[text][ref]`), footnotes, raw HTML,
syntax colouring in code blocks, or relative links to other files — they show as
the text they are. The converter is tested in CI against hostile documents, a
random-markup fuzzer, and documents built to be slow (deep nesting, a hundred
thousand brackets, a paragraph of unmatched backticks); it reads at most a
million characters, nests quotes and lists ten deep, and parses at most 20,000
characters of one paragraph for markup.

## Scripting API

Enable the API in **Settings → Security** and install the bundled CLI from the
same panel. For a script, create a **Client Grant**, pick the individual
commands it needs, choose a workspace if appropriate, and set its lifetime.
For terminal input or browser control, enable the corresponding global switch
as well. The grant ID can be passed to iterminalctl directly.

```sh
iterminalctl --keychain ping
iterminalctl --client CLIENT_UUID tab.list
iterminalctl --client CLIENT_UUID terminal.capture session=SESSION_UUID
iterminalctl exec --client CLIENT_UUID web1 uptime
```

macOS may prompt for Keychain access for each newly installed CLI build or item.
Use `--no-keychain-prompt` for unattended scripts.
Use `--token-stdin` to pass a copied token through a pipe, or `--token` for
existing callers that already pass one as an argument. A custom socket requires
an explicit credential option. The default client reads the optional shared
token file first and otherwise uses the shared Keychain item. `--keychain`
reads the shared item directly.

The shared credential starts with `help`, `ping` and `app.info`. Upgrades
keep the legacy Keychain item. Older scripts can use **Allow full access with
the shared token** and, if they read `api.token`, **Write shared token file for
older clients**. Review each script's privileges before enabling shared access.
Existing per-host authorization still applies. The app removes the mirror
when the API or mirror setting is off, including at launch, and reports any
cleanup failure in Settings.

Workspace grants filter listing results to the chosen workspace. When
addressing a tab, terminal session, browser pane, or workspace explicitly, use
its UUID. Implicit selection and focus must resolve in the granted workspace.
Application-wide resources such as saved connections, standalone browser tabs
and file listing require a grant for all workspaces. A workspace-scoped
screenshot returns bytes and cannot write to an arbitrary path. A workspace
grant restricts iTERMiNAL API targets. Code sent to a terminal or browser runs
with that terminal or browser's usual permissions.

Settings shows active connections and the last 500 API outcomes for the app
session, searchable by client, command name and decision. Emergency Stop
persists across launches, closes API clients, and pauses automation rules.
Resume restores the configured settings. Work already dispatched to a shell,
browser or remote host may continue.

| Command | Parameters |
| --- | --- |
| `help`, `ping`, `app.info` | — |
| `workspace.list`, `workspace.create` | `name` |
| `tab.list`, `tab.create`, `tab.select`, `tab.close` | `id`, `workspace`, `directory`, `connection` (a saved connection, by name or id, for a tab that opens on that host) |
| `pane.list`, `pane.split`, `pane.close` | `direction` (`horizontal` or `vertical`), `kind` (`terminal`, `browser`, `files`, `http`), `connection` |
| `terminal.send`, `terminal.capture` | `text`, `newline`, `session` |
| `browser.open` / `newTab` / `navigate` / `eval` / `click` / `fill` / `text` / `html` / `wait` / `screenshot` | `url`, `selector`, `value`, `script`, `timeout`, `path`, `pane` (a browser pane's id, or `panel` for the active tab in the Browser panel; left out, the browser in the selected tab, else the panel's), `direction` (for `browser.open`) |
| `files.list` | `path`, `connection`, `hidden` |
| `connection.list` | — |
| `host.exec` | `host`, and `command` (a line, used as written) or `argv` (a list of words, each quoted for the host), `timeout` — see [Running a command on a host](#running-a-command-on-a-host) |
| `terminal.reconnect` | `session` |
| `subscribe` / `unsubscribe` | `events` |
| `automation.list`, `automation.setEnabled` | `id`, `enabled` — rules are listed and switched on or off; they are not created over the API |
| `data.open` | `text` or `path`, `format` (`json`, `jsonLines`, `yaml`, `toml`), `title` — opens it in the Data panel |

The wire protocol is newline-delimited JSON over a Unix socket, so any language
can speak it:

```jsonc
// request
{"id":"1","token":"…","command":"terminal.send","params":{"text":"ls\n"}}
// response
{"id":"1","ok":true,"result":{"session":"…"}}
```

A request is one line of at most 1 MiB (1,048,576 bytes, the newline not
counted). A longer one is answered with an error and the connection is closed.
At most 32 connections can be open at once, subscriptions included; one more is
answered with an error and closed.

A request waits up to 150 seconds for its reply. That is longer than any command
can be asked to take — `host.exec` and `browser.wait` are both held to 120 — so
one given all of its time still reports how it ended, rather than `Command timed
out.` from the socket.

### Running a command on a host

`iterminalctl exec web1 uptime` (or the `host.exec` command) runs one command
on a saved host and brings back its output and exit status, with no terminal tab
involved. It reaches further than anything else the API does, so it is held back
in every way there is:

- **A host must be ticked.** *Allow scripted commands*, per host, in Settings →
  Connections. It is off for every host, including every host you already have,
  and an imported snapshot cannot turn it on: importing switches it off for all of
  them. The API itself is off until you enable it, and needs its token.
- **It never asks for anything.** It runs `ssh` the way the port scan does, with
  no keyboard and `BatchMode`, so it cannot prompt and never sees a password. A
  host whose key is not yet trusted fails rather than being trusted by a script.
  It signs in with a key or your agent, or rides the connection a terminal tab to
  the same host has left open — which is how a host that wants a password can be
  used: sign in in a tab and leave it.
- **No agent forwarding, no port forwards, no terminal, nothing on its standard
  input.** Only ssh hosts, with their jump hosts; mosh and custom-command hosts
  are refused.
- **Bounded.** At most 3 at once; 30 seconds unless `timeout=` asks for more, and
  never more than 120; 200,000 characters of each of the output and the error
  output are sent back, with a flag saying when that cut anything.
- **Logged locally.** Settings → Security records the client label, time,
  API command name and result category in the bounded, in-memory activity list.

With one word after the host, `iterminalctl exec web1 "df -h | head -5"` runs it
as a line, pipeline and all. With several, `iterminalctl exec web1 ls "my folder"`
treats them as the words of one command and quotes each, so nothing in one is
expanded by the host's shell. Output goes to standard output and standard error as
the command wrote it, and the exit status is the command's — 124 if it timed out
and 125 if it could not be run at all (the reason is on standard error). An exit
status of 255 from the command itself cannot be told from ssh's own failure,
which is how ssh is.

Grant `host.exec` explicitly and select all workspaces. The person using the
app must also authorize the individual host in Settings → Connections.

### Event stream

A grant with `subscribe` can receive events for its scope. Workspace grants
see events whose workspace ownership can be established. Global events and
resources outside the workspace are omitted. Use `unsubscribe` if the grant
includes that command. Closing the API, revoking the grant, or reaching its
expiry closes that stream. Rotating the shared token closes shared-token
streams.

```sh
iterminalctl --client CLIENT_UUID subscribe
iterminalctl --client CLIENT_UUID subscribe events=session.exited,tab.created
```

```jsonc
{"event":"session.exited","data":{"session":"…","exitCode":0,"remote":true}}
```

| Event | Fires when |
| --- | --- |
| `session.started` / `session.exited` | a session launches or its process ends; `exitCode` is the code a shell's `$?` would show (`128 + signal` for a process a signal ended, `-1` if unknown) |
| `session.directory` / `session.title` | the shell reports a new cwd or title |
| `session.activity` | a session repaints (debounced to 4/sec) |
| `session.attention` | bell / OSC 9 / 777 from a pane (debounced ~1s; separate from activity) |
| `session.command.finished` | a command ended in a tab with shell integration — `exitCode` and `seconds`, never the command |
| `automation.fired` | an Automations rule did something — `rule`, `name`, `action`, and `session` when it was about a terminal |
| `session.link` | the user clicks a link in a terminal |
| `tab.created` / `tab.closed` / `tab.selected` | tab lifecycle |
| `workspace.created`, `pane.split`, `pane.closed` | layout changes |
| `browser.navigated` | a browser pane finishes loading |
| `browser.tab.created` / `browser.tab.closed` | browser panel tab lifecycle |
| `dock.session.created` / `dock.session.closed` | terminal dock lifecycle (`connection` set on a remote tab) |
| `composer.session.created` | the composer started a shell of its own |
| `dock.session.moved` | a running shell was moved from a pane into the dock |
| `tool.started` / `tool.stopped` | a bundled tool's panel starts its program, or the panel leaves the layout and the program is ended — `tool` (`btop` or `superfile`), and `session` when it starts. Hiding the panel region leaves the tool running and sends neither |
| `http.sent` | a Web Studio pane's request finished — status on success, error on failure. The shared Web Studio panel's requests go to the Space that was selected when it sent |
| `host.exec` | a scripted command on a host finished — `host`, and `exit` if it ran (never the command) |
| `remote.service.opened` | a VNC or RDP service was opened: the built-in viewer started connecting (`viewer` is `built-in`), or its URL was handed to the app registered for it — `kind` and `host`. Handed to another app through a tunnel, `host` is `localhost`. Not sent for SSH, SFTP or web services |

From an unfocused pane (or while the app is in the background), try:

```sh
printf '\a'                                          # bell
printf '\033]9;build done\007'                      # OSC 9
printf '\033]777;notify;title;body\007'             # OSC 777
```

With **Settings → Terminal → Notifications** set to in-app (default), the
sidebar shows a blue attention mark. System banners require the in-app +
system mode.

## Remote sessions and files

Add hosts in **Settings → Connections**, then open one from the sidebar's
**Connect** row, the terminal dock's `+` menu, or the palette. Transport can be
`ssh`, `mosh`, or a custom command (which is how Tailscale SSH or Eternal
Terminal fit — `%h`, `%p`, `%u`, `%d` expand to host, port, user, and
user@host). The same hosts appear in the Files panel's source menu for SFTP.

Both features run the system's own clients, reusing your `~/.ssh/config`,
`known_hosts`, agent, and keys — this app never stores, prompts for, or
transmits an SSH password. A terminal session has a real TTY, so `ssh` can ask
you for a password or 2FA code itself; the file browser runs `sftp`
non-interactively, so it signs in **with a key, or through a terminal tab you
have signed in to** ([below](#a-host-that-wants-a-password)).

### Jump hosts and the SSH agent

A saved `ssh` host has two more settings in **Settings → Connections**.

**Jump host(s)** is a chain of hosts to go through on the way — a bastion, or
several in a row — written the way `ssh -J` takes them: `[user@]host[:port]`,
separated by commas, at most five, in the order they are used. The terminal tab
and the file browser both use it (as `-o ProxyJump=…` for `ssh`, `sftp` and
`ssh-copy-id`), so a host that is only reachable through a bastion browses like
any other. What is written is checked before it goes anywhere near a command
line, and what does not pass is refused rather than trimmed into something that
does: the editor says what is wrong in place, and a connection with a bad list
does not connect at all, because one meant to go through a bastion must never
quietly go direct. Only `ssh` uses jump hosts: `mosh` talks to the host directly
over UDP, which a host behind a bastion cannot accept, and a custom command is
yours to write. `ssh` checks each hop's host key against your `known_hosts` as it
always does, and a hop you have never connected to can ask whether to trust it —
a question the file browser, with no terminal to ask on, cannot put. If a listing
through a new bastion fails on its host key, connect to it once in a terminal tab
and ask again.

**Forward SSH agent** is the choice of whether a terminal session lets the host
use the keys in your ssh-agent. Forwarding lets a program on the host — and
anyone who can act as you there, such as root — ask the agent on this Mac to
sign in elsewhere for as long as the connection is open. The keys themselves
never leave this Mac either way; the risk is the use of them. So the default
adds nothing, and the four choices are:

| Choice | What happens |
| --- | --- |
| As in `~/.ssh/config` (default) | Nothing is added; your config decides, as it does for `ssh` outside this app |
| Never | `-o ForwardAgent=no`, even where your config says yes |
| Ask each time I connect | A question before each new tab and each reconnect, with **Don't Forward** as the button Return presses; *Forward Agent* adds `-A`, the other adds `ForwardAgent=no` |
| Always | `-A` on every connection |

That is a choice of *when* to forward: never, per connection, or always. A
prompt for each *use* of a key — what some clients offer as per-request
approval — is not built; see [Considered and left out](#considered-and-left-out).
The file browser does not forward the agent: it has no use for it.

### SSH keys

**Settings → Connections → SSH keys** lists the public keys in `~/.ssh` and says
which of them the ssh-agent holds. For each key it shows the type and size, the
SHA256 fingerprint, the comment, whether the agent has it, and whether its
private file is beside it and private enough for ssh to use (ssh refuses a key
that others can read or write). A key's menu copies its public key or its
fingerprint, shows the file in Finder, and offers **Add to Agent…**, and
**Generate New Key…** makes a new one.

What it does and does not do, on purpose:

- **Private keys are never opened.** Keys are listed from their `.pub` files. A
  private file is only `stat`ed — is it there, and with what permissions — and
  never read. The fingerprint comes from the system's own `ssh-keygen -l`, the
  agent's contents from `ssh-add -l`, and neither can ask for a passphrase.
- **No passphrase passes through this app.** *Add to Agent…* types
  `ssh-add --apple-use-keychain ~/.ssh/<key>` into a new terminal tab, and
  *Generate New Key…* types an `ssh-keygen` line, and both stop there, the way
  *Set Up Key Login…* does: Return is yours, and `ssh-add` or `ssh-keygen` asks
  for the passphrase itself, in the tab. A name that is already taken, with or
  without `.pub`, is refused when the line is built, and `ssh-keygen` would ask
  before overwriting in any case. A key whose permissions are too open gets *Make Private Key Private…*, which
  types `chmod 600` the same way.
- **"In agent" means the agent this app was started with.** It asks whatever
  `SSH_AUTH_SOCK` the app inherited, which from the Dock is the system's agent.
  A shell whose `.zshrc` points `SSH_AUTH_SOCK` somewhere else, at 1Password's
  agent say, is talking to a different one. No agent answering is shown as that,
  never as an empty one.
- **Only `.pub` files are listed**, at most 50, and not certificates
  (`-cert.pub`). A key with no `.pub` beside it does not appear. A `.pub` with
  no private file is listed and says so without calling it a fault, because a
  key in a hardware token has none.
- Deleting, renaming and changing a key's passphrase are not done here.

### Screen sharing, and what the network is advertising

**Settings → Connections** has two sections beyond saved SSH hosts.

**On this network** browses Bonjour for `_rfb._tcp` (VNC / Apple Screen
Sharing), `_ssh._tcp`, `_sftp-ssh._tcp` and `_http._tcp`, so a machine already
advertising itself can be reached without typing an address. It browses only:
nothing about this Mac is advertised, and no connection is opened until you
pick a result. A Bonjour listing names a *service*, not a host, so the address
behind it is looked up at the moment you connect rather than while listening.
macOS asks for local network access the first time; declining leaves the list
empty and changes nothing else. Discovery starts when you open that section or
the sidebar's **Connect** menu, so a user who never does is never asked.

**Screen sharing and remote desktop** holds endpoints saved by hand. iTERMiNAL
implements neither VNC nor RDP — it hands the address to whichever app has
registered the scheme (Screen Sharing for `vnc://`, Microsoft Remote Desktop or
similar for `rdp://`), so that client is what authenticates and no password is
stored here. If nothing has registered the scheme, you are told, rather than
the button appearing to do nothing.

SSH, SFTP and web entries open inside the app instead — a terminal tab, the
Files panel, and the browser panel.

A VNC or RDP entry can be set to **Go through** a saved SSH host: the address is
then read as that host sees it, an `ssh` forward carries it to a port on this
Mac's loopback, and the client is pointed there. **Share This Mac's Screen…**
opens System Settings → General → Sharing, where Screen Sharing is switched on;
iTERMiNAL does not change it.

A VNC service can be set to **Open with → Built-in viewer**, which opens the
desktop in a window of this app instead of handing it to Screen Sharing. It is a
small client, on purpose: RFB 3.3 to 3.8, **no authentication or a VNC
password**, raw and copy-rectangle updates, and a desktop that changes size —
each a few lines whose bounds can be read, because every encoding is code that
trusts bytes from a server. Sizes are bounded before anything is allocated and a
rectangle that doesn't lie inside the screen is refused.

- **The password is asked for each time and never kept.** A sheet in the window
  asks; it is used once to answer the server's challenge and dropped. It is not
  saved, logged, or put in the Keychain.
- **Not encrypted, and a weak check.** VNC's password check is DES against a
  challenge anyone watching can read, and the picture crosses the network
  as it is. The window says so; **Go through** a saved SSH host carries it
  through an `ssh` forward, which is the way to use it past a network you trust.
- **macOS Screen Sharing's own sign-in is not supported.** By default a Mac
  offers Apple's authentication, not a password. Turn on *VNC viewers may
  control screen with password* (System Settings → General → Sharing → Screen
  Sharing, ⓘ), or keep the system app for that host. The viewer says this when
  that is all a server offers.
- **Plain updates.** Without compressed encodings the picture is larger on the
  wire than other viewers send, so a local network or a tunnel suits it better
  than a slow link. Clipboard sharing, file transfer, audio and RDP are not
  there; RDP still opens in the system's app.
- Command is the remote machine's Super key and Option its Alt; keys held when
  the window loses focus are released.

### Reconnecting a dropped session

A terminal tab to a saved `ssh` host that loses its connection shows a banner
with **Reconnect**. **Settings → Connections → Reconnect a dropped ssh session
by itself**, off until you turn it on, presses it for you, under rules built so
that a failure is never retried in a loop, an account is not locked out, and
nothing asks for an answer with nobody there:

- **Only a lost connection.** ssh exits with status 255 when the connection goes
  wrong. The remote shell's own exit status, or a signal, is the end of a
  session and is left alone.
- **Only one that had been up for 30 seconds.** A session that drops within
  seconds of starting never worked, and starting it again only fails again; that
  is left to the banner.
- **Not one you ended.** `~.` — which ssh reports as plain "Connection to host
  closed.", where a drop from the other end says "closed by remote host" first —
  closing the tab or the pane, and Stop are yours.
- **Never a refused sign-in or a changed host key.** When a session ends, the
  last lines ssh printed are read with the rules the file browser already uses
  for its own failures. If they say the sign-in was refused, too many keys were
  offered, an identity file cannot be used, or the host key does not match, it
  stops there and says so: trying again is how an account gets locked out.
- **With nobody at the keyboard, nothing to answer.** Each try runs ssh with
  `-o BatchMode=yes -o ConnectTimeout=15`, ahead of everything else on the
  command line — ssh keeps the first value it is given for an option, so a
  `BatchMode=no` in the host's extra arguments cannot undo it. ssh signs in with
  a key or the agent or not at all: it cannot stop at a password or passphrase
  prompt or at "are you sure you want to continue connecting", and a try gives
  up connecting after fifteen seconds. A host that wants a password is left
  to the banner's Reconnect.
- **Limited, and spread out.** Six tries, waiting about 2, 4, 8, 16, 32 and 60
  seconds, each moved by up to a quarter either way so that a dozen tabs to one
  host do not all knock at once. A try that stays up for 30 seconds has worked,
  and its own end is a new drop, counted from one. After the sixth failure it
  gives up and says so in the banner.
- **Not while there is no network.** A try that falls due while this Mac has no
  network is held, not spent: the banner says it is waiting for the network,
  and the try starts 1 to 4 seconds after there is one again. When the network
  comes back, changes (Wi-Fi to Ethernet, say) or the Mac wakes from sleep, a
  try that is waiting is brought forward to then, never pushed later. It is
  still the same try, counted the same way, so an outage longer than the whole
  run of waits no longer uses the tries up. The network is read from this
  Mac's own view of its interfaces; nothing is sent anywhere to find out.
- While it waits, the banner counts down, with **Reconnect Now** (which signs in
  the ordinary way, prompts and all) and **Stop**.
- **Not for** mosh, which roams by itself; a custom command, which is yours; or
  a host set to ask before forwarding the agent, because that question cannot be
  put to an empty chair. Those wait for Reconnect, which asks.

Three things worth knowing. A host that lets a try stay up for 30 seconds and
then drops it is reconnected each time: that is the feature, and Stop ends it.
The decision reads what ssh printed last, so a program
that prints "Permission denied (publickey)." as it dies can stop a reconnect that
would have worked, and Reconnect is then one click away. And a try runs the same
host, user, key and options in the same tab: the screen keeps what was on it, and
whatever was running on the host is gone — which is what `tmux` there is for.

### Terminal type, transport options and port forwards

**Settings → Terminal → Terminal type** chooses the `TERM` that local shells and
remote sessions announce — `xterm-256color` (the default), `xterm-ghostty`,
`xterm`, `xterm-color`, `screen-256color`, `tmux-256color`, `vt220`, `vt100` or
`linux` — and a host can override it under **Settings → Connections**. It is
what programs are *told*, not what the terminal can do: the engine is
xterm-compatible whichever is chosen, and naming a type a machine has no
terminfo entry for makes `less`, `vim` and `tput` complain or fall back. The
settings say whether *this Mac* has the entry; they cannot say it for a remote
host, so for `xterm-ghostty` they print the command that teaches one
(`infocmp -x xterm-ghostty | ssh HOST tic -x -`). Having the entry is not
the same as the terminal doing what it describes: the engine is SwiftTerm, not
Ghostty, and a program that trusts the name to use Ghostty-only features can
print stray characters. `xterm-256color` is the safe choice. `COLORTERM=truecolor` is set
only for types that claim 256 colours or more.

**Connections → Terminal and transport** adds, per ssh host, an address family
(`-4`/`-6`), compression (`-C`), a keep-alive (`ServerAliveInterval`) and **port
forwards** — local (`-L`), remote (`-R`) and SOCKS5 (`-D`) — opened with every
ssh terminal tab on that host. Each option is written only when set, so a host
that sets none leaves `~/.ssh/config` in charge. Forwards listen on the
loopback address only, ports and targets are validated before they reach a
command line, and a rule that isn't valid is left out and reported. **Add This
Mac** saves `127.0.0.1` as a host (it needs Remote Login switched on).
**Quick connect** takes `user@host:port`, a pasted `ssh -p 2222 user@host`, or a
pattern — `web[1-3].example.com`, `r[01-10]`, `db-{a,b}.lan` — and opens a tab
for each (up to 8; more are saved but not opened). **Look up a host** shows what
this Mac's own resolver says about a name or an address; nothing goes to a
lookup service.

**Settings → Connections → Notice a dead connection, and give up on a host that
doesn't answer** (on by default) fills in three things for an ssh terminal tab
where neither `~/.ssh/config` nor the host sets them:

| Option | Value | Why |
| --- | --- | --- |
| `ServerAliveInterval` | 15 | A connection that has died — a change of network, a sleep, a router that forgot it — is noticed in about 45 seconds (three unanswered), instead of the tab sitting on it until TCP gives up |
| `ConnectTimeout` | 10 | A host that doesn't answer is given up on in seconds, not after the system's TCP timeout, which can be over a minute |
| `ConnectionAttempts` | 2 | A second try a second later catches a network that is not quite back after a wake; an automatic reconnect doesn't get one, as it is already one of a counted run |

A value set anywhere is kept. ssh takes an option given on its command line
over the same one in `~/.ssh/config`, so these are never added blindly: before
the tab starts, `ssh -G` — which prints the settings ssh would use and connects
to nothing — is asked with the tab's own arguments, and only an option it
reports at ssh's built-in default is filled in. If it can't say within two
seconds (it runs the config's `Match exec` commands, which can be slow), nothing
is added and ssh runs as before. The two tries at connecting end within 21
seconds, inside the 30 seconds after which a session counts as having been up,
so a host that never answers is never taken for one that worked and dropped.
mosh and custom commands are left alone. It applies to tabs opened from then on.

### Background tunnels

**Settings → Connections → Background tunnels** keeps port forwards — local,
remote or SOCKS5, the same rules a host's tabs can open — running through a
saved host with no terminal tab open. Each is an `ssh -N` of its own: start and
stop it from the list, or mark it to start when iTERMiNAL opens. It signs in
with a key or your agent and never a typed password, so a host that wants one
shows as failed with the reason (**Set Up Key Login** on the host is the fix).
It listens on this Mac's loopback only, fails rather than reusing a port that
is already in use, and ends when you stop it or quit the app; it is not
restarted if the connection drops, and the list says so.

### Network (in Web Studio)

Network is one list of twelve pages in three groups — **Diagnostics** (Host
Lookup, IP Calculator, Port Reference), **Local Network** (Interfaces, Routing
Table, Neighbors, Sockets, Activity Log) and **Infrastructure** (Assets, SSH,
Tunnels, Proxmox) — beside the page on a wide pane, and a **Group › Page** menu
above it on a narrow one (under 520 pt). Opening a page, resizing the pane or
switching away starts nothing: a lookup, a refresh, an SSH test or a tunnel
begins only when you press its own button.

In **Network → Host Lookup**, look up what this Mac's resolver says about
a name or an address: the addresses behind a name, the name behind an address,
and what kind each is (public, private, loopback, link-local, shared
address space). For a *public* address it can also say where it is — but that
sends the address to a third-party service, so it is off until you turn on
**Settings → Web Studio → IP lookup**, and then happens only when you press
the button, which names the service (default `ipwho.is`; any https service
that takes the address in its URL can be put in its place). Only the address
is sent — never the name you typed — and a private, loopback or reserved
address (including an IPv4 address written inside an IPv6 one) is never sent at
all.

For a name, Host Lookup also lists its **DNS records** — A, AAAA, CNAME, NS, MX,
TXT, SOA, SRV, CAA and HTTPS/SVCB, with an HTTPS record's ALPN, port, address
hints and whether it offers Encrypted Client Hello — asked of the same resolver
in the same way. **Check Certificate** makes a TLS handshake with the name, on
443 or a port you give, and shows the chain it presents and what this Mac makes
of it, with no request sent. A certificate the system refuses is shown and the
handshake ends there; nothing is ever accepted that the system would not accept,
so an expired or self-signed certificate can be looked at, never used.

Use **Save DNS Baseline** to compare a lookup with a later one for the same
name. Host Lookup keeps one baseline in memory and shows additions and
removals once both lookups are complete. **View Last HTTP Connection** opens
Requests › Response › Connection, which holds the request's recorded timings
and certificates (it does nothing until a request has been sent). **Open in IP
Calculator**, from a lookup or a connection's address, fills the IPv4 and IPv6
calculator's input and nothing else.

The **Local Network** pages show the current macOS network path and timestamped
snapshots of interfaces, routes, neighbor caches (ARP for IPv4, NDP for IPv6) and
the connections visible to this account. Refresh reads OS state without probing
endpoints or resolving names. The **Activity Log** can retain up to 100
observations in memory for this pane, including macOS path updates and results
from requests you make in Web Studio; **Clear Activity Log** empties it.
Recording is off by default.

**Network Alerts** — macOS banners for network loss and recovery, tunnel
failures and SSH reconnect attempts — is one switch, in **Settings →
Connections**.

### Remote ports

**Settings → Appearance → Status → Show listening ports** (off by default) adds a
second icon beside the globe in the bottom-right corner. It opens its own list
of the TCP ports the focused terminal's machine is listening on — this Mac, or the
saved host the tab is connected to. Each port is listed with what it usually
is (SSH, PostgreSQL, a dev server…), where it is listening and who can reach
it, who owns it and how long it has been running, and how many connections are
open to it and from where; the arrow beside a port opens everything known about
it, and a field the machine did not report is left out. Choosing a port does
what fits it: a web page opens in the browser panel (directly for this Mac,
through an `ssh` forward on a loopback port for a host), ssh opens a terminal
tab, VNC and RDP open the system's client, and anything else — a database, a
cache — is forwarded and its address copied. Nothing is scanned until the list
is open; while it stays open it rescans every five seconds.

The globe, which is always there, opens the **Connect** list. It marks in green the saved hosts and services that
the network is advertising right now, and everything under **On this network**.
Once you have asked it to look for machines, it looks again each time the list
opens.

The scan and the forwards run with no keyboard: they sign in with a key or the
agent, or ride the connection a terminal tab to that host already has open,
and never a typed password (a host that wants one is told to sign in in a tab
first). A new ssh tab keeps its connection open for them to share — see
[A host that wants a password](#a-host-that-wants-a-password). A port that
is only reachable through one address is forwarded to that address, and the
list says which ports are reachable from outside the machine (all interfaces)
and which are not (this machine only). Process names appear only where the
machine's own tools give them — `ss` and `lsof` show other accounts' sockets
without a name — so a blank name never means nothing owns the port. A command
line shown for a port has anything that looks like a password or token hidden.

### Colors, text and effects

**Settings → Terminal** can override the cursor color, the color of the text
under it and the selection color (each off by default, keeping the theme's), turn
off drawing bold text in bright colors, and set the line height from 0.8× to
1.6×. **Edit a theme** duplicates the current theme into an editable copy — its
background, text and all sixteen ANSI colors, with the changes applied as you
make them — and imported Ghostty themes can be edited the same way. **Settings →
Appearance** takes any accent color beside the twelve, and an animation speed from
0.5× to 2×.

What these cannot do is limited by the terminal engine (SwiftTerm), which has no
setting for character width, ligatures, a minimum contrast, an always-hollow
block cursor, or the bold and italic faces. Those would need changes to SwiftTerm, so they are not
offered rather than offered and ignored. The interface's own text sizes are fixed
point sizes throughout the views, so there is no global interface scale.

### Ghostty themes

**Settings → Terminal → Ghostty themes → Import Theme Files…** reads Ghostty
theme files (`palette = N=#rrggbb`, `background`, `foreground`) and adds each to
the theme list. Only those colours are read; fonts, keybinds and anything else
in a file are ignored without being interpreted.

### Proxmox VE

**Settings → Connections → Proxmox** takes an endpoint and an API token id
(`user@realm!tokenid`); the token's secret half goes to the keychain, and the
host record itself carries no secret — the same rule saved SSH hosts follow.

Discovery is API-driven, not a port scan. Proxmox does not leave a VNC port
listening per VM — a console is created on demand by `vncproxy` behind a
one-time ticket — and it never exposes a guest's RDP at all, since that is a
service inside the guest on the guest's own address. A scan would find almost
nothing and miss every VM worth listing, so the app reads `/nodes`, then the
`qemu` and `lxc` guests per node, and asks the guest agent for addresses. No
agent means no address, not a failed refresh.

From the list, a guest's console opens in the app's browser panel (Proxmox
already serves noVNC over its own web UI, so there is no VNC client involved),
and a guest with a reported address can be saved as an SSH host in one click.

**Certificates.** A default Proxmox install serves a self-signed certificate,
and this app's ATS exemption covers web content only — which relaxes transport
*policy*, not certificate *trust* — so neither the API calls nor the console
page would load. Rather than disabling validation or widening the exemption,
which would weaken every connection the app makes, the system's verdict is
tried first and you confirm a SHA-256 fingerprint once; exactly that
certificate is then accepted, for that host and port alone. A host with a real
certificate needs no pin. The pin is honoured by both the API client and the
browser panel, because WKWebView runs its own trust evaluation and never
consults URLSession's delegate.

### When a host can't be reached

The file browser runs `sftp` with no keyboard, so it can fail in ways `sftp`'s
own one-line message does not explain. The commonest is
`Permission denied (publickey,password,keyboard-interactive)`: the server
turned down every key this Mac offered, *and* the file browser has no way to
answer a password prompt, however right the password. The panel used to show
that line, cut short, over an "Empty folder". It now reads what `sftp` said and
shows, in place of the listing:

- the problem in one line, and why it happened;
- what to do, in order, with the commands to copy;
- the buttons that go with it — **Try Again**; **Set Up Key…**, which opens a
  tab on this Mac with the `ssh-copy-id` command typed and *not* run, so you
  press Return and enter the host's password once, in a real terminal;
  **Sign In in a Terminal**, which opens an `ssh` tab the file browser can then
  use; **Forget Old Key…** for a changed host key; and
  **Connection Settings…**;
- the exact words `sftp` used, folded away under **What sftp said**, never
  replaced by the summary.

It tells these apart: a refused sign-in (and which methods the server does
accept), too many keys offered, a changed host key, an identity file that is
missing or readable by others, a refused connection, no answer, no route, a name
that doesn't resolve, a connection closed before sign-in, a host with SFTP off
or a login that prints text, and a folder that is missing or off limits.
Anything else is shown as `sftp` said it, with a Try Again. A failed upload,
download or delete leaves the listing alone and shows a one-line strip with
Details.

**A terminal tab says the same.** When an ssh tab ends because the sign-in was
refused, too many keys were offered, an identity file can't be used or the host
key has changed, its banner names that, in a sentence written for a terminal
(which, unlike the file browser, can ask for a password), with the buttons that
fix it — **Set Up Key…**, **Forget Old Key…**, **Connection Settings…**, or
**Local Network Settings…** for a host on this network — next to Reconnect. A
connection that couldn't be made at all (refused, no answer, no route, a name
that doesn't resolve, closed before signing in) is named only when the session
never got going: after one that worked, the same words mean a dropped
connection, and the banner says that. "Host key verification failed." on its
own is not called a changed key in a tab: it is also what ssh says when you
answer no to a host it has never seen. Each command is typed into a new tab and
left for Return; nothing runs by itself.

**Settings → Connections → Test File Access** signs in the way the file browser
does and shows the same words, so a host can be checked with its settings in
front of you. When a key is named for a host, `ssh` is told to offer only that
one (`IdentitiesOnly=yes`), so a server that allows few attempts doesn't hang
up before reaching it.

### A host that wants a password

The file browser has no keyboard, and iTERMiNAL never handles a password, so it
can't sign in to a host that takes only a password — or a code from a phone — by
itself. It doesn't have to. Sign in to the host in a terminal tab — enter the
password to `ssh`, in a real terminal, as for any session — and the file browser
fills in on its own a couple of seconds later. Any ssh tab to the host will do,
including one you opened earlier: **Settings → Connections → Authentication →
Share each ssh tab's sign-in with the file browser** (on by default, for tabs
opened from now on) starts every ssh tab with `ControlMaster=yes`, so it keeps
its connection open for others, and the file browser's `sftp` joins it
(`ControlMaster=no`) instead of signing in again. **Sign In in a Terminal** on
the message still opens such a tab for you. A small link icon in the file
browser's toolbar says it is using one. While the message is up, the file
browser checks only for that open connection, on this Mac — it sends nothing to
the host, so waiting cannot add failed sign-ins to its log.

To stop needing a tab at all, **Set Up Key Login…** (on the message, as **Set Up
Key…**, and under the host in Settings → Connections) types one command into a
tab: it makes an `ed25519` key if there is none (`ssh-keygen` asks whether to
give it a passphrase), then installs it with `ssh-copy-id`, which asks for the
host's password once. Nothing runs until you press Return, and the password goes
to `ssh`, never to iTERMiNAL. **Try Again** afterwards.

- **The connection is the tab's.** Closing the tab, or `exit`, ends it, and the
  file browser is back to the message until you sign in again. Turn sharing off
  and only **Sign In in a Terminal** (or Remote Ports, if on) shares one. Nothing is left
  running behind it — there is no `ControlPersist`.
- **The socket is yours alone.** It lives in a folder of its own in your
  temporary folder, named for the host, port and user, so a connection is only
  ever shared with its own destination. It is used only if that folder is a real
  folder (not a link) owned by you and closed to everyone else, and only if the
  socket in it is one you made: a socket anyone else could have put there would
  be handed every file that went through it. A socket left behind by an `ssh`
  that was killed is cleared away before a new sign-in listens.
- **It works whatever the saved transport is**: the tab it opens is `ssh`. When
  the transport is `ssh`, the connection's extra arguments go along (so
  `-J bastion` carries the file browser through the jump host too), and a
  `ControlPath` you gave there stays yours — which leaves the file browser no
  socket of the app's to join.
- **A key is still better** where you can have one: nothing needs to stay open.

## Security model

- **The scripting API is opt-in.** The app checks each command against the
  authenticated credential and its workspace scope. Sending terminal input,
  browser control, and scripted commands on individual hosts have additional
  settings.
- **The socket is user-only.** It is mode 0600 inside a mode 0700 directory.
  The app generates 256-bit credentials with the system random generator,
  checks them using constant-time comparison, and stores them in Keychain.
  An optional mode 0600 shared token file is available for older clients.
  Enable it only if programs running as your macOS user may read the token.
- **Credentials stay out of preferences and exports.** Preferences record the
  client label, commands, workspace and expiry. The activity log records
  decisions without request parameters, responses or credential values.
- **Secure Keyboard Entry is there, and off.** Settings → Security, or Terminal
  → Secure Keyboard Entry, turns on macOS's secure input, which keeps other apps
  from reading what you type here. It is held only while iTERMiNAL is the active
  app and is released when you switch away or quit; while it is on, tools that
  watch the keyboard, such as text expanders, cannot see keystrokes made here.
- **Home's weather asks nothing until you give it a city.** With no city typed,
  the feature makes no request at all. With one, it asks
  [Open-Meteo](https://open-meteo.com) (no account or key) over https: the
  city's name to find it (again only when the city changes), then its
  coordinates for the weather, about every fifteen minutes while Home is up. The
  city is saved in settings; the reading is kept in memory only. Open-Meteo,
  like any site, sees this Mac's address when it is asked. To turn it off, choose
  the pencil on the Home card, then **Remove weather from Home**.
- **The assistant sends only what you switch on.** Working directory, git
  branch and workspace name travel by default; the visible terminal screen
  does not, and has to be turned on in Settings → AI — except that Explain /
  Fix it, which you ask for each time, ask first when it is off. Terminal text
  is sent with control sequences stripped and values that look like API keys,
  tokens, passwords, private keys and URL credentials masked. That is best
  effort, not a promise: a secret in a form it does not recognise still goes,
  which is why sending the screen stays off until you say otherwise.
- **App Transport Security stays on**, with two narrow exemptions: web-view
  content, so the browser pane can preview a plain-http dev server, and local
  networking, so the assistant and Web Studio can reach a server on
  loopback. Anything routable still has to be HTTPS — Web Studio refuses
  a plain `http://` request to any other host outright, rather than letting it
  fail as a confusing network error.
- **Downloads wait for a yes, and a page can't aim them at your network.**
  Extract fetches only the files you tick, after a sheet that shows the sites
  and the folder. A page from the internet can't make the app request this Mac
  or the network it is on — a redirect included — and requests carry no cookies
  or credentials. Files are never overwritten and are marked as downloaded from
  the web. See [Extract](#extract) for the rules and their one stated gap.
- **The rest of Extract asks first, too.** Image previews are off until you turn
  them on, and go by the same rules as downloads. A crawl stays on the one site,
  reads `robots.txt` before anything else and obeys it (a redirect into a page it
  rules out is not followed either), goes one page at a time, and starts only
  after a sheet that says so. **AI Extraction…** sends a page's text to your assistant only
  after a sheet that names the destination and can show every character, with
  anything that looks like a key or a password masked first (best effort, not a
  promise); what comes back is shown as text and never run, opened or fetched.
- **What reaches a command line is checked first, and refused rather than
  repaired.** Jump hosts must be `[user@]host[:port]`, in the characters `ssh`
  accepts — no quotes, `%` tokens, whitespace or URLs — and a connection whose
  list fails does not connect at all, instead of connecting directly. A saved
  host whose address or user name begins with a dash does not connect either:
  `ssh`, `sftp` and `mosh` would read it as an option, and `-oProxyCommand=…`
  runs a command on this Mac. The line
  *Edit in Terminal* types names the editor by an absolute path and quotes the
  file's, and a file name with a control character in it is refused (a newline
  would end the line early and run what follows). An imported font must have one
  of four extensions and be under 50 MB, is kept under a name that cannot leave
  the app's folder, and is read by macOS's own font parser — the one place an
  untrusted font could do harm — only because you chose it. A link in the
  right-click menu is shown as it will really be opened, with control and
  invisible characters replaced by a dot, and only `http` and `https` addresses
  can be opened from it.
- **The port scan and forwards never take a password and never leave the
  loopback.** They run `ssh` with `BatchMode=yes`, so a host that wants a
  password fails with advice to sign in in a terminal tab (whose connection they
  then share) instead of prompting. A forward listens on `127.0.0.1` on a port
  the system chose, its target is checked against a plain host-name alphabet
  before it reaches a command line, and the app adds no host-key option of its
  own, so a host `ssh` doesn't already trust fails rather than being trusted by
  a background call (unless your `~/.ssh/config` says otherwise). Imported Ghostty themes are read as colour numbers
  only, from a file capped at 64 KB.
- **This app never forwards the ssh-agent on its own.** The default adds
  nothing, leaving it to your `~/.ssh/config`; forwarding happens only where
  you chose *Always* or answered *Forward Agent*, and *Ask each time I connect*
  answers *no* to Return. See
  [Jump hosts and the SSH agent](#jump-hosts-and-the-ssh-agent).
- **Certificate validation is never disabled.** A self-signed Proxmox host is
  reached by pinning the one certificate you confirmed by fingerprint, for that
  host and port alone — the system's own verdict is tried first, so pinning can
  only ever *add* an accepted certificate, never subtract a check.
- **No sandbox, but Hardened Runtime is on.** A terminal exists to launch your
  programs, and sandboxed children inherit the sandbox — a sandboxed build
  could not read `~/.ssh`, Homebrew tools, or repos outside its container. No
  general-purpose terminal ships sandboxed. Hardened Runtime is the part
  notarization actually requires, and it doesn't restrict spawned processes.

## Keyboard shortcuts

**Help → Keyboard Shortcuts** (⌘/) lists every shortcut in a window you can
search. Use **Settings → Shortcuts** to change app menu bindings or restore
their defaults. The table shows the default menu bindings.

| Action | Keys |
| --- | --- |
| Command palette | ⌘K |
| Keyboard shortcuts | ⌘/ |
| Keys for the program in front (quick reference) | ⌥⌘/ |
| New terminal tab | ⌘T |
| New workspace | ⇧⌘N |
| Split right / down | ⌘D / ⇧⌘D |
| Split with browser | ⇧⌘B |
| Close pane / tab | ⇧⌘W / ⌃⌘W |
| Terminal dock | ⌘J |
| Show / hide sidebar | ⌃⌘S |
| Browser / Files / Notes panel | ⌥⌘B / ⌥⌘F / ⌥⌘N |
| Web Studio panel | ⌥⌘R |
| #HEX panel | ⌥⌘Y |
| Bytes panel | ⌥⌘K |
| superfile / btop | ⌥⌘S / ⌥⌘P |
| superfile / btop in full view | ⌥⇧⌘S / ⌥⇧⌘P |
| Bigger / smaller text, actual size | ⌘+ / ⌘- / ⌘0 |
| Focus composer | ⇧⌘R |
| Minimise / expand composer | ⇧⌘M |
| Explain the last output / suggest a fix | ⌥⌘E / ⌥⌘X |
| Task manager | ⌥⌘T |
| Send the request (Web Studio) | ⌘↩ |
| Settings | ⌘, |

The composer and the site explorer's prompt have keys of their own — ↑ ↓ for
earlier commands, ⇥ to complete, ⌃R to search history — described under
Features and listed in the window above.

The same window lists btop's and superfile's own keys, under **Inside btop** and
**Inside superfile**: btop 1.4.8's help and superfile 1.6.1's default hotkeys,
the versions the app bundles, with superfile's own descriptions. They work while
that tool's panel is in front; the app's ⌘ shortcuts still work there too.
btop's keys are built in. superfile's can be changed in a `hotkeys.toml` of your
own, which the list does not read. Some actions (Split with Files, Split
with Web Studio) have no shortcut; the command palette finds every action.

After the app's own keys come those of programs you run in a terminal — Vim,
Helix, nano, Emacs, micro, less, man, tmux, screen, top, htop, the Python, Node
and Ruby prompts, psql, mysql, sqlite3, fzf, lazygit, `git add -p`, ssh's escape
keys and the shell's line editing — each from its own documentation, for its
default keys. The quick reference line above the status bar shows the section
for the program in front of the focused terminal, and types a key when you click
it; ⌥⌘/ opens that program's full list.

## Architecture

```
Sources/
├── iTERMiNAL/
│   ├── App/         entry point, window scene, menu commands; ScreenshotMode takes the
│   │                README pictures (compiled in only by the Screenshots workflow);
│   │                folders opened from Finder, the Dock and the Services menu
│   ├── Chrome/      window frame (top bar, icon rail), workspaces panel,
│   │                composer, command palette, themes
│   ├── Terminal/    TerminalEngine protocol + SwiftTerm implementation,
│   │                TerminalSession (PTY lifecycle, cwd/title/git metadata),
│   │                the right-click menu and the colored-output environment,
│   │                imported fonts, the bundled tools'
│   │                PATH and the editor command line — Foundation-only where
│   │                it can be
│   ├── Input/       the composer's input: shell tokenizer, completion, history
│   │                search, suggestions — Foundation-only where it can be
│   ├── Workspace/   Workspace → Tab → PaneNode split tree, persistence, the
│   │                order a dragged tab lands in, and the arrangement of the
│   │                right-hand panels (DockLayout, DockGeometry — Foundation
│   │                only — and the views that draw it and take a drag)
│   ├── Panels/      scriptable browser pane, file pane, notes, Web Studio pane
│   │                with the site explorer and the Extract tab (previews, crawler,
│   │                assistant), the #HEX panel and its hex grid, and the
│   │                Environment, Data and Containers panels' views
│   ├── Automations/ the Automations panel's rules (trigger → action), the
│   │                matching that decides whether one fires, and the engine that
│   │                watches terminals and acts
│   ├── Data/        the Data panel's documents: JSON, JSON Lines, YAML and TOML
│   │                read into one tree that remembers where each part came from,
│   │                and written back out as JSON, YAML or TOML —
│   │                Foundation-only
│   ├── ByteTools/   the Bytes panel's engines: every format as bytes, big numbers, bit
│   │                patterns, IEEE 754, varints, URLs, Punycode, ASN.1, the hashes, dates, UUIDs,
│   │                the C++ and Rust demangler, file modes
│   │                and tokens, and the registry that lets one tool hand bytes to another —
│   │                Foundation-only, checked against published test vectors
│   ├── Bytes/       the #HEX panel's reading and layout: byte sources over a
│   │                file, rows and columns, what a selection reads as, go-to,
│   │                search, the copy formats, editing and its safe save; Structure/ holds the parsers (PNG, JPEG, GIF, BMP,
│   │                ICO, WebP, TIFF, MP4 and the images in its boxes, JPEG XL,
│   │                PDF, ZIP and the deflate decoder its checks use, compound files and Word, CSV, text,
│   │                ELF, Mach-O, PE, Java class, gzip, tar, RIFF, MP3, FLAC, binary plist, .DS_Store,
│   │                pcap, pcapng, the packet dissector), the PDF stream filters and
│   │                findings, the finder for files inside files, and what they make; Map/ holds the
│   │                entropy, the byte map and the Hilbert curve — Foundation-only
│   ├── HTTP/        request/response types, formatting, the site-explorer and
│   │                Extract parsers (HTML, CSS, XPath, JSONPath, CSV, XML),
│   │                robots rules, crawl frontier — Foundation-only
│   ├── Files/       FileSystemProvider protocol, local + SFTP providers, the
│   │                shared-sign-in control socket, jump hosts and agent
│   │                forwarding (what a saved host adds to an ssh command line)
│   ├── Remote/      Proxmox VE client, Bonjour discovery, remote services
│   ├── CommandCenter/  Command Studio: the hand-written pages and their parser,
│   │                search by letters and by meaning, the
│   │                optional assistant question, the reader of the manual
│   │                pages on this Mac — Foundation-only apart from the page
│   │                and its store
│   ├── API/         Unix-socket server, message envelope, command router
│   ├── Security/    keychain wrapper
│   ├── Backup/      workspace snapshot archive, export/import
│   ├── Settings/    preferences store + settings window
│   └── AI/          AssistantService + OpenAI-compatible client
└── iterminalctl/    command-line client, bundled into the app
```

The terminal backend sits behind `TerminalEngine`
(`Sources/iTERMiNAL/Terminal/TerminalEngine.swift`) and the file backend behind
`FileSystemProvider` (`Sources/iTERMiNAL/Files/FileSystemProvider.swift`), so
either can be swapped (libghostty, an in-process SSH stack) without touching
the UI.

## AI assistant (`@ai`)

Configure a provider in **Settings → AI**, then type `@ai …` in the composer.
Replies appear in a banner above the input — suggested commands are never
executed automatically.

### Explain and Fix it

After a command you ran **from the composer** prints something that reads like
an error — "command not found", "permission denied", "no such file or
directory", a Python traceback, `fatal:`, `npm ERR!`, a failed `make` or build —
a slim row appears: **That looked like an error · Explain · Fix it**. It is a
guess from the words on screen, made on this Mac, and says only that it
*looked* like one: real exit codes would need the shell's help, and a command
that merely printed "permission denied" while searching has not failed.
Turn the offers off in Settings → AI.

The same two actions work any time, for any terminal, without any detection:
**Explain last output** (⌥⌘E) and **Suggest a fix** (⌥⌘X) in the Terminal menu
and the composer's **+** menu (while the composer is a terminal, not a chat).

- **Explain what I typed.** The composer's **+** menu also has **Explain what I
  typed**, for a command in the input that you have not run: it asks what the
  command would do, part by part, and whether anything in it is destructive. It
  sends only the command (values that look like secrets masked) and, if the
  switches in Settings → AI allow, the folder, branch and workspace name — no
  terminal output. It **always asks first**, even with "Include recent terminal
  output" on, since typed text is not output; the command is not run.
- **What is sent.** From the offer: the command and only the new text that
  appeared after it was sent. From the menu: what is on screen, and the command
  last sent to that terminal from the composer if it is still there. Either way, control sequences are stripped, values that look like
  secrets are masked, and it is cut to the last 6,000 characters starting on a
  whole line.
- **Asking first.** If "Include recent terminal output" is off, you are asked
  each time, told where it would go (the host's name, or "stays on this Mac"
  for a loopback model), and can read exactly what would be sent. Pressing
  Send does not turn the setting on.
- **Nothing runs.** A fenced command in a reply gets **Insert**, which puts it
  in the input to review — one undo step, nothing sent until you press Return —
  and **Copy**. Code in other languages gets Copy only. Every code block also has
  **Save…**: a save panel asks where, the file is plain text with a newline at
  the end and a name from the block's language (`script.sh`, `script.py`…), and
  it is **not made executable** — that, and reading it first, are yours. A command that deletes
  recursively, uses `sudo`, pipes a download into a shell, overwrites a file,
  force-pushes, or similar carries a short plain warning. No warning does not
  mean safe; it only reads for a few well-known dangers.
- **Command Studio's Ask AI.** In Reference, **Ask AI** uses the same
  endpoint, and only when you press it. A sheet names the host ("stays on this
  Mac" for a loopback model) and can show every character first. It sends what you
  typed in the search field — keys and passwords masked, cut at 300 characters —
  and the 40 commands the page's own search found closest, one line each, cut at
  160 characters a field. Nothing from your terminal is in it. The assistant is
  asked to answer with the numbers of the commands that fit, and the page shows
  those lines as they are in Command Studio: a number that is not on the list is
  dropped, and nothing in the answer is run. If none fit, one button puts your
  question in the composer as an `@ai` request, which sends nothing until you
  press Return.

### OpenAI

1. Preset **OpenAI** (base URL `https://api.openai.com/v1`).
2. Pick a model (default `gpt-4o-mini`).
3. Paste an API key and click **Save Key** (stored in the keychain as
   `assistant.apiKey`, never in preferences or export snapshots).

### Claude (Anthropic)

1. Preset **Claude (Anthropic)** (base URL `https://api.anthropic.com/v1`).
2. Pick a model (default `claude-haiku-5-5`). Choosing the preset swaps in this
   default only when the field still holds another provider's stock model; a
   name you typed is kept.
3. Create an API key in the [Claude Console](https://platform.claude.com/settings/keys),
   paste it, and click **Save Key**. It is kept in the keychain as
   `assistant.apiKey.anthropic`, separate from the item above, so a key saved
   for another provider is never sent to Anthropic when you switch presets, and
   a Claude key is never sent anywhere else. Switching shows that provider's
   own key status; a half-typed key is dropped.

This is an API key, not a Claude.ai account sign-in: iTERMiNAL does not log in
to a Claude subscription. It talks to Anthropic's OpenAI-compatible endpoint,
which Anthropic describes as meant for testing and comparing models rather than
long-term use. That endpoint refuses a `temperature` below 1 on current models,
so for `api.anthropic.com` the page reader's **AI Extraction…** leaves the field out
instead of sending 0, and no longer asks for repeatable answers there.
A key that is not scoped to a workspace also needs an `anthropic-workspace-id`
header, which iTERMiNAL cannot send; use a key scoped to a workspace.

### Ollama (local)

1. Run Ollama and pull a model, e.g. `ollama pull llama3.2`.
2. In Settings → AI, choose **Ollama (local)** or set the base URL to
   `http://127.0.0.1:11434/v1`.
3. Set the model name to match (e.g. `llama3.2`). No API key is required for
   localhost. Plain HTTP works here only because ATS is given the
   `NSAllowsLocalNetworking` exemption, which covers loopback and local-link
   addresses alone — a LAN hostname over plain HTTP is still refused.

**List Models.** With a loopback base URL (`localhost`, `127.0.0.1` or `::1`),
Settings → AI shows **List Models**, which asks the server what it has
(`{base URL}/models`) and offers the names under **Choose…**, instead of typing
one. It asks the server on this Mac and nothing else: no key is sent, the
address must be plain `http(s)` on a loopback host with no login in it, a
redirect elsewhere is refused, and the reply is read only for names (OpenAI's
`data[].id` and Ollama's `models[].name`), at most 200, none with a control
character. For any other address the button is not there.

### LM Studio and other local servers

**LM Studio** has a preset (base URL `http://127.0.0.1:1234/v1`, the address its
documentation gives for its local server). A local address needs no key from
this app; if your server asks for one, save it under API key. Set the model to
the name the server shows.

There is no llama.cpp preset, on purpose: the default port of its `llama-server`
is 9931 in its current source but its own Docker examples use 8080, so no fixed
address is right for every build. Choose **Custom** and enter the address and
`--port` you started it with, followed by `/v1`. Anything on this Mac's loopback
address is treated as local: no key needed, and the consent sheets say it stays
on this Mac.

## Site explorer

Switch an HTTP pane from **Requests** to **Site Explorer** and it has two pages:
**Console**, described here, and **Crawl**, the pane's one crawl (see
[Crawling](#extract)). The Console is a command
line over one website's published paths. Type an address (`example.com`, or
`http://localhost:3000` for a local server) and press Return — or, from
Request, press the list icon beside Send to map the address in the URL field.
An illustrative session:

```
$ example.com
mapping example.com — reading what the site publishes
robots.txt  200  14 paths, 1 sitemaps
sitemap  /sitemap.xml  1,204 paths
reading the page you entered for links
page  200  37 links added
mapped 1,251 paths — 1,204 from sitemaps, 14 from robots.txt, 37 from links
example.com:/ $ ls -l
--D-  admin/
S---  blog/      312 inside
---L  about
example.com:/ $ cd blog
example.com:/blog $ get 2024/post-1
```

| Command | Does |
|---|---|
| `ls [-l] [path]` | list a directory; `-l` shows where each entry came from — `S` sitemap, `A` robots Allow, `D` robots Disallow, `L` found as a link |
| `cd [path]`, `pwd` | move around (`..`, `/`, `~`, relative and absolute paths) |
| `tree [-L n] [path]`, `find <text>` | the map below a directory; known paths containing some text |
| `get [path]` (or `cat`) | fetch one address and print the response; links in it are added to the map |
| `req [path]` | load an address into the request builder, without sending |
| `open <address>`, `refresh`, `info`, `clear`, `help` | map another site; read the declarations again; what was read and from where |

Tab completes names from the map, ↑ ↓ recall earlier lines, Esc cancels.

While the prompt has the keyboard, the quick reference line above the status bar
lists these commands, with a few words on each — before a site is open, only the
ones that work then (`open`, `clear`, `help`). Click one and it is added to the
line, replacing the first word if one is typed, and the caret stays at the
prompt; Return is still what runs it. Once a command is typed the line shows how
it is written, and offers its flags (`ls -l`, `tree -L`). The program's name at
the end, `explorer`, opens every command, searchable, as it does for a terminal's
program. The line goes back to the terminal's the moment the prompt loses the
keyboard.

**What it reads, and what it never does.** The map is made only of what the
site itself declares or you fetched: its `robots.txt` (every `Allow` and
`Disallow` path, as written), the sitemaps that file names (an index is
followed a few levels, a few at a time), and the page you entered. `ls`,
`cd`, `tree` and `find` read that map and send nothing.

- **No guessing.** It never probes for common directories, never tries a
  wordlist, and does not fall back to `/sitemap.xml` when `robots.txt`
  doesn't declare one. `get` fetches an address you typed, one at a time.
- **One site.** A sitemap or `Sitemap:` line that names another host (or
  another scheme) is reported and not requested, and a redirect off the site
  is shown, not followed — otherwise a site could aim this app at an address
  of its choosing. Different hosts are never merged: `www.example.com` is not
  `example.com`. The one exception is for the address you typed: when the
  site's own redirect says its front door is its `www.` twin (or the reverse),
  both over https on the same port, `open` maps that host and says so —
  `google.com` sends you to `www.google.com`, and that is where the map is.
- **Bounded.** Four sitemaps at a time, at most 40 files, three levels deep,
  25,000 paths per `open`; responses stop at Web Studio's size limit.
  `.gz` sitemaps are not read.
- **Lossy where it says so.** Links come from `href`/`src` in HTML, from
  URL-shaped strings in JSON, and from the addresses written out in a script or a
  stylesheet ([Extract](#extract) says how) — read, never run — and `<base>` is
  ignored. A
  server with directory listings on shows up as ordinary links. Settings →
  Web Studio can switch link-reading off, leaving only what is declared.
- **robots.txt rules are prefixes**, shown as the site wrote them;
  patterns containing `*` or `$` name nothing and are left out.

The map lives in memory for the pane and is not saved with a layout or in a
snapshot. A `get` is recorded in the pane's history and on the `http.sent`
event like any other request; the requests `open` makes on its own are listed
in the transcript instead.

## Extract

The HTTP pane's response area has four tabs: **Body**, the response as it came;
**Headers**, every response header with a search, **Copy** per line and
**Copy All** (sorted by name; a header sent more than once arrives as one line,
its values joined by commas, as macOS hands it over); **Extract**; and
**Connection**. **Inspect Data**, **Save Response…** and **Compare…** sit
beside the tabs whichever one is showing, and none of them sends anything.
**Extract** reads that one response into lists and tables. It works
on what is already in hand: opening the tab requests nothing, and nothing in it
follows a link by itself. What does reach out is something you ask for by name —
**Fetch** on a row, **Download**, **Image Previews**, **Crawl…**, **AI Extraction…** — and each of
them says what it will ask of whom before it does, or, for a preview, is off
until you turn it on.

**For a web page**, a row of chips opens each list — only the ones with
something in them:

| List | Shows |
|---|---|
| Overview | Title, description, site, author, date, language, encoding, canonical address, preview image, the feeds the page declares, and a count of everything below |
| Text | The reading part of the page — `<article>`, else `<main>`, else the biggest block of text — as plain text or Markdown, with Copy and Save… |
| Links | Every link, with its text, whether it is the same site, its `rel`, and how often it appears. Links to a place further down the same page are counted, not listed; so are images written into the markup as `data:` addresses |
| Images | `<img>` (including `srcset` and the lazy-load attributes sites use), `<picture>`, video posters, icons, `og:image` and `twitter:image`, with size and where each came from |
| Video & audio | `<video>`, `<audio>`, `<source>`, caption tracks, `og:video` and `og:audio`, and embedded players. YouTube, Vimeo, Dailymotion, Spotify, SoundCloud and Twitch are named, with their watch page; a player is a page, not a file, so it is listed and not downloadable. A streaming playlist (`.m3u8`) is saved as the playlist, not stitched into a video |
| Files | Links to documents, archives, spreadsheets and the like, by their ending |
| Headings, Tables, Meta, Structured data, Scripts & styles, Forms | The outline; each `<table>` as a table; the `<meta>` and `<link>` tags; JSON-LD and microdata; the scripts and stylesheets the page loads; each form's method, action and fields |

**For data**, a JSON array of objects, a CSV or TSV file, an RSS or Atom feed
and a sitemap each become a table (**Records**), and any other response lists
the addresses found in it. **A script or a stylesheet** — by its type, or by its
`.js`, `.mjs` or `.css` ending when the type says nothing — lists the addresses
written out in it: in a script, string literals that are a web address, a path
from the site's root (`"/api/v1/users"`) or a module path (`"./util.js"`), and a
template literal up to its first `${` when that ends in `/`; comments and regular
expressions are skipped. In a stylesheet, `url(…)` and `@import`, relative to the
stylesheet, `data:` left out. It is read, never run, so an address a script
builds while it runs is missed, and a string that only looks like a path is
listed.

**Query** asks the response a question of your own, in the language a scraper
would use:

- **CSS** — type, `#id`, `.class`, attribute selectors (`[a^=v]`, `[a$=v]`,
  `[a*=v]` and the rest), the four combinators, `:first-child` and its family,
  `:nth-…(An+B)`, `:not()`, `:has()`, `:empty`, and `:contains("text")`; end
  with `::text`, `::html` or `::attr(name)` to say what to take, as in Scrapy.
- **XPath** — the part of XPath 1.0 that scraping uses: paths, `//`, `@attr`,
  `text()`, predicates with `contains`, `starts-with`, `not`, `position()` and
  `last()`. Other axes and unions are not supported.
- **JSONPath** — `$`, members, `[*]`, `..`, slices, several at once, and
  `[?(@.price < 10 && @.stock)]` filters.
- **Regex** — over the response as text; each capture group is a column, and a
  pattern that takes more than three seconds is stopped.

A query that can't be read says where it went wrong. Examples in the menu are
questions about the markup in front of you, not addresses.

**Taking things out.** Every list can be filtered; copied or saved as CSV, TSV,
JSON, a Markdown table or a plain list of addresses (a cell a spreadsheet would
run as a formula — one that starts with `=`, `@`, or a `+`/`-` that isn't a
number — gets a leading apostrophe, since a page can put anything in a link's
text); and each row has a menu: **Copy Address**, **Open in Browser Panel**,
**Load as Request**, **Fetch (GET)**, **Download…**. Load and Fetch are how you
get from one page to the next, one click each. **Save Response…** beside the tabs
saves the response body itself, whole, even when only the start is shown.

**Downloading.** Tick the rows you want (or use *All*) and choose Download. A
sheet shows how many files, the sites they come from, the folder, the size
limit, each file's name and address, and — under *will not be fetched* — every
address the rules below left out and why. Nothing is requested until you press
Download.

- Files go in `~/Downloads/iTERMiNAL/<site>/` unless Settings → Web Studio
  names another folder, each under the name its address gives it (a name with
  no ending gets one from the type the server declared), numbered if that name
  is taken — **nothing is ever overwritten** — and marked as downloaded from
  the web, so macOS asks before it opens anything that could run. The first
  download into Downloads makes macOS ask whether iTERMiNAL may use that
  folder (Desktop and Documents do the same); a folder anywhere else, chosen
  in Settings, never asks.
- Three at a time, up to 500 files per batch, and no file larger than the
  limit in Settings (25 MB, 100 MB, 250 MB or 1 GB; a file is stopped the
  moment it passes it, before the rest arrives). *Stop* ends the batch.
- Requests carry no cookies, no credentials and none of the headers the page
  was fetched with: a file on another site isn't owed the login to this one.
  The `Referer` is what a browser sends — the page's address to the same site,
  only the site's own address to another, nothing from a secure page to an
  insecure one.
- **A page can't aim this app at your network.** Addresses come from the page
  you fetched, so an address on this Mac or a network that isn't the internet —
  loopback, private and link-local ranges, `.local` and one-word names — is
  refused unless the page itself came from there, in whatever spelling:
  `localhost.`, `127.1`, `0x7f000001`, `[0::1]` and `[::ffff:7f00:1]` are all
  this Mac, and an IPv6 address is judged by the address it comes to (an IPv4
  address inside one by that), not by how it begins. Names are judged as
  written, not looked up, so a public name that someone has pointed at a
  private address is not caught. Plain `http://` is used only for this Mac
  itself, as everywhere in Web Studio, and a redirect is judged by the
  same rules as the first address.

**Previews.** The Images list can show a small picture beside each address —
the **Image Previews** button beside the filter, or Settings → Web Studio. They start
off: a picture is a request to the site that hosts it, which you didn't type,
and it is decoded by the system's image code, as Quick Look would. Turned on, a
picture is fetched as you scroll to its row, three at a time, for at most 60
pictures a page, none over 5 MB or 40 megapixels, and not SVG. The rules are
downloads' rules — no cookies or credentials, a `Referer` like a browser's,
nothing aimed at your network, a redirect judged again — and a row that isn't
fetched says why when you point at its frame.

**Crawling.** **Crawl…**, at the top right of the Extract tab for a web page
(or **Crawl from This Page…** in Site Explorer › Crawl),
follows the page's links to the other pages of the same site and gathers what
they hold into lists like the ones above. A sheet comes first, and nothing is requested
until you press Start — and then only from the page the sheet was opened on. If a
new response arrives while the sheet is open, the sheet closes and says so, and
nothing is requested. The sheet shows the site; how many pages (10 to 200, the one in hand
counted); how deep (1 to 4 links from here); how long to wait between requests
(half a second to five); and, if you like, to stay under the page's own folder.

- **robots.txt comes first, and is obeyed.** It is read the way RFC 9309 says: the
  group that names iTERMiNAL, or failing that the one for everyone; the longest
  matching rule wins, and an allow beats a disallow of the same length; `*` and a
  closing `$` work in patterns, and a rule written in UTF-8 (`Disallow: /café/`)
  matches the address spelled with escapes (`/caf%C3%A9/`), as the RFC says. A page
  it asks crawlers to leave alone is listed,
  marked as left alone, and not fetched — and doesn't use up a place in the page
  limit. A `Crawl-delay` longer than your wait is waited out, up to 30 seconds. A
  robots.txt the server can't deliver (a 5xx, or a redirect off the site) stops the
  crawl before it begins; one that isn't there (any 4xx) asks nothing, as the RFC
  says.
- **Only what the pages declare, on one site.** A link is followed only if it is
  an address the page names, with the same scheme, host and port as the page the
  crawl began on — exactly, so `www.` is another site — and inside the folder if
  you chose that. A link to another site is listed and not followed. Nothing is
  guessed, and no common path is tried.
- **One page at a time**, with the wait between, so it never asks more of a site
  than a person clicking quickly would. Nothing in it goes past the ceilings: 200
  pages, 4 deep, half a second apart, and a queue of at most 5,000 addresses.
- **Web pages only.** An address that ends like a picture, an archive, a document
  or a script isn't requested, and any other whose response says it isn't a web
  page is stopped at the headers, before its body is taken. No page is read past
  2 MB. A redirect is followed only to a page the crawl could have asked for
  itself — on the site, inside the folder if you chose that, and not one
  `robots.txt` rules out — and is otherwise noted and not followed.
- **It says who is asking**: `User-Agent: iTERMiNAL/<version>
  (+https://github.com/JUPiTER-JVCK/iTERMiNAL)`. Each request stands alone — no
  cookies, no credentials, nothing carried from one to the next — and the
  headers the page was first fetched with are not sent.
- **What it found** is in **Site Explorer › Crawl**, beside the Console: what the
  crawl is of (its site and start page), how far it has got, and the pages (address, status, title,
  depth, how many links and images, size, and the page that linked to it), and
  the links, images, video and audio, and files found on any of them, each once
  with the first page it was found on, in the same lists as Extract's — so Filter,
  Export and Download work on them, by the crawl's own start page. **Stop** ends it after the request in flight,
  and what was found stays. One crawl per pane: it keeps running, and its results
  stay, whatever you fetch next and wherever in the pane you go, until **New Crawl…**
  (which asks first and says it replaces them) or **Clear**. Closing a split pane, or
  the tab it is in, ends its crawl; hiding the side panel, docking or popping out a pane
  does not, and the side panel keeps its crawl while hidden. It is not saved with a layout or in a snapshot,
  and never restarts by itself.

**Asking the assistant.** **AI Extraction…**, beside Crawl…, has the AI assistant you set up
in Settings → AI read the page's text into rows. Say what you want — "every
product with its price" — and a sheet shows where it would go (the assistant on
this Mac, which stays there, or the named host) and, one click away, every
character of what would be sent. Nothing is sent until you press **Send to**
followed by that destination's name, and pressing it sends straight away.

- **What goes** is the page's reading as Markdown, its address and title, and your
  request, under a system prompt the sheet shows too. Anything that looks like a
  key or a password is masked first — best effort, and nothing else is, so don't
  ask about a private page — the text is cut at 12,000 characters at the end of a
  whole line, and the sheet says how much of the page that is.
- **The model is told the page is data**, not instructions (a page can try to be
  the second), to answer only from the text, not to invent values or addresses,
  and to reply with a JSON array of objects. The request goes with temperature 0.
- **What comes back is only ever shown.** A JSON array of objects — also inside a
  code fence, with words around it, or as an object holding the list — becomes a
  table, its keys in order as columns, at most 500 rows, 20 columns and 300
  characters a cell; anything else is shown as the text it is. Nothing in an
  answer is run, opened or fetched. A cell is an address you can open or fetch
  only if the page itself named that address, so one the model made up is just
  text; nothing in an answer can be downloaded; and an export puts an apostrophe
  before a cell a spreadsheet would run.
- It uses the endpoint, key and context settings of Settings → AI, and an answer
  is of the page it was asked of: fetching another page clears it. It was written
  by a model, so it can be wrong — the list says so above the rows.

**What it never does.** Nothing is fetched except a row you chose to fetch or
download, a preview you turned on, or a crawl you started from its sheet; the
one thing that is sent anywhere else is the page's text to your assistant, after
its own sheet. It doesn't guess at addresses, run a page's scripts (so what
scripts draw isn't there — the Overview says so), or log in. The reading is lossy
where HTML is: a page that puts its content in scripts has little in the
response to read.

Nothing here is saved with a layout or in a snapshot, and the download folder
is a path on this Mac, so it isn't in exported settings either.

## Backup and restore

Workspaces and preferences live on this Mac, under Application Support.
Settings → Backup shows where, and moves them: **Export Workspaces…** writes a
single `.iterminal` JSON snapshot, **Import Workspaces…** reads one back and
replaces the current layout.

A snapshot carries workspaces, tabs, the split layout, saved connections (jump
hosts and the agent-forwarding choice included — read an imported snapshot's
hosts the way you would read an `ssh_config` someone sent you) and non-secret
preferences. It deliberately leaves out secrets — the API token is not in it,
SSH has no passwords to carry — and machine-local paths such as
`composerShell`, so importing on another Mac cannot point the app at a shell
that isn't there. Profiles are left out for the same reason, and a stronger one:
a profile's shell, its variables (`ZDOTDIR`, `BASH_ENV`) and its startup command
can each make a program run when a tab opens, and nothing that arrives by
import should. A tab in a snapshot remembers its profile by id; on a Mac without
that profile it opens as an ordinary tab. Terminal scrollback is excluded too:
transcripts stay in their own 0600 files on this Mac.

Hosts do travel, and a host can be set to run something on this Mac when a
terminal tab connects to it — a custom command, or `ssh`'s extra arguments such
as `-o ProxyCommand=…`. So every host that arrives by import asks before a
terminal tab first connects to it, including the tabs in the imported layout,
which would otherwise dial as soon as they appear. The question shows where it
connects and what it is set to run — the custom command, the extra arguments,
the jump hosts, and forwarding the agent if it always does — and *Don't
Connect* is the default. Connecting once answers it for that host. A tab told
not to connect says why on its banner, and Reconnect there asks again. The file
browser, the port scan and the forwards use none of those settings — they run
`ssh` and `sftp` with arguments of their own — so they do not ask.

If this build cannot read the saved layout — one a newer build wrote, say — it
starts a new one and keeps the old file beside it as
`state.unreadable-<date>.json` instead of saving over it, and leaves transcripts
and HTTP history alone while that copy is there. To use it again, quit and
rename it back to `state.json` in a build that reads it.

There is no background sync and nothing leaves the machine unless you export
it. An earlier version offered iCloud through CloudKit; it needed an Apple
Developer iCloud container to bind, so it was visible in every build and usable
only in a signed one, and it has been removed along with the app's entitlements
file. App Sandbox stays off; Hardened Runtime stays on.

## Bundled tools

Two third-party programs ship inside `iTERMiNAL.app`, in
`Contents/Resources/Tools`, and open from the icons at the top right (three more
tools, for typing rather than opening, are [further down](#command-line-tools)):

| Tool | What it is | Licence | How it gets into the app |
| --- | --- | --- | --- |
| [superfile](https://github.com/yorukot/superfile) (`spf`) | Terminal file manager | MIT | Upstream's macOS release binaries for both chips, checked against pinned SHA-256 hashes that were matched to upstream's own checksums file, merged into one universal binary |
| [btop](https://github.com/aristocratos/btop) | Resource monitor | Apache-2.0 | Built by CI from a pinned commit — upstream publishes no macOS binaries — with Homebrew's GCC 15, once per chip on a native runner |

Selecting an icon starts the tool in the side panel; turning it off, or
closing its panel, ends the process. Putting the whole panel region away
leaves it running. superfile opens in the directory of the terminal you were
using. The composer never types into either of them: with one focused, it
sends commands to the tab behind it instead.

Both need room, and fall back to a "too small" message when squeezed, so the
panel widens to at least 640pt while one is in front — capped so your terminal
keeps its minimum — and returns to your usual width when you switch back to
Browser, Files or Notes.

**They wear the terminal's colours**, and change with it — a new theme in
Settings, or the Mac switching between light and dark:

- superfile is given a theme written in the terminal's ANSI palette, with its
  background and body text left to the terminal, so what it draws *is* the
  terminal's palette and restyles the moment that changes. Code previews are
  the exception: the highlighter needs literal colours, so the preview style
  (matched to the terminal theme by name where one exists) updates the next
  time superfile starts.
- btop only accepts literal colours, so it gets a theme generated from the
  palette — background left to the terminal — and is sent `SIGUSR2`, btop's
  own reload signal, whenever the palette changes.

Their settings live in `~/Library/Application Support/iTERMiNAL/Tools` and are
passed on the command line, so a copy of either tool you installed yourself
keeps its own configuration. The one file written elsewhere is superfile's
`iterminal.toml`, in superfile's theme folder, since that is the only place it
reads themes from. The bundled superfile also doesn't check GitHub for updates:
its version moves with this repository.

**Icons render with any font.** superfile draws file and folder icons from
[Nerd Font](https://www.nerdfonts.com) code points, which no macOS font has, so
they showed as boxes. The app bundles *Symbols Nerd Font Mono* (MIT; the icon
sets' own credits ship beside it) and puts it behind the terminal font as a
fallback, the way Ghostty and WezTerm do. It is used only for characters your
font has no glyph for, in every terminal — prompts like Starship benefit too —
and is registered for this app alone: nothing is installed on your Mac. CI
checks, on a real Mac, that the icons resolve to it, bold included.

The default font needed one more step. macOS hands the system SF Mono out as a
UI font, and a UI font's fallback always ends in a box-drawing font before any
fallback the app adds. So by default the terminal draws with SF Mono from the
complete family macOS ships inside Terminal.app, read in place — the same
typeface, as Terminal.app draws it. Measured in CI at 13 pt: identical width,
lines 0.2 pt taller (both round to the same row), and bold is SF Mono Bold
rather than Semibold. If that family is ever missing, or would not keep a real
bold and italic, the system font is used as before. Any other font you pick is
used as is.

**What makes bundling safe.** btop links GCC's runtime statically —
`STATIC=true`, plus `CXX_IS_CLANG=false` to get past a bug in btop's Makefile
that otherwise makes that setting a no-op on macOS — and CI refuses any build
that links a library outside `/usr/lib` and `/System/Library`: a binary that
loads Homebrew's `libstdc++` would run in CI and on no one else's Mac. CI then checks
both tools *in the finished bundle*: present, executable, both architectures,
system-only linkage, and that they actually run.

**Versions** live in `scripts/tools.env` and move only by a PR that edits it;
nothing updates itself or is downloaded at runtime. Settings → Advanced lists
the bundled versions and opens each licence. The tools take the download from
about 5 MB to about 35 MB; btop accounts for about 3 MB of that, superfile the
rest. The symbols font adds about 1.7 MB more.

**Deliberately not done:** btop's README recommends setting it suid-root so it
can show every user's processes. It does not run that way here — a suid-root
binary inside an app bundle is a privilege-escalation risk — so btop shows
full detail for your own processes and less for others'.

A local Xcode build works without the tools and the font, and says so in their
panels and in Settings. To include them, on a Mac:

```sh
scripts/fetch-superfile.sh                 # needs curl, lipo, codesign
brew install gcc@15 make && scripts/build-btop.sh Vendor/Tools   # this Mac's arch only
scripts/fetch-symbols-font.sh              # needs curl; runs anywhere
scripts/fetch-cli-tools.sh                 # rg, bat, imgcat; needs curl, lipo, codesign
# The versions Settings → Advanced shows, written the way CI writes them; without
# this file the tools work and Settings says "version unknown".
( . scripts/tools.env && printf '{"btop":"%s","superfile":"%s","ripgrep":"%s","bat":"%s"}\n' \
    "$BTOP_VERSION" "$SUPERFILE_VERSION" "$RIPGREP_VERSION" "$BAT_VERSION" > Vendor/Tools/manifest.json )
```

### Command-line tools

Three more programs ship in the app, for typing rather than for opening from an
icon. They are in `Contents/Resources/Tools/bin`, and that folder is added to the
**end** of the `PATH` of every local terminal — tabs, the dock and the composer's
shell; a remote session has its own machine — so a `rg` or a `bat` you installed
yourself, Homebrew's say, is found first, and the bundled one is what you have
when there is nothing else.

| Command | What it is | Licence | Version | How it gets into the app |
| --- | --- | --- | --- | --- |
| `rg` | [ripgrep](https://github.com/BurntSushi/ripgrep): recursive regular-expression search | MIT or Unlicense | 16.0.0 | Upstream's macOS release binaries for both chips, checked against pinned SHA-256 hashes that were matched to upstream's own `.sha256` files, merged into one universal binary and ad-hoc signed |
| `bat` | [bat](https://github.com/sharkdp/bat): `cat` with syntax highlighting; output longer than the screen is paged through `less` | MIT or Apache-2.0 | 0.27.0 | The same, except that upstream publishes no checksums for it: its hashes are those of the files when the pin was made, so they say a file has not changed since, not that upstream vouched for it |
| `imgcat` | Shows an image in the terminal: `imgcat photo.png`, `imgcat -W 40 photo.heic`, or one piped in; sizes are cells, a percentage or pixels | MIT | this repository's own [script](scripts/imgcat) | Copied as it is |

`imgcat` writes the inline-image escape sequence that iTerm2 introduced, and the
terminal draws it, decoding the file with macOS's own image reader — PNG, JPEG,
GIF, HEIC, TIFF — so it works in any terminal that draws those, and it prints
nothing else. The terminal engine also reads the Kitty graphics protocol: a picture
sent by hand the way a program that speaks it would send one is drawn too. It refuses
a missing file, a size that is not a size, and anything
over 25 MB, with exit codes a script can read.

**Versions** are pinned in `scripts/tools.env` and move only by a pull request
that edits it; nothing is downloaded at runtime. Settings → Advanced lists them
with their licences. In the bundle ripgrep is 8.1 MB and bat 14.2 MB (each is both
chips' binaries in one file); the upstream archives they come from add up to
11.2 MB, which is about what they add to the download.

**What is checked.** CI refuses a finished app in which any of the three is
missing, is not universal, links a library outside `/usr/lib` and
`/System/Library`, or does not run (`--version`). `scripts/imgcat-check.py` — 34
checks, run in CI on a Mac — reads what `imgcat` prints the way the terminal
engine reads an inline image, and holds its refusals to their exit codes. The
rule that puts the folder on the `PATH` is plain Foundation code with its own
checks (it adds nothing that is not an absolute folder, nothing with a colon or a
newline in it, nothing twice, and nothing to an environment with no `PATH`). And
the [Screenshots workflow](.github/workflows/screenshots.yml) runs the real thing
on a Mac: it types `command -v rg bat imgcat` into a login shell in a tab of the
built app, which finds all three inside the app bundle, and then runs them there —
the *Command-line tools* picture at the top of this page is that run.

**What it cannot do.** A shell whose startup files set `PATH` outright, rather
than adding to it, takes the folder off again; `command -v rg` says which `rg` a
tab will run.

## Terminal session history

Open **Terminal → Terminal Session History** or right-click a terminal and
choose **Session History**. With Shell Integration enabled, newly launched
local zsh sessions show recent commands and their available output and results.
Search command text or output, expand a block, or bookmark it. **Compare**
lines up two retained outputs from the same session or from split panes.
**Session budget** sets scrollback and command history limits for that session.

Use **Recording** to explicitly start and stop an in-memory timeline of visible
terminal text. Displayed text can include echoed input and secrets. Playback
supports pause, seeking and speed control. Delete the recording from the same
tab when you are done.

## Roadmap

- [x] AI assistant behind the `@ai` composer prefix (OpenAI-compatible; no tool calling)
- [x] Pane attention notifications (OSC 9/777) via the event bus
- [x] Editable app shortcuts
- [x] Workspace snapshots: export/import with no account required
- [x] Web Studio pane: request builder, response viewer, history
- [x] Web Studio: declared-site explorer (`robots.txt` / `sitemap.xml` / links in fetched pages), command-line navigation
- [x] Web Studio: Extract tab — parsers, queries, downloads, image previews, a bounded same-site crawl, assistant-read rows
- [x] Web Studio: saved `.http` collections and environments
- [ ] Optional libghostty engine
- [ ] Developer ID signed and notarized releases (builds are ad-hoc signed today)

### Considered and left out

Things looked at and not built, with the reason, so that a gap reads as a
decision and not as an oversight.

- **A native SSH client written in Swift.** Terminal tabs and the file browser run
  the system's `ssh` and `sftp`, which is how they get your `~/.ssh/config`,
  `known_hosts`, agent, jump hosts and keys without this app ever holding a
  password. An SSH stack of its own would be a large, security-sensitive piece of
  code to write and keep current; `TerminalEngine` and `FileSystemProvider` are
  where one would plug in.
- **Keys in the Secure Enclave, and approval for each use of a key.** Both need an
  ssh-agent of this app's own: the Mac's agent holds the keys and signs without
  asking the app, and keys in the Secure Enclave also need a signed build, which
  is on the list above. Until then `ssh` uses whichever agent your
  `~/.ssh/config` points at, here as anywhere. What is built is the choice of
  *when* to forward the agent
  ([above](#jump-hosts-and-the-ssh-agent)).
- **mtr.** It sends ICMP probes, which on macOS takes root, and a setuid-root
  binary inside an app bundle is the risk the btop note above refuses to take.
  `traceroute` and `ping` ship with macOS and run in any tab.
- **croc, Helix, Vim and curl are not bundled.** The macOS archives of croc are
  8.5 MB and 9.2 MB, one per chip, and Helix's 16.7 MB and 16.1 MB (the versions
  current when this was written: croc 11.5.5, Helix 25.07.1): together about
  50 MB on top of the download, for programs `brew install` puts on the `PATH`
  in a minute. Helix and Neovim are what *Edit in Terminal* opens when they are
  installed; macOS ships Vim, Nano and a curl, upstream Vim publishes no macOS
  binary, and Web Studio is its own HTTP client, built on the system's URL
  loading — which uses HTTP/2 wherever a server offers it — with *Copy as cURL*.
- **bsdtar and unzip.** Both ship with macOS (`tar` is libarchive's `bsdtar`).
  Which archive formats they open depends on the macOS release, and this has not
  been checked here, so nothing in this app claims more than that.
- **More Nerd Fonts.** *Symbols Nerd Font Mono* is bundled so Nerd Font icons draw
  with any terminal font ([above](#bundled-tools)), and any Nerd Font family you
  download can be imported (Settings → Terminal → Font). No patched families are
  bundled.
- **A shell of its own.** This is a terminal for the shell you already use; shell
  scripts run in `sh`, `bash` or `zsh` on this Mac.

## License

MIT — see [LICENSE](LICENSE).
