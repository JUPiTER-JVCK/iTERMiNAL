# O2 — Authorization editor: security design and plan (for owner approval)

## Approval
Design approved by the owner in their main chat, 2026-12-16: "i approve o2 design" (relayed by the top session). This approves the design only, not the code, a push, a PR or `ui-qa/capture.sh`. Earlier relayed "Approved, continue" messages were not the owner's own and are not cited. One implementation deviation from this text: redirects also require the request's own scheme and port (A75).

## Context
IMPLEMENTATION_PLAN item 10.2 / VALIDATION V44. Gate: "introduce Auth tab only after security review". This document is that review plus the build plan. Branch `feature/web-studio-auth` (from `origin/main` = `806dfd7`, done). No code, no placeholder UI until the design is approved. One phase; stop for approval at the end. Copy this file to `docs/development/web-studio/O2_AUTH_PLAN.md` in the docs commit.

Owner decisions (AskUserQuestion, this session):
1. **Reference only.** The editor never has a secret field. It picks an existing *secret variable* of the pane's collection/environment. Secrets are created in the existing `HTTPEnvironmentEditorSheet` (Keychain value + host list). Needs a collection.
2. **Header only.** API Key in the query string is **out of scope** (see Deferred).
3. **Block + ask** on conflicts: never overwrite a user-authored row.
4. **Persist scheme + variable names only**: optional field in the pane draft; `.http` save writes an unresolved `{{var}}` header row. Archive and `.http`/env formats unchanged.

## What exists today (read at `806dfd7`; this is what we reuse, not rebuild)
- Secrets: `HTTPCollections.secrets` (`httpSecretVariables`, UserDefaults: names + allowed hosts, **no values**); values in Keychain via `KeychainStore` under `HTTPEnvironmentFile.keychainAccount(collection:environment:name:)`. `HTTPCollections.context(collection:file:responses:)` loads them as `HTTPTemplate.Value(text, secretHosts:)`.
- Preparation: `HTTPClientModel.prepared()` (HTTPClientPane.swift ~313) → `HTTPTemplate.resolve` (HTTPTemplate.swift ~299) fills `{{vars}}`, tags secret runs, **refuses the request unless the URL host is in every secret's host list** (`Problem.secretHost`), and returns `ResolvedRequest{spec, masked, secrets}`. `masked` writes secrets back as `{{name}}`; history gets `masked`, `send` gets `spec`.
- Persistence redaction: `HTTPRedaction` (Authorization/Proxy-Authorization/Cookie masked whole; URL query by name), `HTTPHistoryStore.redacted`, `HTTPDraftStore.prepared` (credential-looking header → empty, switched off, `leftOut`), A57 (`loadFromHistory` switches masked rows off).
- Redirects: `SizeLimitingRedirectRunner` (HTTPRequestExecutor.swift ~346): http only to loopback; strips `Authorization`/`Proxy-Authorization`/`Cookie` on origin change; `execute(... followRedirectTo:)` already exists and hands the 3xx back when it says no.
- Exports: `curlCommand(filledIn:)`, `codeSnippet(_:filledIn:)` (HTTPClientPane ~377): "as written" uses `builderSpec`, "filled in" uses `prepared()` and says secrets are on the clipboard.
- Archive (`WorkspaceArchive`): only the nine HTTP *settings*; no history, drafts, collections, or secrets. Local API `http.sent` event: URL redacted, no headers.
- Precedent for auth-as-template: `PostmanImport` already maps Bearer/Basic/API key to `{{variable}}` placeholders and never imports literals.

## Design

### 1. Model: `HTTPAuth` (new, Foundation-only, pure)
```
struct HTTPAuth: Codable, Equatable { var scheme: Scheme }   // names only, never values
enum Scheme: Codable, Equatable {
  case none
  case basic(username: String /*var name*/, password: String /*var name*/)
  case bearer(token: String)
  case apiKeyHeader(headerName: String, key: String)
}
```
Variable fields hold a **variable name** (`token`), validated as an identifier; a value that is not a name (spaces, `{{`, looks like a secret per `SecretRedactor`) is rejected in the model, not just the view, so a pasted token can't be stored. `Codable` is hand-written with `decodeIfPresent` like `HTTPDraft`.
Pure functions (all unit-checked): `templateRow(for:) -> HTTPHeaderField?`, `conflicts(with rows:, url:) -> [Conflict]`, `describe(_:) -> String` (UI/VO text, never a value), `validate(name:)`.

### 2. Generated, never stored as rows
Auth does **not** add rows to `headerFields`. It is a separate pane property `auth: HTTPAuth` and is merged only inside `prepared()`:
- `raw = builderSpec` + the generated template row (`Authorization: Bearer {{token}}`, or `<Header>: {{key}}`).
- Because the row is a normal template it flows through the existing `HTTPTemplate.resolve`: same lookup, same **host check**, same `masked` copy. No new resolution or host code.
- Basic: the value must be base64 of resolved text, which a template cannot do. `HTTPAuth.basicRow(resolving:)` runs `HTTPTemplate.resolve` on a synthetic spec whose `Authorization` value is `{{user}}:{{pass}}` (inheriting host check and secret tagging), then base64s `.text` and keeps the secret set. Masked copy: `Basic {{user}}:{{pass}}`.
- Result: "removing generated auth" = setting scheme `none`. User-authored rows are never read for removal and never modified.

### 3. Manual Authorization / API-key fields and duplicates
Conflict = any **enabled** row with non-empty name equal (case-insensitive) to the generated header name (`Authorization` for Basic/Bearer; the chosen name for API key); also a URL with userinfo (`user:pass@`) for Basic/Bearer (URLSession turns that into Basic auth).
- Selecting a scheme **changes nothing** in rows. If a conflict exists the editor shows "Conflicts with your Authorization row" with two plain actions: *Open the row* (focus) and *Use No Auth*. No "replace".
- `send`, copy-resolved and copy-code **refuse** with a note while a conflict exists (`builderNote = "Not sent. …"`), exactly like unresolved variables do today. Never send both.
- Re-checked **after** resolution (a row named `{{h}}` that resolves to `Authorization`) and re-evaluated live whenever rows change, a cURL import/paste lands, or a history/draft restore lands (these can introduce a manual row after auth was chosen).
- Disabled rows are not conflicts (they aren't sent) and are shown as such.
- A literal credential typed in a manual row is unchanged existing behavior (still stripped from drafts, masked in history); the editor adds a hint pointing to a secret variable instead.

### 4. Where each secret lives
- **Value:** Keychain only, via the existing `HTTPCollections.setVariable(... secret:)` flow, service `com.jupiterjvck.iterminal` (mirror renames it to `…uiqa`).
- **Names + allowed hosts:** existing `httpSecretVariables` (no values). **Auth config** (scheme + variable names): pane draft only. Nothing new in `AppSettings`, `UserDefaults`, archive, collections, `.http`, env files.
- **In memory:** resolved values exist only in the `HTTPRequestSpec` handed to `execute` and in `URLRequest`. The auth editor and `HTTPAuth` hold names only.
- The editor lists only variables where `HTTPCollections.secretHosts(...) != nil`, shows each with its host list, and a missing value / empty host list as a problem ("no host yet — add one in the environment"). Choosing a non-secret variable is not offered (a plain variable would bypass host restriction). If no collection is bound, the editor shows an inert explanation and an "Open Collections" action; no field.

### 5. Redirect and host restrictions
- Host check: the existing `Problem.secretHost` (first URL host must be in every used secret's list). Unchanged.
- **New, auth only:** a send that carries generated auth passes `followRedirectTo` = target host ∈ ∩ of that request's secrets' host lists (https; http only loopback as today). Otherwise the 3xx is handed back with the existing redirect banner. This closes the one gap the executor can't: it strips `Authorization` cross-origin but would forward a custom API-key header to any redirect target. No executor change; `prepared()` returns the secret host set and `send` builds the closure.
- Plain http to non-loopback stays blocked by `execute` before any header is built.
- Not widened: manually written secret rows keep today's redirect behavior (proposed as a separate follow-up, not done here).

### 6. Resolved vs unresolved copy/export
| Action | Output |
|---|---|
| Copy as cURL / Copy as Code, **as written** | builder rows + generated *template* row: `Authorization: Bearer {{token}}` / `X-API-Key: {{key}}`; Basic as `-u '{{user}}:{{pass}}'` in cURL and the placeholder header in code. Contains no value. |
| Copy …, **filled in** | via `prepared()`; includes the real value; existing note, strengthened to name the scheme: "Copied with its credentials filled in. The clipboard now holds the secret." Explicit menu item only; never default; refused on conflict/missing/host mismatch. |
| Save to collection (`.http`) | Bearer / API-key: unresolved `{{var}}` header row written (format unchanged, same as a hand-written file). **Basic: not written** (a `.http` file can't express base64-of-variables in this app's format); the save note says so. |
| Open a `.http` file with such a row | An ordinary user-authored row (not auto-converted to auth config). |
| Local API `http.sent` | Unchanged: method, redacted URL, status. |

### 7. Redaction in each store
History: `keep` (masked) contains the template row; `HTTPRedaction` still masks `Authorization` whole; `X-API-Key: {{key}}` stays a placeholder (no value to leak). Draft: `auth` stores names only; `HTTPDraftStore.prepared` is extended to **reject** an auth whose variable-name field fails validation (drops it, sets `leftOut`). Archive: no change, asserted by the existing "nine keys" test. Logs/Activity Log: `recordHTTP` records timing only; no URL/header.

### 8. Not silently overwriting credentials
No code path writes to `headerFields`, a Keychain item, or a collection variable as a side effect of choosing a scheme. Creating/changing a secret happens only in the environment editor sheet (existing explicit Save). Scheme changes are undoable-by-selecting-No-Auth and never delete a variable or its Keychain value.

## Threat model
Assets: credential values; the host(s) they may reach. Adversaries: (A) a pulled `.http`/collection or imported Postman/cURL that changes the URL to an attacker host; (B) a malicious/compromised server issuing redirects; (C) other local readers of disk (backups, sync, screenshots) and of the clipboard; (D) the AI/assistant/API consumers; (E) the owner's own mistakes (duplicate header, pasted token). Out of scope: malware with Keychain access, a server echoing credentials in its own response body, and a user who deliberately copies "filled in".
Mitigations map to: A → host list check (existing) + conflict refusal; B → `followRedirectTo` + existing strip + same-origin rules; C → Keychain only, names-only drafts, masked history, explicit-only filled-in copy; D → AI path already runs `SecretRedactor`/`redactedURL` and never receives headers; E → name validation, conflict block, hints.

## Leak-surface table and the test for each (synthetic secret `S3CR3T-<random>` in all tests; Keychain redirected to the mirror's `.uiqa` service)
| Representation | Expected | Test |
|---|---|---|
| UserDefaults / `AppSettings` | no `S3CR3T` anywhere; no new key | dump suite domain after set+send; assert absent; key set equals pre-change |
| History files (`HTTPHistoryStore`) | template/mask only | send via loopback fixture; read every file under the redirected root |
| Drafts (`HTTPDraftStore`) | names only; invalid name rejected | save/load draft; grep file; feed a pasted token as a variable name → rejected + `leftOut` |
| Collections / `.http` / env files | `{{var}}` row only (Bearer/API key); Basic omitted; no value | save request, read file bytes |
| Workspace archive (export/import) | unchanged; nine HTTP keys | existing archive test + grep exported JSON |
| Copy cURL/Code as written | no value | pure + model test with secret set |
| Copy cURL/Code filled in | value present **only** here; note shown; refused on conflict/host mismatch/missing | model test |
| Activity Log / `networkInspector.history` | no value/URL | record after send; grep entries |
| Network Activity (Browser log) / `http.sent` event | no value | capture event payload; assert redacted |
| App logs / `NSLog` | none | grep captured log lines in test; code review: no new `NSLog`/`print` |
| Clipboard | only on filled-in copy | pasteboard spy before/after other actions |
| Screenshots / ui-qa fixtures | no real secret; scenes use synthetic names | fixture scenes only reference variable names; grep PNG-producing fixture text; `check_frames.py` |
| AI/assistant context | none | `AIExtraction` page context + request preview built after an authed send; assert absent |
| Pane identity / process memory | resolved value exists only in the request spec | reviewer inspection; no stored property of type String holding a value (code check) |
| Response echo (server returns header) | out of scope, documented | note in report |

## Files
**New**
1. `Sources/iTERMiNAL/Panels/WebStudio/Requests/HTTPAuth.swift` — Foundation-only model + pure functions above (added to the `swiftc` list in build.yml "Check input logic").
2. `Sources/iTERMiNAL/Panels/WebStudio/Requests/HTTPAuthEditorView.swift` — SwiftUI Auth section (created only in the commit that completes it).
3. `Tests/Networking/WebStudioAuthTests.swift`.
4. `docs/development/web-studio/O2_AUTH_PLAN.md` (this file).

**Changed**
- `HTTPClientPane.swift`: `@Published var auth` (pane-owned), `prepared()` merges the generated row and returns the secret hosts; `send` passes `followRedirectTo`; copy/export notes; `builderState`/draft save+restore include `auth`; conflict recheck on load/paste/import.
- `HTTP/HTTPDraft.swift`: optional `auth` (decodeIfPresent), validation in `HTTPDraftStore.prepared`.
- `HTTPRequestBuilderView.swift`: add the Auth section in the same way O1 added Params (O1's branch used a section in the builder's `ScrollView`, not a tab strip; re-check on `main` before building).
- `scripts/input-logic-check/main.swift` (+ `checkHTTPAuth()`), `.github/workflows/build.yml`, `ui-qa/Snapshots.swift` (scenes below).
- Docs: PROGRESS (O2 row + report), VALIDATION (V44), DEPENDENCIES (auth ↔ `HTTPCollections.secrets`, `KeychainStore`, `HTTPTemplate`, `HTTPDraft`; no new §2 key), DECISIONS (the four decisions above + redirect rule).

**Not touched:** `HTTPRequestExecutor.swift`, `HTTPTemplate.swift` (reused as is), `HTTPFile`/env formats, `WorkspaceArchive`, `AppSettings`, any raw ID/key or persisted enum rawValue.

## Verification (every command run in this session and quoted in PROGRESS)
1. Build real tree: `xcodegen generate && xcodebuild -project iTERMiNAL.xcodeproj -scheme iTERMiNAL -configuration Debug -destination 'platform=macOS' ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO build`; confirm `Resources/Info.plist` unstaged; stage by name.
2. Pure checks: swiftc list from build.yml + `HTTPAuth.swift`: name validation, conflict detection (case, disabled, userinfo, resolved-name), template rows, Basic base64 vector, codable round-trip and decode of old drafts without `auth`.
3. Unit tests in the mirror only: `ui-qa/mirror.sh "$PWD" /tmp/ws-o2`, then `xcodebuild … -skip-testing:UIQATests test` there. Tests: every leak-table row; **counts are 0** (counting loopback server: requests/probes after navigation to the Auth section, onAppear (NSHostingView), resize 360/520/640, restore, editing/selecting a scheme, copy as written); exactly 1 request after an explicit Send; host-mismatch → 0 requests; redirect to non-listed host → 1 request, 3xx returned, **0 requests reach the second server**; redirect to a listed host with API-key header → forwarded; `Authorization` stripped cross-origin (existing). Keychain item untouched by scheme changes (counting `KeychainStore` writes = 0). Pane/model identity: `ObjectIdentifier` of builder model, `networkInspector`, `explorer` unchanged; two panes keep separate `auth`.
4. Keyboard/accessibility: Tab order scheme → variable pickers → conflict actions; Space/Return activate; every control named; state by text + labeled symbol, not colour; VoiceOver text never speaks a value; Auth heading `.isHeader`. `check_frames.py` unnamed = 0.
5. `web-studio-reviewer` subagent on `git diff 806dfd7..HEAD`; fix or record.
6. UI gate: warn the owner and get a go-ahead before `ui-qa/capture.sh`; scenes `http-auth-none`, `-bearer`, `-conflict`, `-no-collection`, light/dark, widths 360/640. If declined: record NOT RUN.
7. Manual (owner): real Keychain secret against a real endpoint, confirm `Authorization` is absent in History/draft files, redirect banner, copy prompts.
8. Docs with exact evidence; stop for approval. No push without PROGRESS-recorded authorization; no merge.

## Deferred / not doing
API key in query (needs a sent-URL masking layer for `lastRequestedURL`, `finalURL`, Connection tab, redirect banner, extraction, clipboard URL; propose as O2b); OAuth/Digest/AWS; secret entry inside the Auth tab; Basic in `.http`; applying the redirect allow-list to manually written secret rows; scrubbing credentials a server echoes in a response.

## Open items for the owner
- Basic is omitted from `.http` saves (recommended) vs writing a JetBrains-style `Authorization: Basic {{user}} {{pass}}` (would need executor/template support).
- Auth section vs tab: follows O1's section-in-builder pattern (recommended) unless you want a literal tab strip.
