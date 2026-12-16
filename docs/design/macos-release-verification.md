# macOS release verification

GitHub Actions runs the native XCTest scheme before packaging the app. The `iTERMiNAL-native-tests` artifact contains the result bundle and the tested Git revision, macOS version, Xcode version, and architecture. The PR workflow may test GitHub's merge commit. The environment record identifies the exact revision that ran.

For a local run, use Xcode 26 and the XcodeGen version pinned in the Build workflow.

```sh
xcodegen generate
xcodebuild -project iTERMiNAL.xcodeproj -scheme iTERMiNAL \
  -configuration Debug -destination 'platform=macOS' \
  -parallel-testing-enabled NO -resultBundlePath /tmp/iTERMiNAL-native.xcresult test
```

Choose a fresh result bundle path on repeat runs. Check both EvidenceTests and NetworkingTests. The native networking fixtures create disposable loopback HTTP and SSH endpoints. The separate Local API fixture can be run with `python3 scripts/local-api-check/run.py --output <fresh-directory>` on a Mac with an unlocked desktop.

## Keyboard and accessibility smoke pass

Use a disposable workspace and synthetic input. Record the build revision, macOS version, and result of each check.

1. Open Command Studio with the keyboard. Move between Build, Explain, and Validate. Confirm the draft and selection survive layout changes and an insert only changes the composer draft.
2. With VoiceOver on, edit a draft containing an emoji and a quoted argument. Check that the range and focus return to the intended editor. Navigate to Session Prerequisites and Target Comparison and confirm headings, compatibility, and unknown states are announced.
3. Turn Reduce Motion on, then split and close a pane. Check that the focused pane remains identifiable in both appearances.
4. Open Web Studio › Network with the network disconnected. Run a local snapshot manually. Check that path state, stale snapshot, denied or unavailable result, and refresh controls are distinguishable by text. Leave it open without requesting a refresh and confirm that no lookup or connection starts.
5. Open Evidence and Terminal History using a disposable workspace. Confirm the evidence verification outcome and missing or evicted terminal output are announced. On builds with interrupted-capture recovery, recover a verified copy and open an excerpt through the existing citation path.

The local zsh integration is the source for command marks and precise retained command blocks. Smoke-test bash and fish without integration for ordinary interactive use and an explicit history-unavailable state. Include a remote shell and a full-screen terminal app when checking comparison and focus behavior.

## Performance baseline on a fixed Mac

Compare two Release builds made with the same Xcode version on the same Mac. Keep display refresh rate, window size, appearance, shell, scrollback budget, and power mode fixed. Use separate disposable profiles with equivalent data and keep the Mac idle between samples. Store the build SHA, hardware model, macOS build, Xcode build, fixture revision, and individual readings beside each result.

| Measurement | Repeatable fixture and reading |
|---|---|
| Startup to prompt | Open one local zsh tab from a fresh launch. Record ten trials with a fixed frame-rate capture. Measure from the launch action to the first usable prompt and report median and slowest trial. |
| Typing latency | Use the same terminal font, prompt, and draft for both builds. Capture the keyboard event and visible glyph in the same recording for 20 individual keystrokes, then report median and slowest. |
| Rendering during scroll | Fill scrollback with `seq 1 10000` in a disposable local session. Record a fixed-duration scroll in Instruments with the same window size and display refresh rate. Compare frame-time distributions across five trials. |
| Retained memory | Record the app's idle RSS in KiB using `ps -o rss= -p <app-pid>`. Repeat 10 opens and closes of the same Command Studio, Web Studio › Network and terminal fixture. Let the app idle for 30 seconds, resample, then repeat once to identify continued growth. Report both deltas. |

Keep performance results informational until there are comparable baselines from real Macs. The native test gate applies to the automated correctness suite.

## Web Studio manual checks (Phase 11)

Four checks need a person and the real system settings: Full Keyboard Access,
VoiceOver at 300 pt wide, Increase Contrast, and scroll bars set to "Always".
Their steps and result lines are in
`docs/development/web-studio/MANUAL_CHECKS.md`. Run them in the `ui-qa/mirror.sh`
copy, never in the app that holds real preferences.
