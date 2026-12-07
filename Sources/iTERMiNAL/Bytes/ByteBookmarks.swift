import Foundation

/// A named, coloured run of bytes in a file, to come back to.
///
/// Kept by offset: bytes inserted or deleted before a bookmark leave it where it was, as in other hex editors.
struct ByteBookmark: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var offset: Int64
    var length: Int64
    /// An index into `ByteBookmarks.palette`.
    var color: Int

    var range: Range<Int64> { offset..<(offset + max(length, 1)) }
}

enum ByteBookmarks {
    /// The colours, as 0xRRGGBB: yellow, green, blue, purple, pink, orange.
    static let palette: [UInt32] = [0xFFD60A, 0x30D158, 0x0A84FF, 0xBF5AF2, 0xFF375F, 0xFF9F0A]
    static let paletteNames = ["Yellow", "Green", "Blue", "Purple", "Pink", "Orange"]
    /// The most bookmarks in one file, and the most files that keep them.
    static let maxPerFile = 1000
    static let maxFiles = 200
    static let defaultsKey = "bytes.bookmarks"

    /// "0x1F40 · 16 bytes", the name a bookmark has until it is given one.
    static func defaultName(offset: Int64, length: Int64) -> String {
        "0x" + String(offset, radix: 16, uppercase: true) + (length > 1 ? " · \(length) bytes" : "")
    }

    /// A bookmark for the selection, coloured after the last one made, so that ones made one after another differ.
    static func make(offset: Int64, length: Int64, after existing: [ByteBookmark]) -> ByteBookmark {
        let color = existing.last.map { ($0.color + 1) % palette.count } ?? 0
        return ByteBookmark(name: defaultName(offset: offset, length: length), offset: offset, length: max(length, 1), color: color)
    }

    /// In order of where they start.
    static func sorted(_ bookmarks: [ByteBookmark]) -> [ByteBookmark] {
        bookmarks.sorted { $0.offset != $1.offset ? $0.offset < $1.offset : $0.length < $1.length }
    }

    /// The first bookmark that starts after `offset`, round to the first.
    static func next(after offset: Int64, in bookmarks: [ByteBookmark]) -> ByteBookmark? {
        let ordered = sorted(bookmarks)
        return ordered.first { $0.offset > offset } ?? ordered.first
    }

    /// The last bookmark that starts before `offset`, round to the last.
    static func previous(before offset: Int64, in bookmarks: [ByteBookmark]) -> ByteBookmark? {
        let ordered = sorted(bookmarks)
        return ordered.last { $0.offset < offset } ?? ordered.last
    }

    /// The bookmarks that reach into a file of `length` bytes: one past its end is of no use.
    static func within(_ bookmarks: [ByteBookmark], length: Int64) -> [ByteBookmark] {
        bookmarks.filter { $0.offset < length }
    }

    // MARK: Keeping them

    /// The key a file's bookmarks are kept under: its full path, with links followed.
    static func fileKey(_ url: URL) -> String {
        url.resolvingSymlinksInPath().standardizedFileURL.path
    }

    /// What is kept: each file's bookmarks, and the order the files were last changed in, most recent last.
    struct Store: Codable, Equatable {
        var files: [String: [ByteBookmark]] = [:]
        var order: [String] = []

        func bookmarks(for key: String) -> [ByteBookmark] { files[key] ?? [] }

        /// Sets a file's bookmarks; none removes the file. The files changed longest ago go past `maxFiles`.
        mutating func set(_ bookmarks: [ByteBookmark], for key: String) {
            order.removeAll { $0 == key }
            if bookmarks.isEmpty {
                files[key] = nil
                return
            }
            files[key] = Array(bookmarks.prefix(ByteBookmarks.maxPerFile))
            order.append(key)
            while order.count > ByteBookmarks.maxFiles {
                files[order.removeFirst()] = nil
            }
        }
    }

    static func load(from defaults: UserDefaults) -> Store {
        guard let data = defaults.data(forKey: defaultsKey),
              let store = try? JSONDecoder().decode(Store.self, from: data) else { return Store() }
        return store
    }

    static func save(_ store: Store, to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(store) { defaults.set(data, forKey: defaultsKey) }
    }
}
