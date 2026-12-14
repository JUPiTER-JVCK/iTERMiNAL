# iTERMiNAL UI plan: results for all 33 items

13 December 2026. Pushed as a branch for review; not merged or released.

## Summary

| | Original | Now |
|---|---|---|
| Captures checked | 182 | 202 |
| Controls cut off, overlapping or unnamed | **64** | **0** |
| App unit tests | 42 of 42 | 43 of 43 |
| Input logic checks | not run | 41,746 of 41,746 |
| Requests sent by double-clicking a visit | more than one | **0** |

**Status:** 19 verified, 14 implemented with a check still to do by hand.

The captures are the real SwiftUI panels drawn at 2× in a test-only host. They are not photographs of the app in use. Anything that needs a person's hands, eyes over time, or VoiceOver is listed as still to do.

## Environment

- **Base:** `85cbaeafcc389644552c4a076fad876611ed961b`, `main` when the work was pushed; the source started from was identical to it. The plan was written against `2b54813`.
- **Machine:** macOS 26.7.3, Intel, Xcode 26.5, XcodeGen 2.49.0.
- **Isolation:** every build and test ran from a copy with its own identity (`.uiqa`), so the installed app, its preferences, history and Keychain were not touched. All requests went to a fixture on 127.0.0.1.

## Checklist

| ID | Status | Main files | Evidence | Still to do |
|---|---|---|---|---|
| 01 | verified | HTTPResponseView | [pairs](pairs/01-02-03-http.png): the stacked status digits are now one line at 360, 420 and 520 | Long certificate summary, over HTTPS |
| 02 | implemented · test pending | HTTPClientPane, HTTPClientLayout, PanelFit | [pairs](pairs/01-02-03-http.png); two-way resize test leaves preferences unchanged | Open the drawer by hand: Escape, focus return, two panes, relaunch |
| 03 | implemented · test pending | PageExtractView | [pairs](pairs/01-02-03-http.png): both buttons whole with History on and off | Open and cancel both review sheets |
| 04 | implemented · test pending | NetworkInspectorView, PanelActionStyle | [pairs](pairs/04-05-inspector.png); rim and label contrast checked in every theme | Press, busy and denied states |
| 05 | verified | NetworkInspectorView, PanelChoice | [pairs](pairs/04-05-inspector.png): Infrastructure ran to x = 402 in 360; now a menu there, a strip at 420, a menu in the monospaced font | |
| 06 | verified | HTTPCacheListView, HTTPHistoryListView, HTTPCollectionsViews | `testRequestIntent`, with real clicks and keys: 0 requests on select, arrows, Return and double-click; exactly 1 on Fetch again. `testUnsentWork` | The replace-request dialog, by hand |
| 07 | verified | CommandCenterWorkbench | [pairs](pairs/07-10-studio.png); saved 620 pt height survives short windows | |
| 08 | verified | PanelChoice and its callers | [focus ring and selection together](shots/focus-studio-560x320-light.png); `testKeyboardAndShortPane` uses Tab and an arrow | |
| 09 | verified | CommandCenterView, CommandStudio | [pairs](pairs/07-10-studio.png): page, Search by and Draft are named apart | |
| 10 | verified | CommandCenterView, PanelFit | [Blueprint pair](pairs/10-blueprint.png); captures either side of 531, 640, 720, 880 and 1,112 | |
| 11 | verified | CommandDraft, CommandStudioChecks | [pairs](pairs/11-validate.png); logic checks for shared, mixed, unknown and empty drafts | |
| 12 | implemented · test pending | HTTPClientLayout | [pairs](pairs/12-short.png); [a failed request on a short pane](shots/http-failed-420x301-light.png) | Caret and undo in a long POST while resizing |
| 13 | implemented · test pending | HTTPClientPane | [pairs](pairs/01-02-03-http.png); host shown beneath when the field cuts it off | ⌘Return is still window-wide, as it was: test with #HEX open |
| 14 | verified | HTTPHistoryListView, PanelFit | [pairs](pairs/01-02-03-http.png); logic checks for like paths; query values never shown | |
| 15 | implemented · test pending | PageExtractView | [pairs](pairs/01-02-03-http.png): All sections menu never scrolls away | Answer and Crawl arriving in the background |
| 16 | implemented · test pending | PanelTab | [pairs](pairs/16-17-dock.png); `testTabsAndPanels`: closing a background note keeps the current one | VoiceOver; drag out of Close |
| 17 | verified | DockRegionView | [pairs](pairs/16-17-dock.png); `testTabsAndPanels`: Hide keeps the set, Close removes one | |
| 18 | implemented · test pending | PanelActionStyle | Shared states used in Browser, Notes, Studio, Extract and dock | Hover, press and drag-out by hand |
| 19 | verified | WindowFrame | [pairs](pairs/19-21-rail-palette.png): short mark open, long mark in front | |
| 20 | implemented · test pending | SidebarView | Reserved action slots; named Pin, Unpin and Close actions | Keyboard walk through rows, both densities |
| 21 | verified | CommandPalette, ListSelection | [pairs](pairs/19-21-rail-palette.png); `testPaletteRunsTheMarkedRow`: arrow moves the mark, Return runs it once | File results arriving mid-choice (logic only) |
| 22 | verified | PanelInk, PanelInk+Color | Logic checks on all ten themes, light and dark: text 4.5:1, rims and rings 3:1. Theme captures were reviewed locally. Colour swatches and native menus keep system colours | |
| 23 | implemented · test pending | CommandCenterView, CommandCenterWorkbench | The 350 ms blank wait is gone | Release trace at each speed |
| 24 | implemented · test pending | UnderlinedTabBar, Motion | Selection is immediate; only the underline moves | Toggle Reduce Motion while open |
| 25 | verified | FilePane | [pairs](pairs/25-files.png); `testFilesListHoldsStill`: choosing a file never moves the list at 420 | |
| 26 | verified | StatusBarReadout | [200 pt](shots/status-remote-200x28-light.png), [360 pt](shots/status-remote-360x28-light.png), [1,000 pt](shots/status-remote-1000x28-light.png) | |
| 27 | verified | PanelMetrics and panel headers | [pairs](pairs/27-28-32-panels.png) | |
| 28 | verified | PanelNotice, DataPanel, BytesViewerPane, SkillsView | [pairs](pairs/27-28-32-panels.png) | |
| 29 | implemented · test pending | Elevation | Named values equal to the originals; strengths unchanged | Compare overlapping shadows over a busy terminal |
| 30 | implemented · test pending | ComposerBar | [rest, 0.92 and 0.97](shots/composer-press-360x120-light.png): 0.97 chosen, the arrow stays sharper | Press, hold and drag out |
| 31 | verified | IPIntel, HTTPClientSettingsView, SettingsSection | Endpoint path named exactly; "Spaces density"; old search words still match | README tour pictures are unchanged |
| 32 | verified | ByteToolsPane, SiteExplorerView | [pairs](pairs/27-28-32-panels.png) | |
| 33 | implemented · test pending | `ui-qa/`, NetworkingTests, input-logic-check | Same fixtures on both versions; [frame checker](check_frames.py) | Matched Release recordings |

## What the review changed

Four independent read-only reviews of the finished work found about 34 separate defects. All were fixed. The ones that mattered most:

- The Studio draft could fold and unfold without end at some heights.
- Choice strips never showed keyboard focus.
- A failed request showed nothing in a short panel, and a cancelled one could present the old response as new.
- Fetch again could drop a hidden body or a switched-off header without asking.
- The Files list moved between the two clicks of a double-click at the default width.
- A comment or a lone `|` was marked "No issues found".

## Not done

- **Motion trace.** No Release recordings were made of either version, so there are no frame times. No claim is made that anything is faster.
- **VoiceOver, Full Keyboard Access across the whole app, Increase Contrast, Reduce Transparency and live Reduce Motion** were not tried on screen.
- **macOS 14** was not available. The deployment target is unchanged.
- **The whole window with its chrome,** including two splits and detached panels, was not captured.

## Run it again

```bash
ui-qa/capture.sh . /tmp/uiqa-copy /tmp/uiqa-build "$PWD/ui-qa/after/shots"
```
```bash
python3 -I ui-qa/check_frames.py ui-qa/after/shots
```

The click-and-key test (`testRequestIntent`) brings the test app to the front, because a single click never reaches a row in a background app. It takes the screen for about ten seconds, and is skipped if the app cannot be brought forward.

Release build: succeeded on the final source (unsigned, from the isolated copy, for analysis only).

The Tasks captures were deleted because they show the account name.

The raw captures and the result bundle are not in the repository. Interface tests: 9 of 9.

## Files changed

85 files: 9 new, 76 edited. New: `Chrome/PanelActionStyle`, `PanelChoice`, `PanelInk+Color`, `PanelMetrics`, `PanelTab`; `Input/ListSelection`, `PanelFit`, `PanelInk`; `Panels/HTTPClientLayout`. The Build workflow's check list gained the three `Input` files.
