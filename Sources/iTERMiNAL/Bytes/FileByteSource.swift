import Foundation

/// What names one file on disk and how much of it there was, noted when it was
/// opened so a later look can tell whether it is still the same file.
struct FileIdentity: Equatable {
    var device: Int64
    var inode: UInt64
    var size: Int64
    var modifiedSeconds: Int64
    var modifiedNanoseconds: Int64

    init(_ info: stat) {
        device = Int64(truncatingIfNeeded: info.st_dev)
        inode = UInt64(truncatingIfNeeded: info.st_ino)
        size = Int64(info.st_size)
        #if canImport(Darwin)
        modifiedSeconds = Int64(info.st_mtimespec.tv_sec)
        modifiedNanoseconds = Int64(info.st_mtimespec.tv_nsec)
        #else
        modifiedSeconds = Int64(info.st_mtim.tv_sec)
        modifiedNanoseconds = Int64(info.st_mtim.tv_nsec)
        #endif
    }
}

/// How the file on disk compares with what was opened.
enum Staleness: Equatable {
    case unchanged
    case grew
    case shrank
    /// The same size, written to since.
    case modified
    /// A different file now has the name: replaced by a save that renames, say.
    case replaced
    case missing
}

/// A regular file read in place, a page at a time.
///
/// Reads use `pread`, not a memory map. A mapped file that is truncated while it
/// is open kills the process with SIGBUS the moment a missing page is touched,
/// and nothing in Swift can catch that; a log being rotated or a drive being
/// ejected is all it takes. With `pread` the same event is a short read, which
/// the panel shows as missing bytes.
///
/// A small cache of whole pages keeps scrolling off the disk: a row is a few
/// bytes and the window a few kilobytes, so nearly every read is of a page just
/// read. One lock covers it, so the grid and a background scan can share a source,
/// though a scan that must not push the grid's pages out should have its own.
///
/// A source opened without the cache (`caching: false`) is for one pass over the
/// file, which reads each byte once and has no use for one. Its reads take no lock:
/// `pread` is told where to read, so any number of threads can read at once
/// without disturbing one another. Shared by the threads of the byte map's pass,
/// the one lock held every read in turn, and four threads ran no faster than one.
final class FileByteSource: ByteSource {
    static let pageSize = 64 * 1024
    /// 256 pages of 64 KB: 16 MB.
    static let maxCachedPages = 256

    let path: String
    let count: Int64
    let identity: FileIdentity
    /// Whether reads go through the page cache, and so through its lock.
    let caches: Bool

    private let descriptor: Int32
    private let lock = NSLock()
    private var pages: [Int64: Page] = [:]
    private var clock: UInt64 = 0

    private struct Page {
        var bytes: [UInt8]
        var lastUsed: UInt64
    }

    private init(path: String, descriptor: Int32, identity: FileIdentity, caches: Bool) {
        self.path = path
        self.descriptor = descriptor
        self.identity = identity
        self.count = identity.size
        self.caches = caches
    }

    deinit {
        _ = close(descriptor)
    }

    /// Opens `path` for reading, or says why not.
    ///
    /// The file is opened first and looked at second, through the descriptor, so
    /// what is checked is what is read: a name swapped for something else in
    /// between cannot get past. It is opened without waiting, so a named pipe
    /// with no writer is refused rather than waited on.
    ///
    /// `caching: false` opens it for a single pass over it, as the type says.
    static func opening(path: String, caching: Bool = true, allowEmpty: Bool = false, noFollow: Bool = false) -> Result<FileByteSource, BytesFilePolicy.Refusal> {
        let descriptor = openWithoutWaiting(path, noFollow: noFollow)
        guard descriptor >= 0 else {
            let code = errno
            // A socket cannot be opened at all; saying what it is beats "no such device".
            var info = stat()
            if stat(path, &info) == 0, let refusal = BytesFilePolicy.refusal(forMode: info.st_mode) {
                return .failure(refusal)
            }
            return .failure(.unreadable(code))
        }
        var info = stat()
        guard fstat(descriptor, &info) == 0 else {
            let code = errno
            _ = close(descriptor)
            return .failure(.unreadable(code))
        }
        if let refusal = BytesFilePolicy.refusal(forMode: info.st_mode) {
            _ = close(descriptor)
            return .failure(refusal)
        }
        guard allowEmpty || info.st_size > 0 else {
            _ = close(descriptor)
            return .failure(.empty)
        }
        return .success(FileByteSource(path: path, descriptor: descriptor, identity: FileIdentity(info), caches: caching))
    }

    func fileStatus() -> stat? {
        var info = stat()
        return fstat(descriptor, &info) == 0 ? info : nil
    }

    /// List attribute names only. Values can contain downloaded URLs, identifiers, or other private data.
    func extendedAttributeNames() -> (names: [String], warning: String?) {
        let size = flistxattr(descriptor, nil, 0, 0)
        guard size >= 0 else { return ([], "Extended attribute names unavailable (errno \(errno)).") }
        guard size <= 65_536 else { return ([], "Extended attribute name list exceeds 64 KiB.") }
        guard size > 0 else { return ([], nil) }
        var buffer = [CChar](repeating: 0, count: size)
        let count = flistxattr(descriptor, &buffer, buffer.count, 0)
        guard count > 0 else { return ([], "Extended attribute names could not be read consistently.") }
        let names = buffer.prefix(count).split(separator: 0).map {
            String(decoding: $0.map { UInt8(bitPattern: $0) }, as: UTF8.self)
        }
        return (names.sorted(), nil)
    }

    /// Reads an opted-in value up to the caller's remaining budget.
    func extendedAttributeValue(_ name: String, limit: Int) -> Data? {
        let size = fgetxattr(descriptor, name, nil, 0, 0, 0)
        guard size >= 0, size <= limit else { return nil }
        var data = Data(count: size)
        let got = data.withUnsafeMutableBytes { fgetxattr(descriptor, name, $0.baseAddress, $0.count, 0, 0) }
        return got == size ? data : nil
    }

    func read(_ range: Range<Int64>) -> [UInt8] {
        let limited = clamped(range)
        guard !limited.isEmpty else { return [] }
        guard caches else { return readDirect(limited) }
        var result: [UInt8] = []
        result.reserveCapacity(Int(limited.upperBound - limited.lowerBound))
        let pageSize = Int64(FileByteSource.pageSize)

        lock.lock()
        defer { lock.unlock() }
        var offset = limited.lowerBound
        while offset < limited.upperBound {
            let index = offset / pageSize
            guard let page = page(at: index) else { break }
            let pageStart = index * pageSize
            let from = Int(offset - pageStart)
            let to = Int(min(limited.upperBound - pageStart, Int64(page.count)))
            guard from < to else { break }
            result.append(contentsOf: page[from..<to])
            offset = pageStart + Int64(to)
            // A short page is the end of what can be read: stop, so the result
            // stays a prefix.
            if to < Int(min(pageSize, limited.upperBound - pageStart)) { break }
        }
        return result
    }

    /// How the file on disk compares with the one opened.
    func staleness() -> Staleness {
        var info = stat()
        guard stat(path, &info) == 0 else { return .missing }
        let now = FileIdentity(info)
        if now.device != identity.device || now.inode != identity.inode { return .replaced }
        if now.size > identity.size { return .grew }
        if now.size < identity.size { return .shrank }
        if now.modifiedSeconds != identity.modifiedSeconds
            || now.modifiedNanoseconds != identity.modifiedNanoseconds { return .modified }
        return .unchanged
    }

    /// `range`, already limited to the file, read straight from it with no cache
    /// and no lock. A read that comes back short ends it, so what is returned is
    /// the readable prefix, as from the cache.
    private func readDirect(_ range: Range<Int64>) -> [UInt8] {
        let want = Int(range.upperBound - range.lowerBound)
        return [UInt8](unsafeUninitializedCapacity: want) { buffer, initialized in
            var have = 0
            while have < want {
                let got = pread(descriptor, buffer.baseAddress! + have, want - have, off_t(range.lowerBound) + off_t(have))
                if got > 0 {
                    have += got
                } else if got < 0 && errno == EINTR {
                    continue
                } else {
                    break
                }
            }
            initialized = have
        }
    }

    /// Page `index`, from the cache or the file. The lock is held.
    private func page(at index: Int64) -> [UInt8]? {
        clock &+= 1
        if var cached = pages[index] {
            cached.lastUsed = clock
            pages[index] = cached
            return cached.bytes
        }
        let start = index * Int64(FileByteSource.pageSize)
        let want = Int(min(Int64(FileByteSource.pageSize), count - start))
        guard want > 0 else { return nil }

        var buffer = [UInt8](repeating: 0, count: want)
        var have = 0
        while have < want {
            let got = buffer.withUnsafeMutableBytes { raw in
                pread(descriptor, raw.baseAddress! + have, want - have, off_t(start) + off_t(have))
            }
            if got > 0 {
                have += got
            } else if got < 0 && errno == EINTR {
                continue
            } else {
                break
            }
        }
        // A page that came back short is not kept: the file may grow back.
        guard have == want else { return have > 0 ? Array(buffer[0..<have]) : nil }

        pages[index] = Page(bytes: buffer, lastUsed: clock)
        if pages.count > FileByteSource.maxCachedPages,
           let oldest = pages.min(by: { $0.value.lastUsed < $1.value.lastUsed })?.key {
            pages.removeValue(forKey: oldest)
        }
        return buffer
    }
}

/// `open` for reading that never waits, kept out of the class so the name means
/// the system call and not a method.
private func openWithoutWaiting(_ path: String, noFollow: Bool) -> Int32 {
    open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC | (noFollow ? O_NOFOLLOW : 0))
}
