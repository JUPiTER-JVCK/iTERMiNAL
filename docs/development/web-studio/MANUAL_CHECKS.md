# Web Studio — manual checks M1–M4 (Phase 11)

These four need a person and the real system settings; no script can stand in for them. Each is one sitting of about five minutes. Write what you saw on the **Result** line (PASS / FAIL / SKIPPED, and a few words), and tell Claude; the final Phase 11 report waits for these.

## Before you start (once)

Use the **mirror** copy of the app, never your everyday iTERMiNAL: it has its own preferences, history and Keychain (`com.jupiterjvck.iterminal.uiqa`).

1. Build and open it (Claude prepares this and tells you the exact path in chat). It is a Debug build of this branch's final code.
2. Start the sample website it talks to, in any terminal: `python3 scripts/screenshots/fixture_server.py --port 8765` (serves `http://127.0.0.1:8765` — a made-up site, nothing leaves this Mac).
3. In the mirror app open Web Studio (⌥⌘R, or **Web Studio** in the rail) and **Send** a GET to `http://127.0.0.1:8765/`.

Put each setting back when you finish.

---

## M1 — Full Keyboard Access

**Setting:** System Settings › Keyboard › Keyboard navigation → on.

Do this in three places: a **split pane** (⌥⌘R then split), the **docked** panel, and a **popped-out** Web Studio window.

1. Tab until the **environment drawer's opener** has focus. Press **Space**: the drawer opens.
2. Press **Esc**: the drawer closes and focus **returns to the opener**.
3. Click into a **terminal** and press **⌘Return**: Web Studio must send **nothing**.
4. Click the **URL field** and press **⌘Return**: it sends **once** (one new row in Request History).

**Pass:** all four hold in all three places. **Result:** PASS — owner, 2026-12-16 ("keyboard works"; steps not itemised)

## M2 — VoiceOver

**Setting:** ⌘F5 turns VoiceOver on (⌘F5 again turns it off).

Make Web Studio **300 pt wide** (drag a split's divider, or dock it at its minimum). On a response with a redirect and an image list (`http://127.0.0.1:8765/` and Extract › Images):

1. Extract footer: **Export** and **Download** buttons are announced by name (not "button").
2. The **note icon** is announced with its note.
3. The **redirect mark** reads "Redirected: the response came from …".
4. The **connection link** reads "Connection …, trusted" or "…, not trusted".
5. **Network** rows read their page and group.
6. Crawl list chips read like "Links, 12, selected".

**Pass:** every item is announced with a sensible name. **Result:** SKIPPED — owner does not use VoiceOver (2026-12-16); not run

## M3 — Increase Contrast

**Setting:** System Settings › Accessibility › Display → Increase contrast → on.

Open Requests and Extract. With **Digital Color Meter** (Utilities) read the foreground and background of **secondary text** (grey captions, the detail line under the status, footer counts). Check **both themes × light and dark**: four combinations.

**Pass:** body text ≥ 4.5:1 in all four. **Result:** SKIPPED — owner does not use Increase Contrast (2026-12-16); not run

## M4 — Scroll bars "Always"

**Setting:** System Settings › Appearance → Show scroll bars → **Always**.

1. Extract › **Links** at **560 × 680**: the list shows **its own** scroll bar and there is **no second, outer** one.
2. Make the pane **420 × 100**: the Extract tab **scrolls as a whole**.

**Pass:** both hold. **Result:** SKIPPED — owner does not use "Always" scroll bars (2026-12-16); not run

---

If anything fails, note the check number and the size or setting you were at; Claude will fix it under this phase and re-run the gate.
