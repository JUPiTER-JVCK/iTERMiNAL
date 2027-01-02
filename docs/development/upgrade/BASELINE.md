# Baseline

Recorded on 1 January 2027 on Gotti's Mac. These are the numbers later tasks compare with.

## Mac

| | |
| --- | --- |
| Model | MacBookPro16,1 |
| Processor | Intel Core i9-9880H, 8 cores |
| Graphics | Intel UHD Graphics 630 and AMD Radeon Pro 5500M, automatic switching |
| Memory | 64 GB |
| macOS | 26.7.5 (25G450) |
| Power | mains (AC) |

Commands:

```bash
sysctl -n hw.model machdep.cpu.brand_string hw.physicalcpu hw.memsize
sw_vers
system_profiler SPDisplaysDataType
```

## Builds

| Build | Version | Commit | Notes |
| --- | --- | --- | --- |
| Installed app | 7.3.3 (942) | the copy in `/Applications/iTERMiNAL.app` | Contains btop and superfile. GPU rendering started on. |
| Release of the start commit | 6.7.5 (3) | `108f351` | `upgrade/all-tasks` started from this `main`. No btop or superfile in the bundle. Mirror identity `com.jupiterjvck.iterminal.uiqa`. |

App sources at `108f351` and at `3118f39` (the tree on `upgrade/all-tasks` when Z2 started) match.

Release build command, from a checkout of `108f351`:

```bash
xcodegen generate && xcodebuild -project iTERMiNAL.xcodeproj -scheme iTERMiNAL \
  -configuration Release -destination 'platform=macOS' ONLY_ACTIVE_ARCH=YES \
  CODE_SIGNING_ALLOWED=NO build
```

## How the numbers were taken

Window in front at 1440 × 900, on mains. One minute to settle, then 60 seconds three times. The table keeps the middle value. 100% is one core busy the whole time.

```bash
scripts/measure-cpu.sh 60 iTERMiNAL
```

States:

- idle with one shell, panels closed, composer visible
- idle with the window minimised
- typing in the composer
- `yes | head -n 2000000`
- scrolling `~/Pictures/iTERMiNAL-Z2-baseline/long.txt` in `less` (200000 lines)
- 20 open sessions idle

⌘T in this app opened a new Space, not a second tab in the same Space. The 20-session rows are 20 running terminals.

`yes | head -n 2000000` finished in about 10 to 12 seconds inside the app. Each 60-second run started the command again at the beginning of the run.

GPU rendering is Settings → Terminal → Performance.

## Installed app 7.3.3 (942)

Middle of three 60-second runs. Memory is resident size at the end of that run.

| State | GPU off | GPU on |
| --- | --- | --- |
| Idle, one shell | 0.52% · 837 MB | 0.27% · 200 MB |
| Minimised | 0.53% · 837 MB | 0.13% · 200 MB |
| Typing in the composer | 34.95% · 839 MB | 41.97% · 219 MB |
| `yes \| head -n 2000000` | 39.97% · 1121 MB | 69.45% · 681 MB |
| Scrolling `less` | 21.40% · 1165 MB | 24.67% · 710 MB |
| 20 sessions idle | 0.55% · 825 MB | 0.28% · 799 MB |

The installed GPU-on 20-session row had Tasks showing 21 running, because two sessions were already open before the extra Spaces. GPU-off idle and later rows kept the high memory from the earlier `yes` and `less` runs.

Three runs, installed GPU on: idle 0.67 / 0.20 / 0.27; minimised 0.28 / 0.10 / 0.13; typing 41.97 / 42.10 / 36.57; yes 69.03 / 69.45 / 69.77; less 24.65 / 24.67 / 24.72; 20 sessions 0.77 / 0.28 / 0.23.

Three runs, installed GPU off: idle 0.53 / 0.52 / 0.37; minimised 0.43 / 0.53 / 0.68; typing 34.95 / 34.83 / 35.18; yes 40.40 / 39.97 / 39.88; less 20.97 / 21.40 / 21.72; 20 sessions 0.87 / 0.55 / 0.45.

## Release of `108f351`

This is the comparison build for later phases.

| State | GPU off | GPU on |
| --- | --- | --- |
| Idle, one shell | 0.55% · 175 MB | 1.63% · 123 MB |
| Minimised | 0.55% · 195 MB | 0.65% · 149 MB |
| Typing in the composer | 34.20% · 208 MB | 34.07% · 174 MB |
| `yes \| head -n 2000000` | 37.25% · 703 MB | 66.63% · 548 MB |
| Scrolling `less` | 22.15% · 723 MB | 24.28% · 652 MB |
| 20 sessions idle | 0.18% · 724 MB | 0.53% · 749 MB |

Three runs, Release GPU off: idle 0.58 / 0.55 / 0.53; minimised 0.53 / 0.60 / 0.55; typing 34.20 / 34.05 / 34.27; yes 37.03 / 37.25 / 40.27; less 22.15 / 21.55 / 22.35; 20 sessions 0.18 / 0.18 / 0.18.

Three runs, Release GPU on: idle 1.63 / 1.58 / 1.80; minimised 0.65 / 0.45 / 1.25; typing 34.07 / 33.90 / 34.08; yes 66.63 / 66.27 / 66.95; less 24.33 / 24.28 / 18.90; 20 sessions 0.58 / 0.52 / 0.53.

## Pictures

Folder: `~/Pictures/iTERMiNAL-Z2-baseline/`

Dark pictures used Midnight while this Mac was in Dark appearance (Settings → Appearance was System). Light pictures used Midnight with Appearance Light. Sidebar pictures show the Spaces sidebar pinned open. Status-bar pictures are the same window as the Regular sidebar. Rail pictures show the panels-and-tools list. The window pictures were taken after the `less` measurement, so the terminal still shows that `less` session.

| Picture | File |
| --- | --- |
| Sidebar, Compact, dark | `dark-sidebar-compact.png` |
| Sidebar, Regular, dark | `dark-sidebar-regular.png` |
| Sidebar, Large, dark | `dark-sidebar-large.png` |
| Status bar, dark | `dark-status-bar.png` |
| Rail, dark | `dark-rail.png` |
| Sidebar, Compact, light | `light-sidebar-compact.png` |
| Sidebar, Regular, light | `light-sidebar-regular.png` |
| Sidebar, Large, light | `light-sidebar-large.png` |
| Status bar, light | `light-status-bar.png` |
| Rail, light | `light-rail.png` |
| Settings General, dark / light | `dark-settings-general.png` · `light-settings-general.png` |
| Settings Appearance | `dark-settings-appearance.png` · `light-settings-appearance.png` |
| Settings Terminal | `dark-settings-terminal.png` · `light-settings-terminal.png` |
| Settings Composer | `dark-settings-composer.png` · `light-settings-composer.png` |
| Settings Browser | `dark-settings-browser.png` · `light-settings-browser.png` |
| Settings Command Studio | `dark-settings-command-studio.png` · `light-settings-command-studio.png` |
| Settings Files | `dark-settings-files.png` · `light-settings-files.png` |
| Settings Web Studio | `dark-settings-web-studio.png` · `light-settings-web-studio.png` |
| Settings Connections | `dark-settings-connections.png` · `light-settings-connections.png` |
| Settings Security | `dark-settings-security.png` · `light-settings-security.png` |
| Settings AI | `dark-settings-ai.png` · `light-settings-ai.png` |
| Settings Backup | `dark-settings-backup.png` · `light-settings-backup.png` |
| Settings Shortcuts | `dark-settings-shortcuts.png` · `light-settings-shortcuts.png` |
| Settings Advanced | `dark-settings-advanced.png` · `light-settings-advanced.png` |

Raw runs are in `measurements.txt` in the same folder. That folder is on this Mac only.
