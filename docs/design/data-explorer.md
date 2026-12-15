# Design: the Data panel (JSON, YAML, TOML)

Status: **implemented**. Kept as the design record; see *What shipped
differently* at the end.

## Goal

A panel for reading structured text: paste it, drop a file on it, or send it
from a response, a terminal selection or a file. It shows the data as a tree
you can fold, with a query box, the path of whatever is selected, and a
conversion to the other formats. It reads JSON (and JSON Lines), YAML and
TOML. Nothing is sent anywhere, and nothing it reads is run.

## What exists today

- **`JSONValue`** (`HTTP/JSONValue.swift`) is a JSON parser that keeps key
  order and numbers exactly as written (a 20-digit ID stays whole). It has a
  nesting limit (`maxDepth = 200`), error positions as byte offsets, and
  `pretty(indent:)`. It is in the logic check.
- **`JSONPath`** over `JSONValue`: members, wildcards, slices, unions,
  recursive descent and filters (`[?(@.price < 10)]`). Extract's query box
  (`ExtractQuery`) uses it alongside CSS, XPath (`XPathLite` over `XMLTree`)
  and regular expressions.
- **The #HEX panel's Structure tree** (`StructureTreeView`, laid out by
  `StructureOutline`) already solves a big tree in a view. A level lists only a
  page of children until asked for more, the tree is flattened into lines in a
  lazy stack, and the line arithmetic is checked off a Mac. A tree with a
  hundred thousand children costs only the lines on screen.
- **The terminal's right-click menu** leads with what can be done with the
  selected text (open a web address, reveal a path, **Explain Selection**).
- **The file browser's right-click menu** has per-type entries (Quick Look,
  Analyze Log…, Markdown preview).
- **Bytes** has a *Data formats* group of small converters. They are live
  as you type, but each is one card, not a work area.
- There is **no YAML or TOML parser** in the app.

## Approach

### 1. A panel, not a Byte Tool

A tree with a query box and a source pane needs room to work in, so this is a
panel: `SidePanel.data`, titled **Data**, with a rail item, a default dock size,
a Settings → Panels page and an entry in the panels menu and the command
palette. It has no default shortcut in v1. One can be added later, with
`ShortcutCatalog` and the README's table updated together.

Layout, top to bottom:
- A header with the format (detected, and changeable), size, and node count.
- **Tree | Source** as a segmented switch. With enough width, both sit side by
  side.
- The query bar.
- A status line with the selected node's path, plus **Copy path** and **Copy
  value**.

### 2. One model for three formats: `DataNode`

```swift
indirect enum DataNode {
    case object([(key: String, value: DataNode)])   // order kept
    case array([DataNode])
    case string(String)
    case number(String)                             // as written
    case bool(Bool)
    case null
    case dateTime(String, kind: DateTimeKind)       // TOML's four kinds; YAML timestamps
}
```

Each node also keeps the **byte range it came from** in the source. Then
selecting a node highlights its text in the Source view, and clicking in Source
selects its node — the same two-way link the #HEX panel has between dump and
structure.

- **JSON** (and **JSON Lines**, one value per line, shown as a top-level array
  with line numbers): a position-recording mode for `JSONValue`'s reader.
  It is the same parser with the same limits, plus ranges, so there aren't two
  JSON parsers to keep in step.
- **TOML 1.0**: a complete parser — tables, inline tables, arrays of tables,
  dotted keys, all string forms, integers in every base, floats including
  `inf`/`nan`, the four date-time kinds. Redefining a key is reported as an
  error with its line, as the spec requires.
- **YAML 1.2, core schema, the parts configuration files use:** block and flow
  mappings and sequences; plain, quoted, literal (`|`) and folded (`>`)
  scalars with chomping indicators; comments; several documents (`---`),
  shown as a top-level array; anchors and aliases; merge keys (`<<`). Tags are
  shown, not interpreted: `!!binary` and custom tags such as `!Ref` keep their
  text and carry the tag as a label. Anything outside this subset is reported
  with its line ("complex mapping keys are not read"), never misread.

All three parsers are Foundation only, live in `Data/`, and join the logic
check. Fixtures come from each spec's own examples, plus a corpus of real files
(a GitHub Actions workflow, a Compose file, a Kubernetes manifest, `Cargo.toml`,
`pyproject.toml`).

### 3. Limits, because input is untrusted

Anything pasted or piped in could have been written to cause harm:

- **Alias expansion** (YAML's "billion laughs"): aliases are *not* copied when
  the file is parsed. A node points to its anchor, and the tree shows it as
  `*name → …`, expanded only on demand. Conversion, queries and copying, which
  do need the expanded tree, stop at **1,000,000 nodes**, with a message.
- **Depth:** `JSONValue.maxDepth` (200) for every format, applied in the
  parsers so a deep file can't exhaust the stack.
- **Size:** up to 50 MB of text, parsed off the main thread with a progress line
  and cancellable. Larger files are refused with a pointer to `jq` and the
  #HEX panel.
- **Patterns** in filters use `JSONPath`'s own comparison operators. There is no
  regex in filters in v1.

### 4. Tree

- One row per node: a disclosure triangle, the key (or `[index]`), a type badge,
  and either the value (strings quoted and cut at one line) or a child count
  (`{12}`, `[340]`).
- Children are paged as `StructureOutline` pages them, with a "show 200 more"
  line, so a 100,000-item array opens instantly.
- ⌥-click expands or collapses everything below a node. Arrow keys work the
  way they do in an outline view.
- **A filter field** above the tree keeps only rows whose key or value contains
  the text, plus their ancestors (`FuzzyMatcher` is not used here: in data, a
  near-miss is noise).

### 5. Query

`JSONPath` works on `DataNode` through a conversion to `JSONValue`. Date-times
become strings, and anchors are expanded within the §3 cap. The query bar
takes a JSONPath, highlights the matches in the tree, lists them with their
paths, and offers **Copy all** (as JSON) and **Open as new document**.

The examples shown under the bar match the data: `$..name`, `$.items[?(@.enabled)]`,
`$.jobs.*.runs-on` for a workflow file. `jq` syntax is not reimplemented. The
footer has a **Copy as `jq`** line (for paths only, where the translation is
exact) for running it in a terminal instead.

### 6. Convert and format

- **Format:** pretty with 2 or 4 spaces, or compact (JSON); TOML and YAML
  re-emitted in a canonical style.
- **Convert to** JSON, YAML or TOML, into a new document so the original stays.
  Conversions that lose something say what they lost: TOML has no null, YAML
  comments don't survive into JSON, TOML needs a table at the top, and
  date-times become strings in JSON.
- **Save As…** next to a file it came from, or anywhere. The panel never writes
  over a file it was given.

### 7. Ways in

| From | How |
| --- | --- |
| Paste, or drop a file | The panel's own empty state |
| HTTP response | **Inspect Data** beside the response tabs (or in its Actions menu), for any JSON / YAML / TOML response |
| Terminal selection | **Open in Data** in the right-click menu, when the selection parses as one of the formats |
| File browser | **Open in Data** for `.json`, `.jsonl`, `.ndjson`, `.yaml`, `.yml`, `.toml` (local files) |
| Containers panel | **Inspect** (see `containers-panel.md`) |
| Scripting API | `data.open text=…` or `data.open path=…`. `iterminalctl` reads no argument from stdin today; teaching it `text=-` would make `cmd \| iterminalctl data.open text=-` work, as a small change of its own |

Documents are kept **in memory** as tabs inside the panel (at most 10, oldest
closed first), and only for the session. They are never written to disk except
by **Save As…**, and never put in a snapshot. A pasted API response is the kind
of content the app already keeps out of snapshots (transcripts, HTTP history),
and this panel has no reason to keep it even locally.

## Implementation order

1. `DataNode` + JSON with ranges (a mode of `JSONValue`'s reader); tree view on
   `StructureOutline`-style paging; paste and drop.
2. Query through `JSONPath`; path of the selection; copy.
3. TOML parser with spec fixtures.
4. YAML subset parser with spec and real-file fixtures; anchors by reference;
   the node cap.
5. Convert and format; Save As; Source view with the two-way link.
6. Ways in: HTTP response, terminal selection, file browser, `data.open`
   (README API table updated, as `api-lists-check.py` requires).
7. README paragraph and screenshot scene.

## Out of scope for v1

- Editing values in the tree. Editing the Source text and parsing again is
  allowed; that is the editor.
- JSON Schema validation, and a schema-aware tree (Compose or Kubernetes field
  docs).
- XML: Extract already reads it with `XMLTree` and XPath. Bringing that tree
  in is a later step.
- `jq`'s language, and JSONPath functions (`length()`, `match()`).
- Diffing two documents. That belongs with the diff viewer idea, which has its
  own design.

## What shipped differently

- **JSON has a reader of its own here** (`JSONReader`), not a mode of
  `JSONValue`'s: the same rules — numbers as written, the same depth limit — and
  a byte range for every value, without touching the reader Extract depends on.
- **YAML is typed by the core schema exactly**, so YAML 1.1's `yes`/`no`/`on`/
  `off` booleans and its timestamps are strings, as YAML 1.2 has them; dates are
  `DataNode.Value.dateTime` only in TOML.
- **A flow collection's nodes share its range**: the source view selects the
  whole `[…]` or `{…}` for a value inside one.
- **Conversion checks are round trips**: JSON, YAML and TOML samples are written
  out and read back to the same value in the logic check. YAML is written in
  block style with a literal block for multi-line strings; TOML puts plain keys
  first, then `[tables]`, then `[[arrays of tables]]`.
- **"Inspect Data" on an HTTP response** goes by its `Content-Type` (JSON, JSON
  Lines, YAML, TOML); on a terminal selection, by whether it parses as an object
  or a list in some format (`DataParsing.structuredFormat`), at most a megabyte.
- **The source view shows at most 5 MB of text**; the tree has all of a document
  up to the 50 MB limit.
- `iterminalctl` still reads nothing from stdin, so `data.open` takes `text=` or
  `path=`; `text=-` is left for a change to the CLI of its own.

