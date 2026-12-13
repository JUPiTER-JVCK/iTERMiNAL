import SwiftUI
import AppKit

/// How the bytes are shown: written in a base, as the bits in them, beside the fields
/// the file's format says they make up, as a map of what kind of bytes are where, or as
/// the files found inside the file.
enum BytesMode: String, CaseIterable, Hashable {
    case hex, bits, structure, map, files, strings, compare, bookmarks
}

/// Where the Strings outlook has got to with the open file.
enum StringsState {
    case idle
    case scanning(Double)
    case ready(StringScan)
}

/// Where a comparison with another file has got to.
enum CompareState {
    case idle
    case comparing(Double)
    case ready(ByteComparison)
    case failed(String)
}

/// Where the Map's picture of byte pairs has got to.
enum DigramState {
    case idle
    case counting(Double)
    case ready(DigramCounts, CGImage?)
}

/// The hashes of the bytes that were selected when they were asked for.
struct SelectionHashes: Equatable {
    struct Line: Equatable, Identifiable {
        let title: String
        let value: String
        var id: String { title }
    }

    let range: Range<Int64>
    let lines: [Line]
}

/// Where the Files outlook has got to with the open file.
enum EmbeddedFilesState {
    case idle
    /// Looking through the file, this far along: 0 to 1.
    case scanning(Double)
    case ready(EmbeddedScan)
}

/// Where the Structure outlook has got to with the open file.
enum StructureState {
    case idle
    case parsing
    case ready(StructureResult)
}

/// Where the Map outlook has got to with the open file.
enum MapState {
    case idle
    /// Reading the file, this far along: 0 to 1.
    case analysing(Double)
    case ready(ByteMapResult)
}

/// What the Map outlook shows: what the pass over the file found, and the picture made from it,
/// in each of the ways it can be coloured.
struct ByteMapResult {
    let analysis: ByteMapAnalysis
    let byteClassImage: CGImage?
    let entropyImage: CGImage?

    func image(for coloring: ByteMapColoring) -> CGImage? {
        switch coloring {
        case .byteClass: return byteClassImage
        case .entropy: return entropyImage
        }
    }
}

/// A request to scroll the Structure tree to a field.
struct StructureScrollRequest: Equatable {
    let id = UUID()
    let nodeID: String
}

/// A file the panel was asked to open and would not, and why.
struct BytesRefusal: Equatable {
    let name: String
    let why: BytesFilePolicy.Refusal

    var message: String { BytesFilePolicy.message(why, name: name) }
    var isProblem: Bool { BytesFilePolicy.isProblem(why) }
}

/// A request to bring a byte into view: from "Go to offset", or from opening a file.
/// Each is its own, even for the same offset, so asking again scrolls again.
struct BytesRevealRequest: Equatable {
    let id = UUID()
    let offset: Int64
    /// Put it in the middle if it is out of sight, rather than at the nearest edge.
    let centered: Bool
}

/// The #HEX panel's state: the file being looked at, what is selected in it, and
/// how it is shown.
///
/// Held by `WorkspaceStore` for as long as the app runs, like the Notes and the
/// HTTP client's, so closing the panel puts it away without letting go of the file.
/// Not `@MainActor`, for the same reason `HTTPClientModel` is not: it is read from
/// code that is not.
///
/// Nothing is read until a file is opened, and opening one reads none of it: the
/// grid asks for the few rows it is drawing.
final class BytesViewerModel: ObservableObject {
    private let persistsMode: Bool

    init(persistsMode: Bool = true) {
        self.persistsMode = persistsMode
    }
    /// The file shown, or nil when there is none.
    @Published private(set) var fileURL: URL?
    /// Its bytes, with any edits over them. A value, so a change to it publishes.
    @Published private(set) var buffer: ByteEditBuffer?
    /// What the last file offered to the panel was refused for. Shown in place of
    /// the empty state, or over a file that is open without closing it.
    @Published private(set) var refusal: BytesRefusal?
    @Published private(set) var selection: ByteSelection? {
        didSet {
            // A half-typed byte belongs to where the cursor was when its first digit went in.
            if selection != typingCursor { typing.forget() }
            syncBitColumn()
        }
    }
    /// In the Bits outlook, which of the eight digits of the cursor's cell the next 0 or 1 sets (0 the highest bit).
    @Published private(set) var bitColumn = 0
    @Published private(set) var reveal: BytesRevealRequest?
    /// A line to say something to the person: a go-to that found nothing, a copy
    /// that was too big.
    @Published private(set) var notice: String?
    @Published var goToText = ""

    // MARK: Editing

    /// Whether the file can be changed and saved: it can be written, and so can the folder it is in, where a
    /// save makes its new file before swapping it in.
    @Published private(set) var isWritable = false
    /// Why not, when it cannot: for the Read-only badge, and for a key typed all the same.
    @Published private(set) var readOnlyReason: String?
    /// Overwrite changes bytes where they are; Insert puts bytes in and takes them out, and moves what follows.
    @Published var editMode: ByteTyping.Mode = .overwrite {
        didSet {
            typing.mode = editMode
            typing.forget()
            syncBitColumn()
        }
    }
    /// Leave the file as it was beside the new one, as `name.bak`, when saving.
    @Published var keepsBackup: Bool = BytesViewerModel.storedFlag("bytes.keepsBackup", default: true) {
        didSet { UserDefaults.standard.set(keepsBackup, forKey: "bytes.keepsBackup") }
    }
    @Published private(set) var isSaving = false
    /// What the last save did, until the next edit.
    @Published private(set) var savedNote: String?
    private var typing = ByteTyping()
    /// Where typing left the cursor, so that moving it somewhere else can be told from typing.
    private var typingCursor: ByteSelection?
    private var reparseWork: DispatchWorkItem?

    var isDirty: Bool { buffer?.isDirty ?? false }
    var canUndo: Bool { buffer?.canUndo ?? false }
    var canRedo: Bool { buffer?.canRedo ?? false }

    // MARK: Find

    /// What the find bar looks for.
    enum FindKind: String, CaseIterable {
        case hex
        case text
        case number
    }

    /// For a number: the type it is stored as, its byte order, and whether it is only looked for where a value of
    /// the type would be aligned.
    @Published var findNumberKind: NumberQuery.Kind = NumberQuery.Kind(rawValue: UserDefaults.standard.string(forKey: "bytes.findNumberKind") ?? "") ?? .int32 {
        didSet {
            UserDefaults.standard.set(findNumberKind.rawValue, forKey: "bytes.findNumberKind")
            findStatus = nil
            lastMatch = nil
        }
    }
    @Published var findNumberBigEndian: Bool = BytesViewerModel.storedFlag("bytes.findNumberBigEndian", default: false) {
        didSet { UserDefaults.standard.set(findNumberBigEndian, forKey: "bytes.findNumberBigEndian") }
    }
    @Published var findNumberAligned: Bool = BytesViewerModel.storedFlag("bytes.findNumberAligned", default: false) {
        didSet { UserDefaults.standard.set(findNumberAligned, forKey: "bytes.findNumberAligned") }
    }

    @Published private(set) var showsFind = false
    /// What is typed in the find bar: bytes as hex ("DE AD ?? EF") or text, by `findKind`.
    @Published var findText = "" {
        didSet {
            guard findText != oldValue else { return }
            findStatus = nil
            lastMatch = nil
        }
    }
    @Published var findKind: FindKind = BytesViewerModel.storedFindKind() {
        didSet {
            UserDefaults.standard.set(findKind.rawValue, forKey: "bytes.findKind")
            findStatus = nil
            lastMatch = nil
        }
    }
    /// For text: A to Z match in either case.
    @Published var findIgnoresCase: Bool = BytesViewerModel.storedFlag("bytes.findIgnoresCase", default: true) {
        didSet { UserDefaults.standard.set(findIgnoresCase, forKey: "bytes.findIgnoresCase") }
    }
    /// For text: the bytes it is looked for as.
    @Published var findEncoding: SearchPattern.TextEncoding = BytesViewerModel.storedFindEncoding() {
        didSet {
            UserDefaults.standard.set(findEncoding.rawValue, forKey: "bytes.findEncoding")
            findStatus = nil
            lastMatch = nil
        }
    }
    /// What the last search found, or why it did not.
    @Published private(set) var findStatus: String?
    /// How far through the file a search that is under way has got, from 0 to 1.
    @Published private(set) var findProgress: Double?
    private var findCancellation: ParseCancellation?
    /// The bytes the last search found, so that "next" goes past them and not onto them again.
    private var lastMatch: Range<Int64>?

    // MARK: Structure

    /// The file taken apart by the parser that knows its format, made in the background.
    @Published private(set) var structure: StructureState = .idle
    /// The tree as lines: what is open, and no more of a long level than has been asked for.
    @Published private(set) var structureRows: [StructureRow] = []
    /// The field that holds the cursor, shown selected in the tree.
    @Published private(set) var focusedNode: FieldNode?
    /// Set when the selection moved in the dump, so the tree follows it.
    @Published private(set) var structureScroll: StructureScrollRequest?
    private var expandedNodes: Set<String> = []
    private var rowLimits: [String: Int] = [:]
    private var parseCancellation: ParseCancellation?

    // MARK: Map

    /// The pass over the file that the Map outlook is made from. It reads a lot of the file, so
    /// it is not begun until the outlook is looked at.
    @Published private(set) var map: MapState = .idle
    /// How the cells of the map are coloured.
    @Published var mapColoring: ByteMapColoring = BytesViewerModel.storedColoring() {
        didSet { UserDefaults.standard.set(mapColoring.rawValue, forKey: "bytes.mapColoring") }
    }
    private var mapCancellation: ParseCancellation?
    /// The file as it was opened, which the map's pass reads a copy of.
    private var openedSource: FileByteSource?

    // MARK: Files inside

    /// The look through the file for files inside it. It reads the whole file, so it is not begun
    /// until the outlook is looked at.
    @Published private(set) var embedded: EmbeddedFilesState = .idle
    private var embeddedCancellation: ParseCancellation?
    /// What the last Save As or Open in #HEX of a part of the file did, until it is dismissed.
    @Published private(set) var exportNote: String?
    @Published private(set) var isExporting = false
    /// The file the last Open in #HEX of a part wrote, removed when the next one is.
    private var extractedFile: URL?

    // MARK: Strings

    /// The runs of text in the file. Like the look for files inside, it reads the whole file, so it waits to be looked at.
    @Published private(set) var strings: StringsState = .idle
    private var stringsCancellation: ParseCancellation?
    /// What the list of strings is cut down to.
    @Published var stringsFilter = ""
    /// The fewest characters a run must have to be listed.
    @Published var stringsMinLength: Int = BytesViewerModel.storedInt("bytes.stringsMinLength", default: 4) {
        didSet {
            UserDefaults.standard.set(stringsMinLength, forKey: "bytes.stringsMinLength")
            guard stringsMinLength != oldValue else { return }
            resetStrings()
            if mode == .strings { startStringsIfNeeded() }
        }
    }

    // MARK: Comparing

    /// The file the open one is compared with, byte for byte.
    @Published private(set) var compareURL: URL?
    @Published private(set) var comparison: CompareState = .idle
    private(set) var compareSource: FileByteSource?
    private var compareCancellation: ParseCancellation?
    private var comparedOffset: Int64?

    // MARK: Bookmarks

    /// The open file's bookmarks, kept between launches by the file's path.
    @Published private(set) var bookmarks: [ByteBookmark] = []
    private lazy var bookmarkStore = ByteBookmarks.load(from: .standard)

    // MARK: Byte pairs

    /// Whether the Map shows which byte follows which, in place of the file laid out.
    @Published var mapShowsPairs: Bool = BytesViewerModel.storedFlag("bytes.mapShowsPairs", default: false) {
        didSet {
            UserDefaults.standard.set(mapShowsPairs, forKey: "bytes.mapShowsPairs")
            if mapShowsPairs, mode == .map { startDigramIfNeeded() }
        }
    }
    @Published private(set) var digram: DigramState = .idle
    private var digramCancellation: ParseCancellation?

    // MARK: Hashes

    @Published private(set) var selectionHashes: SelectionHashes?
    @Published private(set) var isHashing = false
    @Published private(set) var wholeFileSHA256: String?
    @Published private(set) var isHashingFile = false
    private var fileHashCancellation: ParseCancellation?
    @Published private(set) var evidence: EvidenceManifest?
    @Published private(set) var evidencePackageURL: URL?
    @Published private(set) var evidenceSignature: EvidenceSignature?
    /// The most bytes hashed at once: they are read into memory to be hashed.
    static let hashLimit: Int64 = 64 << 20

    @Published var mode: BytesMode = BytesViewerModel.storedMode() {
        didSet {
            if persistsMode { UserDefaults.standard.set(mode.rawValue, forKey: "bytes.mode") }
            if mode == .structure { followSelection(scroll: true) }
            startPassesForMode()
        }
    }
    /// The base of the cells in the Hex outlook; Bits is always binary.
    @Published var cellRadix: ByteRadix = BytesViewerModel.storedRadix() {
        didSet { UserDefaults.standard.set(cellRadix.rawValue, forKey: "bytes.radix") }
    }
    /// Bytes to a row; 0 fits as many as the pane has room for.
    @Published var bytesPerRow: Int = BytesViewerModel.storedInt("bytes.bytesPerRow", default: 0) {
        didSet { UserDefaults.standard.set(bytesPerRow, forKey: "bytes.bytesPerRow") }
    }
    @Published var showsText: Bool = BytesViewerModel.storedFlag("bytes.showsText", default: true) {
        didSet { UserDefaults.standard.set(showsText, forKey: "bytes.showsText") }
    }
    @Published var showsInspector: Bool = BytesViewerModel.storedFlag("bytes.showsInspector", default: true) {
        didSet { UserDefaults.standard.set(showsInspector, forKey: "bytes.showsInspector") }
    }
    @Published var endianness: Endianness = BytesViewerModel.storedEndianness() {
        didSet { UserDefaults.standard.set(endianness.rawValue, forKey: "bytes.endianness") }
    }

    // MARK: Reading the state

    var hasFile: Bool { buffer != nil }
    var fileName: String { evidence?.record.name ?? fileURL?.lastPathComponent ?? "" }
    var length: Int64 { buffer?.length ?? 0 }

    /// The base the grid writes its cells in.
    var radix: ByteRadix { mode == .bits ? .binary : cellRadix }

    /// The bytes the inspector reads: the start of the selection, and no more than
    /// the longest text it will decode.
    /// The bytes at `range`, as the dump shows them.
    func inspectedRange(_ range: Range<Int64>) -> [UInt8] {
        buffer?.read(range) ?? []
    }

    func inspectedBytes() -> [UInt8] {
        guard let buffer, let selection else { return [] }
        let end = min(selection.upperBound + 1, selection.lowerBound + Int64(ByteInterpreter.maxTextBytes))
        return buffer.read(selection.lowerBound..<end)
    }

    // MARK: Opening and closing

    /// Shows `url`, or says why it cannot be shown. A file that is refused leaves
    /// the one that is open as it was.
    func open(url: URL) {
        if EvidencePackage.containingPackage(url) != nil {
            notice = "Open the evidence folder through the Evidence menu."
            return
        }
        switch FileByteSource.opening(path: url.path) {
        case .success(let source): show(source, url: url)
        case .failure(let why): refusal = BytesRefusal(name: url.lastPathComponent, why: why)
        }
    }

    func openEvidence(_ package: URL, manifest: EvidenceManifest, identity: FileIdentity) throws {
        let url = EvidencePackage.payload(in: package)
        let source = try FileByteSource.opening(path: url.path, allowEmpty: true, noFollow: true).get()
        guard source.identity == identity, source.staleness() == .unchanged else {
            throw EvidencePackage.Failure.changedSource
        }
        show(source, url: url, package: package, manifest: manifest)
    }

    func openEvidenceCitation(
        _ package: URL, verified: EvidencePackage.VerifiedPayload, locator: EvidenceExcerptLocator
    ) throws {
        let record = verified.manifest.record
        guard package.standardizedFileURL == verified.package,
              locator.recordID == record.id, locator.sha256 == record.sha256,
              locator.range.upperBound <= verified.source.count else { throw EvidencePackage.Failure.invalidRecord }
        let url = EvidencePackage.payload(in: package)
        let input = try FileByteSource.opening(path: url.path, allowEmpty: true, noFollow: true).get()
        try verified.checkUnchanged(input)
        mode = .hex
        show(input, url: url, package: package, manifest: verified.manifest)
        selectRange(offset: locator.range.lowerBound, length: locator.range.upperBound - locator.range.lowerBound)
    }

    func updateEvidence(_ manifest: EvidenceManifest, in package: URL) {
        guard evidencePackageURL == package, evidence?.record.id == manifest.record.id else { return }
        evidence = manifest
    }

    private func show(_ source: FileByteSource, url: URL, package: URL? = nil, manifest: EvidenceManifest? = nil) {
        isWritable = false
        resetFileHash()
        evidence = manifest
        evidencePackageURL = package
        evidenceSignature = manifest.map {
            EvidenceSignature.inspect(source, name: $0.record.name)
        }
        buffer = ByteEditBuffer(source: source)
        fileURL = url
        refusal = nil
        notice = nil
        savedNote = nil
        goToText = ""
        readOnlyReason = manifest == nil ? (ByteFileSaver.captureWriteRefusal(source) ?? Self.writeRefusal(url)) : "Preserved evidence is read-only in the byte viewer."
        isWritable = readOnlyReason == nil
        typing = ByteTyping()
        typing.mode = editMode
        typingCursor = nil
        reparseWork?.cancel()
        cancelFind()
        findStatus = nil
        lastMatch = nil
        selection = source.count > 0 ? ByteSelection(at: 0) : nil
        reveal = source.count > 0 ? BytesRevealRequest(offset: 0, centered: false) : nil
        openedSource = source
        startStructure(source)
        resetPasses()
        bookmarks = bookmarkStore.bookmarks(for: bookmarkKey(url))
        selectionHashes = nil
        startPassesForMode()
    }

    private func bookmarkKey(_ url: URL) -> String {
        evidence.map { "evidence:" + $0.record.id.uuidString } ?? ByteBookmarks.fileKey(url)
    }

    func close() {
        resetFileHash()
        evidence = nil
        evidencePackageURL = nil
        evidenceSignature = nil
        parseCancellation?.cancel()
        parseCancellation = nil
        openedSource = nil
        resetPasses()
        stopComparing()
        bookmarks = []
        selectionHashes = nil
        exportNote = nil
        buffer = nil
        if let extracted = extractedFile {
            try? FileManager.default.removeItem(at: extracted)
            extractedFile = nil
        }
        fileURL = nil
        selection = nil
        reveal = nil
        notice = nil
        refusal = nil
        savedNote = nil
        isWritable = false
        readOnlyReason = nil
        reparseWork?.cancel()
        goToText = ""
        cancelFind()
        findStatus = nil
        lastMatch = nil
        structure = .idle
        structureRows = []
        focusedNode = nil
        expandedNodes = []
        rowLimits = [:]
    }

    func dismissNotice() {
        notice = nil
    }

    func dismissRefusal() {
        refusal = nil
    }

    // MARK: Selecting

    /// Selects `new`, kept inside the file. This is what the dump calls, so the tree follows.
    func select(_ new: ByteSelection?) {
        comparedOffset = nil
        selection = new?.limited(toLength: length)
        if mode == .structure { followSelection(scroll: true) }
    }

    // MARK: Structure

    /// Takes the file apart again after an edit or a save: what is open in the tree stays open, and the old
    /// tree stays up until the new one is ready.
    private func startStructure(_ source: ByteSource, keepingView: Bool = false) {
        parseCancellation?.cancel()
        let token = ParseCancellation()
        parseCancellation = token
        if !keepingView {
            structure = .parsing
            structureRows = []
            focusedNode = nil
            expandedNodes = []
            rowLimits = [:]
        }
        var context = ParseContext()
        context.isCancelled = { token.isCancelled }
        context.fileName = fileName
        let work = context
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = FormatRegistry.analyze(source, context: work)
            DispatchQueue.main.async {
                guard let self, !token.isCancelled else { return }
                self.structure = .ready(result)
                self.rebuildRows()
                if self.mode == .structure { self.followSelection(scroll: true) }
            }
        }
    }

    private func rebuildRows() {
        guard case .ready(let result) = structure else {
            structureRows = []
            return
        }
        structureRows = StructureOutline.rows(roots: result.outcome.roots, expanded: expandedNodes, limits: rowLimits)
    }

    /// Shows, in the tree, the field that holds the byte the cursor is on: opening what has to
    /// be opened, and listing a level far enough to reach it.
    private func followSelection(scroll: Bool) {
        guard case .ready(let result) = structure, let head = selection?.head else {
            focusedNode = nil
            return
        }
        let found = StructureOutline.reveal(offset: head, in: result.outcome.roots, limits: rowLimits)
        guard let focus = found.focus else {
            focusedNode = nil
            return
        }
        var changed = found.limits != rowLimits
        rowLimits = found.limits
        for id in found.open where !expandedNodes.contains(id) {
            expandedNodes.insert(id)
            changed = true
        }
        if changed { rebuildRows() }
        focusedNode = focus
        if scroll { structureScroll = StructureScrollRequest(nodeID: focus.id) }
    }

    func toggleExpansion(of node: FieldNode) {
        if expandedNodes.contains(node.id) {
            expandedNodes.remove(node.id)
        } else {
            expandedNodes.insert(node.id)
        }
        rebuildRows()
    }

    /// Lists a page more of the level under `parentID`.
    func showMore(under parentID: String) {
        rowLimits = StructureOutline.showingMore(under: parentID, limits: rowLimits)
        rebuildRows()
    }

    /// Selects the bytes of a field, from a click on it in the tree. The dump scrolls to it; the
    /// tree does not, since it is where the click was.
    func selectNode(_ node: FieldNode) {
        guard let buffer, buffer.length > 0 else { return }
        let last = buffer.length - 1
        let first = min(max(node.offset, 0), last)
        let end = min(max(node.lastByte, first), last)
        selection = ByteSelection(anchor: first, head: end)
        focusedNode = node
        reveal = BytesRevealRequest(offset: first, centered: true)
    }

    /// Shows a finding: selects the bytes of the object it is in, and brings that object into view in the tree.
    func showFinding(_ finding: StructureFinding) {
        guard case .ready(let result) = structure else { return }
        if let id = finding.nodeID, let node = result.outcome.roots.first(where: { $0.id == id }) {
            selectNode(node)
            // Make the top level long enough to list it, without opening it.
            let found = StructureOutline.reveal(offset: node.offset, in: result.outcome.roots, limits: rowLimits)
            if let raised = found.limits[""], raised != rowLimits[""] {
                rowLimits[""] = raised
                rebuildRows()
            }
            structureScroll = StructureScrollRequest(nodeID: node.id)
        } else {
            selectRange(offset: finding.offset, length: finding.length)
            followSelection(scroll: true)
        }
    }

    /// Selects `length` bytes from `offset` and brings them into view: a file found inside this one, from a click on it.
    func selectRange(offset: Int64, length: Int64) {
        guard let buffer, buffer.length > 0 else { return }
        let last = buffer.length - 1
        let first = min(max(offset, 0), last)
        let end = min(max(offset + max(length, 1) - 1, first), last)
        selection = ByteSelection(anchor: first, head: end)
        reveal = BytesRevealRequest(offset: first, centered: true)
    }

    // MARK: Passes over the whole file

    /// Forgets what every pass over the file found, and stops any under way: the file, or the edits over it, changed.
    private func resetPasses() {
        resetMap()
        resetEmbedded()
        resetStrings()
        resetComparison()
        resetDigram()
    }

    /// Begins the pass the outlook shown is made from, if it is not made or being made.
    private func startPassesForMode() {
        switch mode {
        case .map:
            startMapIfNeeded()
            if mapShowsPairs { startDigramIfNeeded() }
        case .files: startEmbeddedIfNeeded()
        case .strings: startStringsIfNeeded()
        case .compare: startComparisonIfNeeded()
        case .hex, .bits, .structure, .bookmarks: break
        }
    }

    /// What a pass reads: the edits over the file when there are any; else a source of its own, without a cache,
    /// so that its reads do not push out of the shared one the pages the dump is showing; else, when the file on
    /// disk is no longer the one opened, the shared source, which still holds what the dump shows.
    private static func passSource(shared: FileByteSource, edited: ByteSource?) -> ByteSource {
        if let edited { return edited }
        if case .success(let own) = FileByteSource.opening(path: shared.path, caching: false), own.identity == shared.identity {
            return own
        }
        return shared
    }

    /// A progress callback for a pass that says how far it has got at most every 80 ms.
    private static func throttled(_ deliver: @escaping (Double) -> Void) -> (Double) -> Void {
        var last = DispatchTime.now().uptimeNanoseconds
        return { fraction in
            let now = DispatchTime.now().uptimeNanoseconds
            guard now - last > 80_000_000 else { return }
            last = now
            DispatchQueue.main.async { deliver(fraction) }
        }
    }

    // MARK: Strings

    private func resetStrings() {
        stringsCancellation?.cancel()
        stringsCancellation = nil
        strings = .idle
    }

    private func startStringsIfNeeded() {
        guard case .idle = strings, let shared = openedSource else { return }
        let token = ParseCancellation()
        stringsCancellation = token
        strings = .scanning(0)
        let edited: ByteSource? = buffer.flatMap { $0.isDirty ? EditedBytesSource($0) : nil }
        let options = StringScanner.Options(minLength: max(2, min(stringsMinLength, 64)))
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let source = BytesViewerModel.passSource(shared: shared, edited: edited)
            let progress = BytesViewerModel.throttled { fraction in
                guard let self, !token.isCancelled, case .scanning = self.strings else { return }
                self.strings = .scanning(fraction)
            }
            let scan = StringScanner.scan(source, options: options, isCancelled: { token.isCancelled }, progress: progress)
            DispatchQueue.main.async {
                guard let self, !token.isCancelled else { return }
                self.strings = .ready(scan)
            }
        }
    }

    // MARK: Comparing

    /// Asks for a file to compare the open one with.
    func chooseCompareFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = "Choose a file to compare \(fileName) with"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        compare(with: url)
    }

    func compare(with url: URL) {
        switch FileByteSource.opening(path: url.path, allowEmpty: true) {
        case .success(let source):
            compareSource = source
            compareURL = url
            resetComparison()
            startComparisonIfNeeded()
        case .failure(let why):
            compareSource = nil
            compareURL = nil
            resetComparison()
            comparison = .failed(BytesFilePolicy.message(why, name: url.lastPathComponent))
        }
    }

    func stopComparing() {
        compareSource = nil
        compareURL = nil
        resetComparison()
    }

    private func resetComparison() {
        compareCancellation?.cancel()
        compareCancellation = nil
        comparedOffset = nil
        comparison = .idle
    }

    private func startComparisonIfNeeded() {
        guard case .idle = comparison, let other = compareSource, let buffer else { return }
        let token = ParseCancellation()
        compareCancellation = token
        comparison = .comparing(0)
        let mine = EditedBytesSource(buffer)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let progress = BytesViewerModel.throttled { fraction in
                guard let self, !token.isCancelled, case .comparing = self.comparison else { return }
                self.comparison = .comparing(fraction)
            }
            let result = ByteComparer.compare(mine, other, isCancelled: { token.isCancelled }, progress: progress)
            DispatchQueue.main.async {
                guard let self, !token.isCancelled else { return }
                self.comparison = .ready(result)
            }
        }
    }

    /// The bytes of the other file at `range`, to show beside these.
    func comparedBytes(_ range: Range<Int64>) -> [UInt8] {
        compareSource?.read(range) ?? []
    }

    /// Selects the next run of differences after the cursor, round to the first.
    func nextDifference() {
        guard case .ready(let result) = comparison, let run = result.next(after: comparedOffset ?? selection?.lowerBound ?? -1) else { return }
        showDifference(run)
    }

    func previousDifference() {
        guard case .ready(let result) = comparison, let run = result.previous(before: comparedOffset ?? selection?.lowerBound ?? 0) else { return }
        showDifference(run)
    }

    func showDifference(_ run: Range<Int64>) {
        comparedOffset = run.lowerBound
        if run.lowerBound < length {
            selectRange(offset: run.lowerBound, length: run.upperBound - run.lowerBound)
        } else {
            selection = nil
            reveal = BytesRevealRequest(offset: run.lowerBound, centered: true)
        }
    }

    // MARK: Bookmarks

    /// Bookmarks the selection.
    func addBookmark() {
        guard let selection, fileURL != nil else { return }
        bookmarks.append(ByteBookmarks.make(offset: selection.lowerBound, length: selection.count, after: bookmarks))
        saveBookmarks()
    }

    func renameBookmark(_ id: UUID, to name: String) {
        guard let index = bookmarks.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        bookmarks[index].name = trimmed.isEmpty
            ? ByteBookmarks.defaultName(offset: bookmarks[index].offset, length: bookmarks[index].length)
            : String(trimmed.prefix(200))
        saveBookmarks()
    }

    func recolorBookmark(_ id: UUID, to color: Int) {
        guard let index = bookmarks.firstIndex(where: { $0.id == id }), ByteBookmarks.palette.indices.contains(color) else { return }
        bookmarks[index].color = color
        saveBookmarks()
    }

    func removeBookmark(_ id: UUID) {
        bookmarks.removeAll { $0.id == id }
        saveBookmarks()
    }

    func showBookmark(_ bookmark: ByteBookmark) {
        selectRange(offset: bookmark.offset, length: bookmark.length)
        if mode == .structure { followSelection(scroll: true) }
    }

    func nextBookmark() {
        guard let mark = ByteBookmarks.next(after: selection?.lowerBound ?? -1, in: ByteBookmarks.within(bookmarks, length: length)) else { return }
        showBookmark(mark)
    }

    func previousBookmark() {
        guard let mark = ByteBookmarks.previous(before: selection?.lowerBound ?? 0, in: ByteBookmarks.within(bookmarks, length: length)) else { return }
        showBookmark(mark)
    }

    private func saveBookmarks() {
        guard let url = fileURL else { return }
        bookmarkStore.set(bookmarks, for: bookmarkKey(url))
        ByteBookmarks.save(bookmarkStore, to: .standard)
    }

    /// Bookmarks remain independent of transient comparisons.
    var gridMarks: [HexGridMark] {
        ByteBookmarks.within(bookmarks, length: length).map {
            HexGridMark(range: $0.range, color: HexGridMark.color(ByteBookmarks.palette[$0.color % ByteBookmarks.palette.count]))
        }
    }

    // MARK: Byte pairs

    private func resetDigram() {
        digramCancellation?.cancel()
        digramCancellation = nil
        digram = .idle
    }

    private func startDigramIfNeeded() {
        guard case .idle = digram, let shared = openedSource else { return }
        let token = ParseCancellation()
        digramCancellation = token
        digram = .counting(0)
        let edited: ByteSource? = buffer.flatMap { $0.isDirty ? EditedBytesSource($0) : nil }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let source = BytesViewerModel.passSource(shared: shared, edited: edited)
            let progress = BytesViewerModel.throttled { fraction in
                guard let self, !token.isCancelled, case .counting = self.digram else { return }
                self.digram = .counting(fraction)
            }
            let counts = DigramAnalyzer.count(source, isCancelled: { token.isCancelled }, progress: progress)
            let image = counts.flatMap { BytesViewerModel.image(rgba: DigramAnalyzer.pixels($0), side: 256) }
            DispatchQueue.main.async {
                guard let self, !token.isCancelled else { return }
                if let counts {
                    self.digram = .ready(counts, image)
                } else {
                    self.digram = .idle
                    self.mapShowsPairs = false
                }
            }
        }
    }

    private static func image(rgba pixels: [UInt8], side: Int) -> CGImage? {
        guard pixels.count == side * side * 4, let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    // MARK: Hashing and sending the selection

    /// Hash the saved file in bounded reads independently of any unsaved edits.
    func hashWholeFile() {
        guard let shared = openedSource, !isHashingFile else { return }
        let token = ParseCancellation()
        fileHashCancellation = token
        wholeFileSHA256 = nil
        isHashingFile = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Result {
                let source = try EvidencePackage.source(at: URL(fileURLWithPath: shared.path))
                guard source.identity == shared.identity else { throw EvidencePackage.Failure.changedSource }
                return try EvidencePackage.hash(source, cancelled: { token.isCancelled })
            }
            DispatchQueue.main.async {
                guard let self, !token.isCancelled else { return }
                self.resetFileHash()
                switch result {
                case .success(let digest): self.wholeFileSHA256 = digest
                case .failure(let error): self.notice = "SHA-256 unavailable. \(error.localizedDescription)"
                }
            }
        }
    }

    func dismissWholeFileHash() { wholeFileSHA256 = nil }

    private func resetFileHash() {
        fileHashCancellation?.cancel()
        fileHashCancellation = nil
        isHashingFile = false
        wholeFileSHA256 = nil
    }

    /// Hashes the selection in the background: MD5, SHA-1, SHA-256, SHA-512 and CRC-32.
    func hashSelection() {
        guard let buffer, let selection, !isHashing else { return }
        guard selection.count <= BytesViewerModel.hashLimit else {
            notice = "That is more than can be hashed here at once: \(BytesViewerModel.hashLimit >> 20) MB. Select less."
            return
        }
        isHashing = true
        let source = EditedBytesSource(buffer)
        let range = selection.range
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let bytes = source.read(range)
            let lines = [DigestAlgorithm.md5, .sha1, .sha256, .sha512, .crc32].map { algorithm in
                SelectionHashes.Line(title: algorithm.title, value: algorithm.digest(bytes).map { String(format: "%02x", $0) }.joined())
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.isHashing = false
                self.selectionHashes = SelectionHashes(range: range, lines: lines)
            }
        }
    }

    func dismissHashes() {
        selectionHashes = nil
    }

    /// The tools of the Bytes panel the selection is offered to.
    static let sendTools: [ByteTool] = [.universal, .hashes, .hexdump, .textConverter, .base64, .float, .bitsAndBytes, .asn1, .timestamp, .xorCiphers]

    /// Opens the Bytes panel on `tool`, starting from the selected bytes.
    func sendSelection(to tool: ByteTool) {
        guard let buffer, let selection else { return }
        guard selection.count <= Int64(ByteTool.carryLimit) else {
            notice = "Bytes takes up to \(ByteTool.carryLimit.formatted()) bytes at a time: select fewer, or save them and open the file."
            return
        }
        let bytes = buffer.read(selection.range)
        if !WorkspaceStore.shared.sendToByteTools(bytes, tool: tool) {
            notice = "\(tool.title) cannot start from these \(bytes.count) bytes."
        }
    }

    // MARK: Saving a part of the file

    /// Where the bytes of a part go: a file the person chooses, or a file of its own opened here in place of this one.
    enum ExportDestination {
        case saveAs
        case openHere
    }

    /// Writes the bytes `export` stands for — a run of this file, or a stream decoded — to a file. Saving asks where;
    /// opening here writes a private file in the temporary folder and opens it in the panel, which a file with
    /// changes not yet saved is not given up for.
    func export(_ export: FieldExport, to destination: ExportDestination) {
        guard let buffer, !isExporting else { return }
        exportNote = nil
        let target: URL
        switch destination {
        case .saveAs:
            let panel = NSSavePanel()
            panel.nameFieldStringValue = export.suggestedName
            panel.canCreateDirectories = true
            panel.message = "Save \(export.what.lowercased()) from \(fileName)"
            guard panel.runModal() == .OK, let url = panel.url else { return }
            guard EvidencePackage.containingPackage(url) == nil else {
                exportNote = "Choose an export location outside preserved evidence folders."
                return
            }
            // The bytes are read from the open file as they are written, so it cannot be written over with them.
            if let open = fileURL, url.resolvingSymlinksInPath().standardizedFileURL == open.resolvingSymlinksInPath().standardizedFileURL {
                exportNote = "\(fileName) is the file these bytes are read from: save them under another name."
                return
            }
            target = url
        case .openHere:
            if buffer.isDirty {
                exportNote = "Save or revert the changes to \(fileName) first: opening this would close it."
                return
            }
            target = FileManager.default.temporaryDirectory.appendingPathComponent("iTERMiNAL-\(UUID().uuidString)-\(export.suggestedName)")
        }
        // A run of the file is read as the dump shows it, edits and all, since that is what the tree and the list were made from.
        let source: ByteSource = EditedBytesSource(buffer)
        isExporting = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome = BytesViewerModel.write(export, from: source, to: target, isPrivate: destination == .openHere)
            DispatchQueue.main.async {
                guard let self else { return }
                self.isExporting = false
                switch outcome {
                case .success(let written):
                    switch destination {
                    case .saveAs:
                        self.exportNote = "Saved \(target.lastPathComponent) (\(FieldText.bytes(written)))."
                    case .openHere:
                        // The panel was closed while the bytes were written: nothing to open them in place of.
                        guard self.fileURL != nil else {
                            try? FileManager.default.removeItem(at: target)
                            return
                        }
                        self.open(url: target)
                        if self.fileURL == target {
                            if let old = self.extractedFile { try? FileManager.default.removeItem(at: old) }
                            self.extractedFile = target
                        } else {
                            // Refused: the file that was open stays open, and says why.
                            try? FileManager.default.removeItem(at: target)
                        }
                    }
                case .failure(let failure):
                    if destination == .openHere { try? FileManager.default.removeItem(at: target) }
                    self.exportNote = "\(export.what) could not be written: \(failure.words)"
                }
            }
        }
    }

    func dismissExportNote() {
        exportNote = nil
    }

    /// Writes the bytes, a few megabytes at a time for a run of the file, and says how many.
    private static func write(_ export: FieldExport, from source: ByteSource, to url: URL, isPrivate: Bool) -> Result<Int64, FieldExport.Failure> {
        guard FileManager.default.createFile(atPath: url.path, contents: nil, attributes: isPrivate ? [.posixPermissions: 0o600] : nil),
              let handle = try? FileHandle(forWritingTo: url) else {
            return .failure(FieldExport.Failure(words: "the file could not be made"))
        }
        defer { try? handle.close() }
        do {
            switch export.content {
            case .range(let range):
                var at = range.lowerBound
                while at < range.upperBound {
                    let piece = source.read(at..<min(range.upperBound, at + 4 << 20))
                    if piece.isEmpty { return .failure(FieldExport.Failure(words: "the bytes could not be read")) }
                    try handle.write(contentsOf: piece)
                    at += Int64(piece.count)
                }
                return .success(range.upperBound - range.lowerBound)
            case .made(let make):
                switch make() {
                case .success(let bytes):
                    try handle.write(contentsOf: bytes)
                    return .success(Int64(bytes.count))
                case .failure(let failure):
                    return .failure(failure)
                }
            }
        } catch {
            return .failure(FieldExport.Failure(words: error.localizedDescription))
        }
    }

    // MARK: Files inside

    private func resetEmbedded() {
        embeddedCancellation?.cancel()
        embeddedCancellation = nil
        embedded = .idle
    }

    /// Begins the look for files inside this one, unless it is made or being made. Like the map's pass it reads a
    /// source of its own, or the edits over the file when there are any.
    private func startEmbeddedIfNeeded() {
        guard case .idle = embedded, let shared = openedSource else { return }
        let token = ParseCancellation()
        embeddedCancellation = token
        embedded = .scanning(0)
        let edited: ByteSource? = buffer.flatMap { $0.isDirty ? EditedBytesSource($0) : nil }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var source: ByteSource = shared
            if let edited {
                source = edited
            } else if case .success(let own) = FileByteSource.opening(path: shared.path, caching: false), own.identity == shared.identity {
                source = own
            }
            var lastReport = DispatchTime.now().uptimeNanoseconds
            let scan = EmbeddedFileScanner.scan(source, isCancelled: { token.isCancelled }) { fraction in
                let now = DispatchTime.now().uptimeNanoseconds
                guard now - lastReport > 80_000_000 else { return }
                lastReport = now
                DispatchQueue.main.async {
                    guard let self, !token.isCancelled, case .scanning = self.embedded else { return }
                    self.embedded = .scanning(fraction)
                }
            }
            DispatchQueue.main.async {
                guard let self, !token.isCancelled else { return }
                self.embedded = .ready(scan)
            }
        }
    }

    // MARK: Map

    /// Stops any pass over the file, and forgets what it found.
    private func resetMap() {
        mapCancellation?.cancel()
        mapCancellation = nil
        map = .idle
    }

    /// Begins the pass over the file if the map has not been made, or is not being. It reads the
    /// file as it is on disk, which is all the panel shows until it can edit; once it can, an edit
    /// will have to call `resetMap()` so the map is made again.
    private func startMapIfNeeded() {
        guard case .idle = map, let shared = openedSource, length > 0 else { return }
        let token = ParseCancellation()
        mapCancellation = token
        map = .analysing(0)
        // With edits over the file, the map is of what the dump shows, not of what is on disk.
        let edited: ByteSource? = buffer.flatMap { $0.isDirty ? EditedBytesSource($0) : nil }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            // The pass reads through a source of its own, so that its reads do not push out of the
            // cache the pages the grid is showing. If the file is not the one that was opened (it
            // was replaced, or is gone), the shared source, which still holds what the grid shows,
            // is read instead.
            //
            // Its own source has no cache, which a pass reading each byte once has no use for, and
            // so no lock: then the pass is shared among all of the Mac's cores. Through the shared
            // source, or the edits over it, the threads would only wait on its lock, so one reads.
            var source: ByteSource = shared
            var limits = ByteMapAnalyzer.Limits.standard
            if let edited {
                source = edited
            } else if case .success(let own) = FileByteSource.opening(path: shared.path, caching: false), own.identity == shared.identity {
                source = own
                limits.workers = ProcessInfo.processInfo.activeProcessorCount
            }
            var lastReport = DispatchTime.now().uptimeNanoseconds
            let analysis = ByteMapAnalyzer.analyze(
                source,
                limits: limits,
                isCancelled: { token.isCancelled },
                progress: { fraction in
                    let now = DispatchTime.now().uptimeNanoseconds
                    guard now - lastReport > 80_000_000 else { return }
                    lastReport = now
                    DispatchQueue.main.async {
                        guard let self, !token.isCancelled, case .analysing = self.map else { return }
                        self.map = .analysing(fraction)
                    }
                }
            )
            guard let analysis, !token.isCancelled else { return }
            let result = ByteMapResult(
                analysis: analysis,
                byteClassImage: ByteMapImage.make(analysis, coloring: .byteClass),
                entropyImage: ByteMapImage.make(analysis, coloring: .entropy)
            )
            DispatchQueue.main.async {
                guard let self, !token.isCancelled else { return }
                self.map = .ready(result)
            }
        }
    }

    /// Puts the cursor on the byte at `offset`, from a click on the map or the graph, and brings
    /// it to the middle of the dump.
    func moveCursor(to offset: Int64) {
        guard let buffer, buffer.length > 0 else { return }
        let target = min(max(offset, 0), buffer.length - 1)
        selection = ByteSelection(at: target)
        reveal = BytesRevealRequest(offset: target, centered: true)
    }

    /// Goes to what is typed in the "Go to offset" field.
    func goTo() {
        guard let buffer else { return }
        let inCompare = mode == .compare && compareSource != nil
        let limit = inCompare ? max(buffer.length, compareSource?.count ?? 0) : buffer.length
        let cursor = (inCompare ? comparedOffset : nil) ?? selection?.head ?? 0
        switch OffsetExpression.resolve(goToText, cursor: cursor, length: limit) {
        case .success(let offset):
            notice = nil
            if inCompare {
                showDifference(offset..<(offset + 1))
            } else {
                selection = ByteSelection(at: offset)
                reveal = BytesRevealRequest(offset: offset, centered: true)
                if mode == .structure { followSelection(scroll: true) }
            }
        case .failure(let failure):
            notice = OffsetExpression.message(failure)
        }
    }

    // MARK: Editing

    /// Why the person cannot change this file, or nil if they can.
    private static func writeRefusal(_ url: URL) -> String? {
        let manager = FileManager.default
        let name = url.lastPathComponent
        guard manager.isWritableFile(atPath: url.path) else {
            return "\(name) is read-only, so it can be looked at but not changed."
        }
        // A save makes its new file beside the original before swapping it in.
        guard manager.isWritableFile(atPath: url.resolvingSymlinksInPath().deletingLastPathComponent().path) else {
            return "The folder \(name) is in cannot be written to, and a save makes its new file there, so it can be looked at but not changed."
        }
        if let names = ByteFileSaver.nameCount(ofFileAt: url.path), names > 1 {
            return "\(name) has \(names - 1) other \(names == 2 ? "name" : "names") (hard links). A save would leave \(names == 2 ? "it" : "them") with the old bytes, so it can be looked at but not changed."
        }
        return nil
    }

    /// Types one hex digit (0 to 15) at the cursor.
    func typeHexDigit(_ digit: UInt8) {
        perform { rules, buffer, selection in try rules.hexDigit(digit, in: &buffer, at: selection) }
    }

    /// A 0 or 1 typed in the Bits outlook.
    func typeBit(_ value: Bool) {
        perform { rules, buffer, selection in try rules.bit(value, in: &buffer, at: selection) }
    }

    /// A click on one of the eight digits of a cell in the Bits outlook: the next 0 or 1 sets that bit.
    func placeBit(_ index: Int) {
        guard isWritable, let head = selection?.lowerBound else { return }
        typing.placeBit(index, at: head)
        typingCursor = selection
        syncBitColumn()
    }

    private func syncBitColumn() {
        let column = typing.bitIndex(at: selection)
        if column != bitColumn { bitColumn = column }
    }

    /// Types characters in the text column.
    func typeText(_ text: String) {
        perform { rules, buffer, selection in try rules.text(text, in: &buffer, at: selection) }
    }

    func deleteBackward() {
        perform { rules, buffer, selection in try rules.deleteBackward(in: &buffer, at: selection) }
    }

    func deleteForward() {
        perform { rules, buffer, selection in try rules.deleteForward(in: &buffer, at: selection) }
    }

    /// Sets every selected byte to `value`.
    func fillSelection(with value: UInt8) {
        perform { rules, buffer, selection in
            try rules.fill(value, in: &buffer, at: selection)
            return selection
        }
    }

    /// Puts the cursor on the last byte, so that typing adds to the end of the file.
    func beginAppending() {
        guard isWritable, let buffer else { return }
        editMode = .insert
        let target = typing.beginAppending(to: buffer)
        typingCursor = target
        selection = target
        if let head = target?.head { reveal = BytesRevealRequest(offset: head, centered: false) }
    }

    /// Runs one edit on a copy of the buffer, and keeps the copy only if the edit worked.
    private func perform(_ change: (inout ByteTyping, inout ByteEditBuffer, ByteSelection?) throws -> ByteSelection?) {
        guard var working = buffer, !isSaving else { return }
        guard isWritable else {
            notice = readOnlyReason ?? "\(fileName) cannot be changed."
            return
        }
        var rules = typing
        let next: ByteSelection?
        do {
            next = try change(&rules, &working, selection)
        } catch let failure as ByteTyping.Failure {
            typing = rules
            switch failure {
            case .needsInsertMode:
                notice = "Delete takes bytes out, which moves everything after them. Choose Insert first."
            case .edit(let error):
                notice = BytesViewerModel.message(for: error)
            case .nothing:
                break
            }
            return
        } catch {
            return
        }
        typing = rules
        // A key that changed nothing (Backspace at the start, a character that is no byte) is not an edit:
        // the map, the tree and the search's place stay as they are.
        let changed = working.revision != buffer?.revision
        if changed { buffer = working }
        typingCursor = next?.limited(toLength: working.length)
        selection = typingCursor
        syncBitColumn()
        if let head = selection?.head { reveal = BytesRevealRequest(offset: head, centered: false) }
        if changed { editsChanged() }
    }

    private static func message(for error: ByteEditError) -> String {
        switch error {
        case .tooManyPieces:
            return "That is more separate edits than can be kept track of. Save, and carry on."
        case .tooMuchAddedData:
            return "That is more new bytes than can be held at once. Save, and carry on."
        case .unreadable(let offset):
            return "The file could not be read at \(offset): it changed while it was open."
        }
    }

    func undo() { stepHistory { $0.undo() } }
    func redo() { stepHistory { $0.redo() } }

    private func stepHistory(_ step: (inout ByteEditBuffer) -> Bool) {
        guard isWritable, var working = buffer, !isSaving, step(&working) else { return }
        buffer = working
        typing.forget()
        typingCursor = nil
        if working.length > 0 {
            selection = selection?.limited(toLength: working.length) ?? ByteSelection(at: 0)
        } else {
            selection = nil
        }
        if let head = selection?.head { reveal = BytesRevealRequest(offset: head, centered: false) }
        editsChanged()
    }

    /// What an edit puts out of date: the search's place, the map, and the tree of fields, which is made again
    /// once the typing stops.
    private func editsChanged() {
        savedNote = nil
        // A search under way is of the bytes as they were: what it found could be somewhere else now, or gone.
        cancelFind()
        lastMatch = nil
        findStatus = nil
        // The map is of the bytes as they were too. It is made again with the tree, when the typing stops,
        // and not once for every key.
        resetPasses()
        selectionHashes = nil
        reparseWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, let buffer = self.buffer else { return }
            self.startStructure(EditedBytesSource(buffer), keepingView: true)
            self.startPassesForMode()
        }
        reparseWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    // MARK: Saving

    /// Writes the edits into the file, in the background, safely: see `ByteFileSaver`. `completion` is told, on the main
    /// queue, whether the file is now as the dump shows it.
    func save(then completion: ((Bool) -> Void)? = nil) {
        guard isWritable, let buffer, let source = openedSource, buffer.isDirty, !isSaving else {
            completion?(!isDirty)
            return
        }
        isSaving = true
        notice = nil
        let keeps = keepsBackup
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<ByteFileSaver.Method, ByteFileSaver.Failure>
            do {
                outcome = .success(try ByteFileSaver.save(buffer, over: source, keepsBackup: keeps))
            } catch let failure as ByteFileSaver.Failure {
                outcome = .failure(failure)
            } catch {
                outcome = .failure(.cannotWrite(error.localizedDescription))
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.isSaving = false
                // If another file was opened, or this one closed, while the save ran, the save is still done (or not),
                // but what is shown now is not what was saved, and is left alone.
                let stillOpen = self.openedSource === source
                switch outcome {
                case .success(let method):
                    if stillOpen { self.didSave(method: method) }
                    completion?(true)
                case .failure(let failure):
                    if stillOpen { self.notice = ByteFileSaver.message(failure, name: self.fileName) }
                    completion?(false)
                }
            }
        }
    }

    /// Saves now, on this thread, for a quit that is waiting on it. Nil when it worked, else why not.
    func saveNow() -> String? {
        guard let buffer, let source = openedSource, buffer.isDirty else { return nil }
        guard isWritable else { return readOnlyReason ?? "The file is read-only." }
        // Two saves of one file at once would each take the other's work for someone else's.
        guard !isSaving else { return "\(fileName) is still being saved. Try again in a moment." }
        do {
            try ByteFileSaver.save(buffer, over: source, keepsBackup: keepsBackup)
            return nil
        } catch let failure as ByteFileSaver.Failure {
            return ByteFileSaver.message(failure, name: fileName)
        } catch {
            return error.localizedDescription
        }
    }

    /// The file is changed on disk; the panel now shows it as it is, from a new source, and the steps of undo are let go.
    private func didSave(method: ByteFileSaver.Method) {
        resetFileHash()
        guard let url = fileURL else { return }
        switch FileByteSource.opening(path: url.path) {
        case .success(let fresh):
            readOnlyReason = ByteFileSaver.captureWriteRefusal(fresh) ?? Self.writeRefusal(url)
            isWritable = readOnlyReason == nil
            buffer = ByteEditBuffer(source: fresh)
            openedSource = fresh
            typing = ByteTyping()
            typing.mode = editMode
            typingCursor = nil
            selection = selection?.limited(toLength: fresh.count)
            lastMatch = nil
            switch method {
            case .patchedCopy(let changed): savedNote = "Saved: \(FieldText.bytes(changed)) changed"
            case .rewritten: savedNote = "Saved"
            }
            resetPasses()
            startPassesForMode()
            startStructure(fresh, keepingView: true)
        case .failure:
            notice = "\(fileName) was saved, but could not be opened again."
        }
    }

    /// Drops the edits, and shows the file as it is on disk.
    func revert() {
        guard isWritable, let url = fileURL else { return }
        open(url: url)
    }

    // MARK: Finding

    /// Shows the find bar, and asks the pane to put the cursor in it.
    func showFind() {
        guard hasFile else { return }
        showsFind = true
    }

    func closeFind() {
        cancelFind()
        showsFind = false
    }

    func toggleFind() {
        if showsFind { closeFind() } else { showFind() }
    }

    func findNext() { find(.forward) }

    func findPrevious() { find(.backward) }

    private func cancelFind() {
        findCancellation?.cancel()
        findCancellation = nil
        findProgress = nil
    }

    /// Looks for what is in the find bar, from the cursor, in `direction`, and round again if it is not found that way.
    /// The file is read in the background a megabyte at a time, so a search of a big file can be stopped by searching again.
    private func find(_ direction: SearchDirection) {
        guard let buffer else { return }
        // What is looked for: bytes, or a number in a type.
        enum Sought {
            case bytes(SearchPattern)
            case number(NumberQuery)
        }
        let sought: Sought
        if findKind == .number {
            switch NumberQuery.parse(findText, kind: findNumberKind, bigEndian: findNumberBigEndian, aligned: findNumberAligned) {
            case .success(let query): sought = .number(query)
            case .failure(let failure):
                findStatus = NumberQuery.message(failure, kind: findNumberKind)
                return
            }
        } else {
            let made = findKind == .hex
                ? SearchPattern.hex(findText)
                : SearchPattern.text(findText, encoding: findEncoding, ignoresCase: findIgnoresCase)
            switch made {
            case .success(let value): sought = .bytes(value)
            case .failure(let failure):
                findStatus = SearchPattern.message(failure)
                return
            }
        }
        cancelFind()
        let token = ParseCancellation()
        findCancellation = token

        // From the cursor: onto it going forward, unless it is the match found last, which is gone past.
        let head = selection?.lowerBound ?? 0
        let onLastMatch = lastMatch != nil && selection?.range == lastMatch
        let start: Int64
        switch direction {
        case .forward: start = onLastMatch ? head + 1 : head
        case .backward: start = head - 1
        }
        findStatus = "Searching…"
        findProgress = 0
        let source = EditedBytesSource(buffer)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var lastReport = DispatchTime.now().uptimeNanoseconds
            let report: (Double) -> Void = { fraction in
                let now = DispatchTime.now().uptimeNanoseconds
                guard now - lastReport > 80_000_000 else { return }
                lastReport = now
                DispatchQueue.main.async {
                    guard let self, !token.isCancelled, self.findProgress != nil else { return }
                    self.findProgress = fraction
                }
            }
            let outcome: SearchOutcome
            switch sought {
            case .bytes(let pattern):
                outcome = ByteSearcher.find(pattern, in: source, startingAt: start, direction: direction, wraps: true,
                                            isCancelled: { token.isCancelled }, progress: report)
            case .number(let query):
                outcome = NumberSearcher.find(query, in: source, startingAt: start, direction: direction, wraps: true,
                                              isCancelled: { token.isCancelled }, progress: report)
            }
            DispatchQueue.main.async {
                guard let self, !token.isCancelled else { return }
                self.findCancellation = nil
                self.findProgress = nil
                switch outcome {
                case .found(let range):
                    self.showMatch(range, searchedFrom: start, direction: direction)
                case .notFound:
                    self.lastMatch = nil
                    self.findStatus = "No match."
                case .cancelled:
                    self.findStatus = nil
                }
            }
        }
    }

    /// Selects the bytes a search found, brings them to the middle of the dump, and says where they are.
    private func showMatch(_ range: Range<Int64>, searchedFrom start: Int64, direction: SearchDirection) {
        guard range.upperBound <= length else { return }
        lastMatch = range
        selection = ByteSelection(anchor: range.lowerBound, head: range.upperBound - 1)
        reveal = BytesRevealRequest(offset: range.lowerBound, centered: true)
        if mode == .map { mode = .hex }
        if mode == .structure { followSelection(scroll: true) }
        var text = "Found at 0x\(String(range.lowerBound, radix: 16, uppercase: true)) (\(range.lowerBound))"
        switch direction {
        case .forward where range.lowerBound < start: text += " · started again from the top"
        case .backward where range.lowerBound > start: text += " · started again from the end"
        default: break
        }
        findStatus = text
    }

    // MARK: Copying

    /// Puts the selected bytes on the pasteboard as `format`.
    func copySelection(as format: ByteExportFormat) {
        guard let buffer, let selection else { return }
        guard selection.count <= Int64(ByteExport.maxBytes) else {
            notice = "That is more than can be copied at once: \(ByteExport.maxBytes / 1_048_576) MB. Select less."
            return
        }
        let text = ByteExport.string(buffer.read(selection.range), as: format)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    // MARK: What was chosen last time

    fileprivate static func storedFlag(_ key: String, default value: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? value
    }

    fileprivate static func storedInt(_ key: String, default value: Int) -> Int {
        UserDefaults.standard.object(forKey: key) as? Int ?? value
    }

    private static func storedMode() -> BytesMode {
        BytesMode(rawValue: UserDefaults.standard.string(forKey: "bytes.mode") ?? "") ?? .hex
    }

    /// Binary is the Bits outlook's, so a stored binary falls back to hex.
    private static func storedRadix() -> ByteRadix {
        let radix = ByteRadix(rawValue: UserDefaults.standard.string(forKey: "bytes.radix") ?? "") ?? .hex
        return radix == .binary ? .hex : radix
    }

    private static func storedColoring() -> ByteMapColoring {
        ByteMapColoring(rawValue: UserDefaults.standard.string(forKey: "bytes.mapColoring") ?? "") ?? .byteClass
    }

    private static func storedFindKind() -> FindKind {
        FindKind(rawValue: UserDefaults.standard.string(forKey: "bytes.findKind") ?? "") ?? .hex
    }

    private static func storedFindEncoding() -> SearchPattern.TextEncoding {
        SearchPattern.TextEncoding(rawValue: UserDefaults.standard.string(forKey: "bytes.findEncoding") ?? "") ?? .utf8
    }

    private static func storedEndianness() -> Endianness {
        Endianness(rawValue: UserDefaults.standard.string(forKey: "bytes.endianness") ?? "") ?? .little
    }
}
