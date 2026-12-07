import Foundation

/// One field of a file's structure: a name, the bytes it covers, and what they say.
///
/// A parser turns a file into a tree of these, and the Structure outlook shows the
/// tree beside the dump: click a field and its bytes are selected; select bytes and
/// the field that holds them lights up. So every node is a run of the file, and the
/// whole job of a parser is to be right about which run.
///
/// Foundation only, like the parsers, so CI checks them.
struct FieldNode: Identifiable {
    enum Kind: String, Equatable {
        /// A group of other fields: a header, a chunk, a packet.
        case container
        case integer
        case text
        case bytes
        /// Bits with meanings: the flags of a TCP segment.
        case flags
        /// A signature that says what the file is.
        case magic
        case checksum
        /// A network or hardware address.
        case address
        case time
        case padding
        /// Something wrong with the file here: cut off, out of range, not what it should be.
        case problem
    }

    /// How a node holds its children.
    enum Children {
        case none
        case list([FieldNode])
        /// Worked out when first looked at. A capture of a million packets does not
        /// have every packet's headers made when it is opened; each packet is
        /// dissected when someone opens it.
        case deferred(DeferredChildren)
    }

    /// Stable across a re-parse of the same file, so what is expanded stays expanded:
    /// built from the path to the field, never from a counter that could shift.
    let id: String
    var name: String
    var offset: Int64
    var length: Int64
    var kind: Kind
    /// What the bytes say, in words: "1460", "10.0.0.1", "SYN, ACK".
    var value: String?
    /// What to know about it: why it has this value, what is wrong with it.
    var note: String?
    var children: Children
    /// Bytes this field stands for that can be saved as a file of their own, when there are any: a stream as
    /// it is stored, or as it is once decoded.
    var export: FieldExport?

    init(id: String, name: String, offset: Int64, length: Int64, kind: Kind = .container,
         value: String? = nil, note: String? = nil, children: Children = .none, export: FieldExport? = nil) {
        self.id = id
        self.name = name
        self.offset = offset
        self.length = max(0, length)
        self.kind = kind
        self.value = value
        self.note = note
        self.children = children
        self.export = export
    }

    /// One past the last byte.
    var end: Int64 { offset + length }

    /// The last byte it covers; a field with no bytes is at its offset.
    var lastByte: Int64 { max(offset, offset + length - 1) }

    var isExpandable: Bool {
        switch children {
        case .none: return false
        case .list(let list): return !list.isEmpty
        case .deferred: return true
        }
    }

    /// The children, made now if they were being kept for later.
    func resolvedChildren() -> [FieldNode] {
        switch children {
        case .none: return []
        case .list(let list): return list
        case .deferred(let deferred): return deferred.nodes
        }
    }
}

/// What a field's bytes can be saved as: a run of the file as it is, or bytes made from it (a stream decoded).
/// Made only when asked for, so a tree of a thousand streams decodes none of them until one is saved.
final class FieldExport {
    enum Content {
        /// These bytes of the file, as they are.
        case range(Range<Int64>)
        /// Bytes worked out from the file, or why they could not be.
        case made(() -> Result<[UInt8], Failure>)
    }

    /// Why bytes could not be made, in words.
    struct Failure: Error, Equatable {
        let words: String
    }

    /// A file name to offer: "object-12.jpg".
    let suggestedName: String
    let content: Content
    /// What the menu says: "Save Decoded Stream As…".
    let what: String

    init(suggestedName: String, what: String, content: Content) {
        self.suggestedName = suggestedName
        self.what = what
        self.content = content
    }

    /// The extension for a file of the kind `FormatDetector` names, so a saved file opens in the right program.
    static func fileExtension(forFormat id: String?) -> String {
        guard let id else { return "bin" }
        return renamed[id] ?? (asNamed.contains(id) ? id : "bin")
    }

    private static let renamed: [String: String] = ["jpeg": "jpg", "gzip": "gz", "zstd": "zst", "bzip2": "bz2", "midi": "mid", "sqlite": "db", "text": "txt",
                                                    "script": "txt", "cfb": "ole", "matroska": "mkv", "pe": "exe", "macho": "macho", "bplist": "plist"]
    private static let asNamed: Set<String> = ["png", "gif", "bmp", "tiff", "webp", "pdf", "zip", "7z", "rar", "tar", "xml", "rtf", "html", "jp2", "jxl", "heic",
                                               "avif", "mp4", "wav", "avi", "ico", "flac", "ogg", "wasm", "pcap", "pcapng", "woff", "woff2", "otf", "ps",
                                               "class", "mp3", "xz", "lz4", "elf"]
}

/// Children that are made the first time they are asked for, and kept.
final class DeferredChildren {
    private let make: () -> [FieldNode]
    private var made: [FieldNode]?
    private let lock = NSLock()

    init(_ make: @escaping () -> [FieldNode]) {
        self.make = make
    }

    var nodes: [FieldNode] {
        lock.lock()
        defer { lock.unlock() }
        if let made { return made }
        let fresh = make()
        made = fresh
        return fresh
    }
}

extension FieldNode {
    /// The nodes, outermost first, that hold the byte at `offset`; none if no field does.
    /// Looks inside deferred children on the way, so a byte inside a packet finds
    /// the packet's own field, but only that packet is dissected.
    static func chain(containing offset: Int64, in roots: [FieldNode], maxDepth: Int = 64) -> [FieldNode] {
        var chain: [FieldNode] = []
        var level = roots
        while chain.count < maxDepth, let hit = node(containing: offset, among: level) {
            chain.append(hit)
            level = hit.resolvedChildren()
            if level.isEmpty { break }
        }
        return chain
    }

    /// The node among `siblings` that holds the byte at `offset`. Siblings are in file
    /// order, which is what lets a million packets be searched in twenty steps; a few
    /// that overlap (two fields sharing a byte) are looked through.
    static func node(containing offset: Int64, among siblings: [FieldNode]) -> FieldNode? {
        index(containing: offset, among: siblings).map { siblings[$0] }
    }
}
