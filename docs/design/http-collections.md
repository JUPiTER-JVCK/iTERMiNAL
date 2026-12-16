# Design: saved `.http` collections and environments

Status: **implemented**, except the API commands (§7). Kept as the design
record; see *What shipped differently* at the end.

## Goal

Save requests by name, group them, and keep them in plain `.http` files that
live in a project's repository and open in other editors. Add environments —
`dev`, `staging`, `prod` — whose `{{variables}}` fill in addresses, headers and
bodies. Secret values stay in the Keychain, never in a file, a snapshot or the
history.

## What exists today

- **The builder** (`HTTPRequestBuilderView`) edits one request: an `HTTPMethod`
  (any RFC 9110 token, not a closed enum), an address, `HTTPHeaderField` rows
  that can be switched off, and a body. **Copy as cURL** and pasting a cURL
  command (`CurlImport`) already convert in both directions.
- **`HTTPDraftStore`** keeps the request being built, per pane, in
  `Application Support/iTERMiNAL/HTTPDrafts/<pane>.json` (mode 0600).
  Anything `HTTPRedaction` would mask is left out: such a header comes back
  empty and switched off, and `leftOut` tells the person.
- **`HTTPHistoryStore`** keeps up to 200 sent requests per pane, one file each,
  with pins. Everything is redacted before writing, and history is left out of
  exported snapshots. `HTTPHistoryEntry`'s own comment already expects this
  design: "no record of which values … came from a saved collection's
  `{{variable}}` — that redaction scheme arrives with collections themselves."
- **`HTTPRedaction`** masks credential headers in full (`Authorization`,
  `Cookie`, …), a list of query parameters by name, and anything else
  `SecretRedactor` recognises.
- **`KeychainStore`** holds the app's secrets under the service
  `com.jupiterjvck.iterminal`. Nothing in it reaches UserDefaults or a snapshot.
- **`JSONPath`** over `JSONValue` already powers Extract's queries.
- **The pane has three modes** — `HTTPPaneMode.request`, `.explore`, `.lookup`.
  The scripting API has no `http.*` commands; `http.sent` is published as an
  event.
- **The file browser's right-click menu** already has per-type entries: Quick
  Look, Analyze Log…, and Markdown preview.

## Approach

### 1. The file format: `.http`, the common subset

Read and write the format that JetBrains' HTTP Client and VS Code's REST Client
share, so a collection works in either:

```http
@baseUrl = https://api.example.com

### List users
# @name listUsers
GET {{baseUrl}}/users?page=1
Accept: application/json

### Create user
POST {{baseUrl}}/users
Content-Type: application/json
Authorization: Bearer {{token}}

{"name": "Ada"}
```

- `###` starts a request. Text after it is the request's name; `# @name x` names
  it too and takes precedence (REST Client).
- A request line is `METHOD URL [HTTP/x]`. Header lines follow, then a blank
  line, then the body. A body of `< ./file.json` reads a file next to the
  `.http` file. That path must stay inside the collection's folder: no `..`
  out of it, and no links followed out of it.
- `#` and `//` lines are comments and are kept.
- `@name = value` lines are file variables.

**Lossless editing.** `HTTPFileParser` produces requests together with the line
ranges they came from. Saving a request changes only that block's lines, so
comments, spacing and anything not understood — a JetBrains `> {% … %}` response
handler, say — come back byte for byte. Anything not understood is shown as a
note on the request ("has a response script, which this app does not run") and
never executed.

Both the parser and the writer are Foundation only. They join the logic check,
with fixtures taken from both editors' documentation and a round-trip test:
parse, save unchanged, and compare the bytes.

### 2. Where collections live

A **collection is a folder** of `.http` files, and the folders shown in the pane
are **bookmarks** to folders the person chose:

- **Open Folder…** in the pane, or **Open in Web Studio** on a `.http` file or
  folder in the file browser (this Mac only: SFTP files are out of v1).
- A default collection, `Application Support/iTERMiNAL/HTTPCollections/`, for
  requests saved before any folder was chosen.
- A bookmark is a path stored in `AppSettings`, like the other per-Mac paths.
  It is **not** in snapshots, since a path names something on one Mac only, as
  with `composerShell`.

The files themselves are the person's own: they are never pruned, never
redacted on save (what is typed is written), and never part of a snapshot.
Secrets stay out of them because of how variables work (§3), not because of
anything done to the file afterwards.

### 3. Environments and variables

Values are looked up in this order:

1. **Request-chain values** (§5), held in memory only.
2. **The chosen environment.**
3. **File variables** (`@name = value`).
4. **Built-ins:** `{{$uuid}}` (also spelled `{{$guid}}`), `{{$timestamp}}`,
   `{{$isoTimestamp}}`, `{{$randomInt min max}}`.

**Environments** are read from `http-client.env.json` in the collection's
folder, which is JetBrains' format, for the non-secret values:

```json
{ "dev":  { "baseUrl": "http://localhost:8080" },
  "prod": { "baseUrl": "https://api.example.com" } }
```

**Secret values never go in that file.** A variable can be marked secret in the
environment editor. Its value is then kept in the Keychain under
`http.env.<collection-id>.<env>.<name>`, and the JSON keeps only the name, with
an empty value (`"token": ""`). The file stays valid for JetBrains, which reads
an empty value as an empty variable, and a teammate who clones the repository
can see which values they have to fill in. Which names are secret is recorded in
the app, with the collection's bookmark, not in the file.

- **A secret is sent only to its own hosts.** Each secret variable carries a
  list of hosts, filled in when it is created from the environment's `baseUrl`.
  A request that would put it in a header, query or body for any other host is
  stopped before sending, with "`token` is only sent to api.example.com". This
  matters because `.http` files arrive from repositories and pull requests: a
  changed `baseUrl` or address should not be enough to carry your token
  somewhere else.
- **No `{{$processEnv}}` or `{{$dotenv}}`.** Both editors have them. Here they
  would let a file from a repository read this Mac's environment and send it to
  any address. They stay unresolved, with a note saying why.
- **`http-client.private.env.json`**, JetBrains' plaintext secrets file, is
  read if it exists, since it is the person's own file. It is never written,
  and the editor offers **Move to Keychain**.
- An unresolved `{{name}}` is shown underlined in the builder and blocks
  sending, with the list of what is missing. It is never sent as literal braces.

The editor is a sheet: environments down the side, a table of name, value
(shown as dots when secret), secret switch and hosts. Changing environment is a
picker in the pane's toolbar, remembered per collection.

### 4. Builder and history with variables

- The builder edits the **template** (`{{baseUrl}}/users`). A line below the
  address shows the resolved address for the chosen environment, with secrets
  masked. The request is resolved only when it is sent.
- **History keeps the template where a value came from a secret.** The
  resolver records which ranges of the sent request came from secret variables,
  and those ranges are written back as `{{token}}` before
  `HTTPHistoryStore.redacted` runs — a deterministic layer on top of the
  best-effort one. Non-secret values are kept resolved, so history still shows
  where a request really went. `HTTPHistoryEntry` gains an optional
  `collectionRequest` (file, name) so an entry can be opened in its file again.
- The same rule applies to the **draft**: a builder holding `{{token}}` saves
  the template, which has nothing to hide, so `leftOut` stops firing for
  requests that use variables.
- **Copy as cURL** offers *as written* (the templates) or *resolved*. Resolved
  copies the real values and says so, because the clipboard is where secrets
  leak from.

### 5. Request chaining (REST Client's syntax)

`{{listUsers.response.body.$.items[0].id}}` and
`{{login.response.headers.X-Token}}` read the latest response of a named request
in the same file, using the existing `JSONPath`. Responses are held in memory
for the pane only and never written. A chain value counts as secret when it
comes from a response header on `HTTPRedaction`'s credential list, or when the
value it replaces would have been redacted.

Running a request that needs another request's response does **not** send that
request first. The builder says "Send `login` first" and offers a button for it.
v1 never sends a request the person did not ask to send.

### 6. Pane UI

Collections go inside **Request**, not into a fourth mode:

- A collapsible **Collections** list on the builder's left, like the history
  list: folders, then files, then requests, each with its method coloured.
  Filter as you type, using the composer's `FuzzyMatcher`.
- Click a request to load it into the builder. A dot shows unsaved changes;
  **⌘S** saves to its file; **Save As…** picks a file, or a new one.
- In history, **Save to Collection…** on an entry. In the builder,
  **Duplicate**, **Rename** and **Delete** (with confirmation, since it removes
  lines from a file the person owns).
- When the file changes on disk (an FSEvents watch on the bookmarked folders),
  the list updates. A request open with unsaved changes asks before reloading.

### 7. API

`http.collections` (list collections and requests) and
`http.send name=… environment=…`, which returns the status, timing and body as
the pane would show them. Secret variables resolve over the API under the same
host rule. Both commands go into `APIRouter.commands` and the README's table,
which `api-lists-check.py` checks.

## Implementation order

1. `HTTPFileParser` / writer (Foundation only), with lossless round-trip checks
   on both editors' examples.
2. Variable resolver: precedence, built-ins, unresolved-name errors, the record
   of secret ranges, the host rule. Logic checks for each.
3. Collections list in Request, bookmarks, ⌘S / Save As, history → collection.
4. Environments: `http-client.env.json`, the Keychain for secrets, the editor
   sheet and the picker.
5. History and draft templating (§4), and *Copy as cURL* in both forms.
6. Request chaining.
7. File browser **Open in Web Studio**; API commands; README (feature
   paragraph, the roadmap item ticked, API table).

## Out of scope for v1

- **Running scripts:** JetBrains' `> {% %}` response handlers and `< {% %}`
  pre-request scripts. They are preserved in the file and never run.
- Importing Insomnia collections. (Postman collections and environments are
  imported since: `HTTP/PostmanImport.swift`, below.)
- **Run all requests in a file** as a test suite, with assertions.
- Collections over SFTP, and sync between Macs. The folder is the unit of
  sharing, and git already shares folders.
- `{{$processEnv}}` and `{{$dotenv}}` (§3). If they are ever added, they should
  ask before each use.

## What shipped differently

- **Saving rewrites only what changed within a request, too.** The request
  line (with its continuation lines), the headers (with comments among them)
  and the body each keep their own lines when they are unchanged, so a request
  saved as it was leaves the file byte for byte the same — a check holds it to
  that. A changed part is written fresh; a comment among changed headers goes
  with them.
- **No FSEvents watch.** The list is read when it appears, after every save,
  and on its refresh button. ⌘S reads the file again first and finds the
  request by its place and name; if it is gone, nothing is written and the
  builder says so, which covers the case the watch was for.
- **Not built yet:** the `http.collections` / `http.send` API commands (§7),
  `collectionRequest` on history entries (§4), Rename and Duplicate (a rename is
  an edit to the file; Save to Collection… makes a copy), and fuzzy filtering —
  the list's filter is plain text, like the Task manager's.
- **Header rows switched off are not written**, since a `.http` file has no way
  to keep one off; saving says so when it happens.
- **`< ./file` sends a text file of up to 1 MB.** `HTTPRequestSpec` carries a
  string body, so a binary file is refused with the reason rather than mangled.
- **Values from `http-client.private.env.json` are secrets with no hosts** until
  hosts are set in the environment editor, so the first request that uses one
  says where to add a host. **Move to Keychain** copies the value; the app never
  writes the private file, so taking it out of there is left to the person.
- **A chained value is a secret when it looks like one** — a header
  `HTTPRedaction` masks whole, or a value `SecretRedactor` would mask — and may
  then go back only to the host it came from.
- **⌘S works only while Web Studio has focus**, not window-wide as
  ⌘Return does: the #HEX panel saves with ⌘S too, and a window-wide key would
  take it from #HEX whenever an HTTP pane was on screen (the logic check's
  shortcut list caught this). **Save** is also in the toolbar, beside the open
  request's name, and in the … menu. With nothing open from a collection it opens
  Save to Collection….
- Which environment a collection uses, the list of folders, and which variables
  are secret (with their hosts) are kept in user defaults, on this Mac, and not
  in snapshots.
- **Postman import came later**, in `HTTP/PostmanImport.swift` (Foundation only,
  in the logic check) and the collections column's **Import…**. A collection
  becomes one `.http` file; an environment goes through `HTTPCollections.set`, so
  its secrets take the same Keychain-and-hosts path as one typed in the editor. A
  credential the collection held as plain text is never written to the file: it
  becomes a `{{placeholder}}` with a note. Each request is written, read back with
  `HTTPFile`, and kept only if it reads back the same.

## Web Studio naming (Phase 11)

The pane is **Web Studio** and its library lists **Collections**, **Request
History** and **Browser Visits** (the stored values `collections`, `history` and
`cache` are unchanged). Every route that would replace the builder — a Browser
visit, a network entry, a cURL paste, Extract's Load and Fetch, the file browser's
**Open in Web Studio** — asks first when the builder holds unsent work, and a load
never sends.
