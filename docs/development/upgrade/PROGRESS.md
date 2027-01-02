# Upgrade progress

One block for each task, in the order of work.

### Z1 · Point the agent rules at this work
- Status: merged
- Where it runs: cloud
- Branch and pull request: upgrade/z1-agent-rules
- Steps done, and the next one: Agent rules, plan, progress and handoff are in place. Next: wait for checks, then merge into upgrade/all-tasks.
- Checks run, with results: Docs only. No build. CI runs on the pull request.
- Try on the Mac:
- Notes for the next agent: After this merge, open the running draft pull request from upgrade/all-tasks to main and leave it a draft. Next task is Z2, which needs the owner's Mac.

### Z2 · Record a baseline
- Status: merged
- Where it runs: Mac only
- Branch and pull request: upgrade/z2-baseline · https://github.com/JUPiTER-JVCK/iTERMiNAL/pull/239
- Steps done, and the next one: Script, hardware, installed and Release measurements, before pictures, and BASELINE.md are done. Brought the branch up to date with upgrade/all-tasks after Z0. Next: wait for checks on this last push, then squash-merge into upgrade/all-tasks.
- Checks run, with results: bash -n scripts/measure-cpu.sh; scripts/measure-cpu.sh 1 sleep printed 0.00% and 1 MB. Each state: scripts/measure-cpu.sh 60 iTERMiNAL three times, middle kept. Release: xcodebuild -project iTERMiNAL.xcodeproj -scheme iTERMiNAL -configuration Release -destination 'platform=macOS' ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=NO build → BUILD SUCCEEDED. CI on 62c4072: Build btop (arm64 and x86_64), Checks (macOS), Command variants (Linux), Native XCTest (macOS) and Resolve version succeeded; Build slice jobs were still running when that push was superseded.
- Try on the Mac: Open BASELINE.md. Repeat idle and typing with scripts/measure-cpu.sh 60 iTERMiNAL. Look at the pictures in ~/Pictures/iTERMiNAL-Z2-baseline/.
- Notes for the next agent: Pictures stay on the Mac in ~/Pictures/iTERMiNAL-Z2-baseline/. Comparison build is Release of 108f351. Window pictures still show the leftover `less` session. Next task is A15, Mac only.

### A15 · Measure top, btop and superfile
- Status: merged
- Where it runs: Mac only
- Branch and pull request: upgrade/a15-measure-tools · https://github.com/JUPiTER-JVCK/iTERMiNAL/pull/243
- Steps done, and the next one: All seven rows are in BASELINE.md. Hidden btop still costs 0.85% of one core, so A16 is worth keeping. Brought the branch up to date with upgrade/all-tasks after A3 merged. Next: wait for checks on this last push, then squash-merge into upgrade/all-tasks. Gotti decides on A16 at the end of phase 1.
- Checks run, with results: Window 1440×900, mains. First six rows GPU off, last row GPU on. Before each hidden row, `pgrep -lx btop` or `pgrep -lx spf` still found the tool. `scripts/measure-cpu.sh 60 iTERMiNAL btop spf top` three times after a 60-second settle; middle kept. Raw runs in ~/Pictures/iTERMiNAL-A15/measurements.txt.
- Try on the Mac: Open BASELINE.md. With btop showing, run `scripts/measure-cpu.sh 60 iTERMiNAL btop`. Hide the panel area with ‹ ›, confirm `pgrep -lx btop`, and measure again.
- Notes for the next agent: Do not merge main into a task branch. A16 waits for Gotti's yes on these numbers. A1, A2 and A3 are already merged. A4 draft pull request #247 is already open on upgrade/a4-sidebar-button-style. Next task is A4 if that pull request is still open, otherwise the next unfinished phase-1 task. A4 runs in the cloud, then a look on the Mac.

### A1 · Name the two sets of figures
- Status: merged
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: upgrade/a1-metric-labels · https://github.com/JUPiTER-JVCK/iTERMiNAL/pull/244
- Steps done, and the next one: MetricGroupLabel added. Sidebar shows APP, middle width shows "APP 4% · 412 MB", strip shows MAC. Tooltips open with "iTERMiNAL is using" and "This Mac is using"; system.detailText kept. Accessibility labels name iTERMiNAL and This Mac. Next: wait for checks, then squash-merge into upgrade/all-tasks.
- Checks run, with results: Linux cloud, so BUILD and LOOK did not run here. CI on the pull request is the BUILD check. Screenshots workflow was not started.
- Try on the Mac: At 900 × 560 with the sidebar open, APP and MAC labels are visible, no text is cut, and a failed command still shows before the figures. Check one dark theme, one light theme, and all three densities. Hover both groups: tooltips start with "iTERMiNAL is using" and "This Mac is using".
- Notes for the next agent: A15 is a separate Mac-only task and was left alone. Next after A1 is A2, which can be written in the cloud. Phase 1 still needs A15 on the owner's Mac if that pull request is not merged.

### A2 · Give the app's figures a switch, and keep them when the sidebar is closed
- Status: merged
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: upgrade/a2-app-monitor-switch · https://github.com/JUPiTER-JVCK/iTERMiNAL/pull/245
- Steps done, and the next one: showAppMetrics added, default on. Settings → Status has App monitor above System monitor. Sidebar APP group hides when the switch is off. Closed or floating sidebar shows APP in the strip before MAC. The strip test keeps APP only when the sidebar is not already showing it. ProcessMetrics starts and stops with the switch. MAC tooltip drops the iTERMiNAL itself line when the switch is off. Next: wait for checks, then squash-merge into upgrade/all-tasks.
- Checks run, with results: Linux cloud, so BUILD and LOOK did not run here. CI on the pull request is the BUILD check.
- Try on the Mac: Open and close the sidebar; APP figures should move between the footer and the strip without a flash. Turn App monitor off: figures go, and the MAC tooltip no longer mentions iTERMiNAL itself. With both App monitor and System monitor off, COST should show no increase.
- Notes for the next agent: A15 was left alone. ProcessMetrics itself was not changed. Next is A3, which can be written in the cloud.

### A3 · Bring the Spaces sidebar buttons back into proportion
- Status: merged
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: upgrade/a3-sidebar-buttons · https://github.com/JUPiTER-JVCK/iTERMiNAL/pull/246
- Steps done, and the next one: Checks added for headerTarget, headerTitle and headerGlyph. Heading tiles are 22 / 22 / 24, titles 12 / 12 / 13, icons 12 / 13 / 14. Row buttons keep actionTarget. Trailing padding lines the icon up 17 pt from the edge. Next: wait for checks, then squash-merge into upgrade/all-tasks.
- Checks run, with results: Linux cloud, so PURE and BUILD did not run here. CI on the pull request is those checks.
- Try on the Mac: Look at the Spaces headings at Compact, Regular and Large. The hover face should still show around the pointer. The heading icon should line up with the row icons, not sit further in because of a larger tile.
- Notes for the next agent: actionTarget, rowGlyph, actionRowHeight, workspaceRowHeight and the 40 pt rail icons were left alone. Next is A4, which can be written in the cloud.

### A4 · Use one button style across the sidebar
- Status: merged
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: upgrade/a4-sidebar-button-style · https://github.com/JUPiTER-JVCK/iTERMiNAL/pull/247
- Steps done, and the next one: Search, pin, clear-search and the footer "?" now use SidebarHeaderButton. Pin keeps its filled state and bounce. Header buttons are 4 pt apart. Header and footer use A3's trailing formula. Search tooltip stays "Search" / "Close search"; accessibility stays "Search sidebar" / "Close search". Next: wait for checks, then squash-merge into upgrade/all-tasks.
- Checks run, with results: Linux cloud, so BUILD and LOOK did not run here. CI on the pull request is the BUILD check.
- Try on the Mac: Header, section and footer buttons should share one size, one hover face and one right edge at Compact, Regular and Large. Search tooltip should still say Search, and VoiceOver should still say Search sidebar.
- Notes for the next agent: Phase 1 ends after A4. Do not start phase 2 until Gotti has tried the app. A15 may still be merging; if it lands first, bring this branch up to date before merging.

### A5 · Right rail, part 1: the rules
- Status: not started
- Where it runs: cloud
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### A6 · Right rail, part 2: draw it, with a setting
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### A7 · Right rail, part 3: choose what sits where
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### A8 · Tuck a rail behind the terminal
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### A16 · Stop btop when nobody can see it
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### A17 · On and off switches for btop and superfile
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### F1 · Rows from a file, and following it as it grows
- Status: not started
- Where it runs: cloud
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### F2 · Fields, part 1: the format list, syslog and CEF
- Status: not started
- Where it runs: cloud
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### F3 · Fields, part 2: CSV, JSON Lines, key=value, web and Zeek logs
- Status: not started
- Where it runs: cloud
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### F4 · Packets as rows
- Status: not started
- Where it runs: cloud
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### F5 · The iView panel: drop a file, and it picks the view
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### F6 · The table, and live following
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### F7 · Filter, sort, copy and export
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### F8 · Captures in the table
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### F9 · The folding tree: JSON, XML, YAML and TOML
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### F10 · The reader: text, Markdown, PDF and HTML
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### F11 · SQLite files
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### F12 · Compressed logs and captures
- Status: not started
- Where it runs: cloud
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### F13 · Ways in, and handing over
- Status: not started
- Where it runs: cloud
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### F14 · Container logs in iView
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### C1 · Stop every button redrawing on every setting
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### C2 · Make the status line cheap
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### C3 · Quieter timers
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### C4 · Save the workspace off the main thread
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### C6 · Count running shells once
- Status: not started
- Where it runs: cloud
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### C5 · Decide on GPU drawing with numbers
- Status: not started
- Where it runs: Mac only
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### C7 · Test the multicore terminal engine, without adopting it
- Status: not started
- Where it runs: Mac only
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### B1 · Name the sizes, and stop new odd ones
- Status: not started
- Where it runs: cloud
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### B2 · Status colours follow the theme: window and panels
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### B3 · Status colours follow the theme: Settings
- Status: not started
- Where it runs: cloud
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### B4 · Split the Appearance page and add a live preview
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### B7 · Icon effects: glow, shadow and highlight
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### B8 · A depth slider
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### B5 · Accent colours for more areas, part 1: the model and the page
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### B6 · Accent colours, part 2: use them
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### B10 · Saved looks
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### B11 · Your own app theme, part 1: the model
- Status: not started
- Where it runs: cloud
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### B12 · Your own app theme, part 2: the editor
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### B9 · Walk every screen for size, symmetry and alignment
- Status: not started
- Where it runs: Mac only
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### D1 · The registry
- Status: not started
- Where it runs: cloud
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### D2 · The Integrations page
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### D3 · The Docker switch
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### D4 · Processor and memory for one container
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### D5 · The Services panel
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### D6 · Ollama card
- Status: not started
- Where it runs: cloud
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### D7 · Homebrew services card
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### D8 · Tailscale card
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### D9 · Your own service cards
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### E1 · Click the figures for a short history
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### E5 · Arrange the status bar
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### E2 · Focus mode
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### E3 · Tell me when a log says something
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### E4 · This Mac's own log
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### G1 · Take Network's state out of the Web Studio pane
- Status: not started
- Where it runs: cloud
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### G2 · Network as its own panel
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### G3 · Host Lookup beside Requests and Site Explorer
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### G4 · Local map, part 1: who is on the network
- Status: not started
- Where it runs: cloud
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### G5 · Local map, part 2: find quiet devices
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### G6 · Local map, part 3: draw it
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### H1 · Run a trace and read it
- Status: not started
- Where it runs: cloud
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### H2 · Repeat it, and keep the numbers
- Status: not started
- Where it runs: cloud
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### H3 · Draw the path
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### H4 · Hop details, and two paths side by side
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### J1 · Saved stands on its own in Command Studio
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### J2 · Retire the Skills panel
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### K1 · The document and its rules
- Status: not started
- Where it runs: cloud
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### K2 · The panel, its boards and saving
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### K3 · Draw, choose, move and zoom
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### K4 · Arrows that stay attached, and text
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### K5 · Images, groups, alignment and the side column
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### K6 · Export, copy and ways in
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### M1 · One list of everything that is open
- Status: not started
- Where it runs: cloud
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### M2 · What each process costs
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### M3 · The new Tasks panel
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### M4 · Several #HEX files at once
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### M5 · Several Web Studio and Bytes sessions
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### M6 · Clear on close, with a way back
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### M7 · Pin work so it survives a quit
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### M8 · Start fresh, and the rest of the panels
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### N1 · Read macOS's own counters
- Status: not started
- Where it runs: Mac only
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### N2 · Give traffic to the terminal or tool it belongs to
- Status: not started
- Where it runs: cloud
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### N3 · Web Studio and the Browser
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### N4 · The Data Use page
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### N5 · Layers, part 1: what a connection runs on
- Status: not started
- Where it runs: cloud
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### N6 · Layers, part 2: how healthy is it
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:

### N7 · Layers, part 3: the map
- Status: not started
- Where it runs: cloud, then a look on the Mac
- Branch and pull request: 
- Steps done, and the next one: 
- Checks run, with results:
- Try on the Mac:
- Notes for the next agent:
