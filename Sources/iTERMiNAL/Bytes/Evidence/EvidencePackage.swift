import CryptoKit
import Darwin
import Foundation

struct EvidenceTime: Codable, Equatable {
    let utc: Date
    let zone: String
    let offsetSeconds: Int

    var isValid: Bool { (-86_400...86_400).contains(offsetSeconds) && !zone.isEmpty }

    init(_ date: Date = Date(), zone: TimeZone = .current) {
        utc = date
        self.zone = zone.identifier
        offsetSeconds = zone.secondsFromGMT(for: date)
    }
}

struct EvidenceMetadata: Codable, Equatable {
    let bytes: Int64
    let device: Int64
    let inode: UInt64
    let owner: UInt32
    let group: UInt32
    let permissions: UInt16
    let links: UInt16
    let flags: UInt32
    let created: Date
    let modified: Date
    let statusChanged: Date
    let xattrNames: [String]
    let xattrWarning: String?
    let xattrValues: [String: Data]?

    init(status: stat, source: FileByteSource, includeAttributeValues: Bool) {
        let identity = FileIdentity(status)
        bytes = identity.size
        device = identity.device
        inode = identity.inode
        owner = status.st_uid
        group = status.st_gid
        permissions = status.st_mode & 0o7777
        links = status.st_nlink
        flags = status.st_flags
        func date(_ time: timespec) -> Date {
            Date(timeIntervalSince1970: Double(time.tv_sec) + Double(time.tv_nsec) / 1_000_000_000)
        }
        created = date(status.st_birthtimespec)
        modified = date(status.st_mtimespec)
        statusChanged = date(status.st_ctimespec)
        let attrs = source.extendedAttributeNames()
        xattrNames = attrs.names
        var warning = attrs.warning
        var values: [String: Data] = [:]
        if includeAttributeValues {
            var budget = 256 << 10
            var skipped = 0
            for name in attrs.names {
                if let value = source.extendedAttributeValue(name, limit: min(64 << 10, budget)) {
                    values[name] = value
                    budget -= value.count
                } else {
                    skipped += 1
                }
            }
            if skipped > 0 { warning = "\(skipped) attribute values were inaccessible or exceeded the size limit." }
        }
        xattrValues = includeAttributeValues ? values : nil
        xattrWarning = warning
    }
}

struct EvidenceRecord: Codable, Equatable {
    struct Parent: Codable, Equatable {
        let id: UUID
        let sha256: String
    }

    let id: UUID
    let name: String
    let sourcePath: String
    let started: EvidenceTime
    let captured: EvidenceTime
    let sha256: String
    let metadata: EvidenceMetadata
    let parent: Parent?
}

struct EvidenceEvent: Codable, Equatable, Identifiable {
    enum Action: String, Codable {
        case acquired = "Acquired original"
        case derived = "Captured derivative"
        case transfer = "Recorded transfer"
    }

    struct Entry: Codable, Equatable {
        let id: UUID
        let previousHash: String
        let time: EvidenceTime
        let action: Action
        let actor: String
        let recipient: String?
    }

    let entry: Entry
    let hash: String
    var id: UUID { entry.id }
}

struct EvidenceManifest: Codable, Equatable {
    let version: Int
    let record: EvidenceRecord
    private(set) var events: [EvidenceEvent]

    init(record: EvidenceRecord) {
        version = 1
        self.record = record
        events = []
    }

    mutating func append(_ action: EvidenceEvent.Action, actor: String, recipient: String? = nil) throws {
        let previousHash = try events.last?.hash ?? EvidencePackage.digest(EvidencePackage.encode(record))
        let entry = EvidenceEvent.Entry(id: UUID(), previousHash: previousHash, time: EvidenceTime(),
                                        action: action, actor: actor, recipient: recipient)
        events.append(EvidenceEvent(entry: entry, hash: try EvidencePackage.digest(EvidencePackage.encode(entry))))
    }

    func validate() throws {
        guard version == 1, record.metadata.bytes >= 0,
              record.started.isValid, record.captured.isValid,
              EvidencePackage.isDigest(record.sha256),
              record.parent.map({ $0.id != record.id && EvidencePackage.isDigest($0.sha256) }) ?? true,
              events.first?.entry.action == (record.parent == nil ? .acquired : .derived) else {
            throw EvidencePackage.Failure.invalidRecord
        }
        var previous = try EvidencePackage.digest(EvidencePackage.encode(record))
        var ids: Set<UUID> = []
        for (index, event) in events.enumerated() {
            let entry = event.entry
            guard ids.insert(entry.id).inserted, entry.time.isValid,
                  !entry.actor.isEmpty, entry.previousHash == previous,
                  try event.hash == EvidencePackage.digest(EvidencePackage.encode(entry)),
                  index == 0 ? entry.recipient == nil
                             : entry.action == .transfer && !(entry.recipient ?? "").isEmpty else {
                throw EvidencePackage.Failure.invalidRecord
            }
            previous = event.hash
        }
    }
}

enum EvidencePackage {
    static let pathExtension = "iterminal-evidence"
    private static let manifestName = "record.json"
    private static let payloadName = "payload"
    private static let manifestLimit: Int64 = 4 << 20

    enum Failure: LocalizedError {
        case invalidRecord, changedSource, incompleteRead, mismatch, invalidDestination, missingActor
        case unreadable(String)
        case system(String, Int32)

        var errorDescription: String? {
            switch self {
            case .invalidRecord: return "The evidence record is missing, too large, or could not be validated."
            case .changedSource: return "The source changed during the read."
            case .incompleteRead: return "The file could not be read completely."
            case .mismatch: return "The file size or SHA-256 differs from the evidence record."
            case .invalidDestination: return "Choose a new evidence folder outside existing evidence folders."
            case .missingActor: return "Enter the name of the person performing this action."
            case .unreadable(let reason): return reason
            case .system(let operation, let code): return "\(operation) failed (errno \(code))."
            }
        }
    }

    static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(value)
    }

    static func digest(_ data: Data) -> String { hex(SHA256.hash(data: data)) }

    fileprivate static func isDigest(_ text: String) -> Bool {
        text.utf8.count == 64 && text.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    private static func hex(_ digest: SHA256.Digest) -> String {
        digest.map { String(format: "%02x", $0) }.joined()
    }

    static func isPackage(_ url: URL) -> Bool { url.pathExtension.lowercased() == pathExtension }

    static func containingPackage(_ url: URL) -> URL? {
        // Check both paths for aliases pointing into or out of an evidence folder.
        for path in [url.standardizedFileURL, url.resolvingSymlinksInPath().standardizedFileURL] {
            var current = path
            while current.path != "/" && !current.path.isEmpty {
                if isPackage(current) { return current }
                current = current.deletingLastPathComponent()
            }
        }
        return nil
    }

    static func payload(in package: URL) -> URL {
        package.appendingPathComponent(payloadName, isDirectory: false)
    }

    static func source(at url: URL, noFollow: Bool = false) throws -> FileByteSource {
        switch FileByteSource.opening(path: url.path, caching: false, allowEmpty: true, noFollow: noFollow) {
        case .success(let input): return input
        case .failure(let reason): throw Failure.unreadable(BytesFilePolicy.message(reason, name: url.lastPathComponent))
        }
    }

    /// Hash a single stable read of the data fork, optionally writing those same bytes in bounded chunks.
    static func hash(_ source: FileByteSource, writingTo output: FileHandle? = nil,
                     cancelled: () -> Bool = { false }, progress: (Int64) -> Void = { _ in }) throws -> String {
        guard let status = source.fileStatus() else { throw Failure.changedSource }
        try check(source, against: status)
        var sha = SHA256()
        var offset: Int64 = 0
        while offset < source.count {
            if cancelled() { throw CancellationError() }
            let end = offset + min(1 << 20, source.count - offset)
            let chunk = source.read(offset..<end)
            guard chunk.count == Int(end - offset) else { throw Failure.incompleteRead }
            let data = Data(chunk)
            sha.update(data: data)
            try output?.write(contentsOf: data)
            offset = end
            progress(offset)
        }
        if cancelled() { throw CancellationError() }
        try check(source, against: status)
        return hex(sha.finalize())
    }

    private static func check(_ source: FileByteSource, against status: stat?) throws {
        guard let current = source.fileStatus(), FileIdentity(current) == source.identity,
              source.staleness() == .unchanged else { throw Failure.changedSource }
        if let status,
           current.st_ctimespec.tv_sec != status.st_ctimespec.tv_sec ||
           current.st_ctimespec.tv_nsec != status.st_ctimespec.tv_nsec {
            throw Failure.changedSource
        }
    }

    /// Publish only a complete, independently re-read copy and its matching record.
    static func capture(from original: URL, to destination: URL, actor: String, parent: EvidenceRecord.Parent? = nil,
                        includeAttributeValues: Bool = false, cancelled: () -> Bool = { false },
                        progress: (Double) -> Void = { _ in }) throws -> EvidenceManifest {
        let actor = actor.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !actor.isEmpty else { throw Failure.missingActor }
        let folder = destination.deletingLastPathComponent()
        guard isPackage(destination), containingPackage(folder) == nil,
              containingPackage(original) == nil else { throw Failure.invalidDestination }
        let started = EvidenceTime()
        let originalSource = try source(at: original)
        guard let status = originalSource.fileStatus() else { throw Failure.incompleteRead }
        let metadata = EvidenceMetadata(status: status, source: originalSource, includeAttributeValues: includeAttributeValues)
        var temporaryPath = Array(folder.appendingPathComponent(".iterminal-incomplete-XXXXXX").path.utf8CString)
        guard mkdtemp(&temporaryPath) != nil else { throw Failure.system("Creating a staging folder", errno) }
        let staging = URL(fileURLWithPath: String(cString: temporaryPath), isDirectory: true)
        defer { try? FileManager.default.removeItem(at: staging) }
        let copy = payload(in: staging)
        let fd = open(copy.path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw Failure.system("Creating a staging file", errno) }
        let output = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        let count = Double(max(originalSource.count, 1))
        let digest = try hash(originalSource, writingTo: output, cancelled: cancelled) { progress(Double($0) / count / 2) }
        guard fchmod(fd, 0o400) == 0 else { throw Failure.system("Protecting the evidence copy", errno) }
        try output.synchronize()
        try output.close()
        let copySource = try source(at: copy, noFollow: true)
        guard copySource.count == originalSource.count,
              try hash(copySource, cancelled: cancelled, progress: { progress(0.5 + Double($0) / count / 2) }) == digest
        else { throw Failure.mismatch }
        try check(originalSource, against: status)

        let record = EvidenceRecord(id: UUID(), name: original.lastPathComponent, sourcePath: original.path,
                                    started: started, captured: EvidenceTime(), sha256: digest, metadata: metadata, parent: parent)
        var manifest = EvidenceManifest(record: record)
        try manifest.append(parent == nil ? .acquired : .derived, actor: actor)
        try write(manifest, in: staging)
        if cancelled() { throw CancellationError() }
        guard renamex_np(staging.path, destination.path, UInt32(RENAME_EXCL)) == 0 else {
            throw Failure.system("Publishing the evidence folder", errno)
        }
        progress(1)
        return manifest
    }

    static func read(_ package: URL) throws -> EvidenceManifest {
        let recordURL = package.appendingPathComponent(manifestName)
        let input = try source(at: recordURL, noFollow: true)
        guard input.count <= manifestLimit, let status = input.fileStatus() else { throw Failure.invalidRecord }
        let bytes = input.read(0..<input.count)
        guard bytes.count == Int(input.count) else { throw Failure.invalidRecord }
        try check(input, against: status)
        let manifest = try JSONDecoder().decode(EvidenceManifest.self, from: Data(bytes))
        try manifest.validate()
        return manifest
    }

    struct VerifiedPayload {
        let package: URL
        let manifest: EvidenceManifest
        let source: FileByteSource
        fileprivate let status: stat

        func checkUnchanged(_ input: FileByteSource? = nil) throws {
            let input = input ?? source
            guard input.identity == source.identity else { throw Failure.changedSource }
            try EvidencePackage.check(input, against: status)
        }

        func read(_ range: Range<Int64>) throws -> Data {
            guard !range.isEmpty, range.lowerBound >= 0, range.upperBound <= source.count else {
                throw Failure.incompleteRead
            }
            try checkUnchanged()
            let bytes = source.read(range)
            guard Int64(bytes.count) == range.upperBound - range.lowerBound else { throw Failure.incompleteRead }
            try checkUnchanged()
            return Data(bytes)
        }
    }

    static func verifiedPayload(
        _ package: URL, expectedID: UUID? = nil, expectedSHA256: String? = nil,
        cancelled: () -> Bool = { false }, progress: (Double) -> Void = { _ in }
    ) throws -> VerifiedPayload {
        let manifest = try read(package)
        guard expectedID.map({ $0 == manifest.record.id }) ?? true,
              expectedSHA256.map({ $0 == manifest.record.sha256 }) ?? true else {
            throw Failure.invalidRecord
        }
        let input = try source(at: payload(in: package), noFollow: true)
        guard let status = input.fileStatus(), input.count == manifest.record.metadata.bytes,
              try hash(input, cancelled: cancelled, progress: { progress(Double($0) / Double(max(input.count, 1))) }) == manifest.record.sha256
        else { throw Failure.mismatch }
        let verified = VerifiedPayload(package: package.standardizedFileURL, manifest: manifest, source: input, status: status)
        try verified.checkUnchanged()
        progress(1)
        return verified
    }

    static func verify(_ package: URL, cancelled: () -> Bool = { false },
                       progress: (Double) -> Void = { _ in }) throws -> (EvidenceManifest, FileIdentity) {
        let verified = try verifiedPayload(package, cancelled: cancelled, progress: progress)
        return (verified.manifest, verified.source.identity)
    }

    static func transfer(in package: URL, actor: String, recipient: String, expectedID: UUID,
                         cancelled: () -> Bool = { false }, progress: (Double) -> Void = { _ in }) throws -> EvidenceManifest {
        let actor = actor.trimmingCharacters(in: .whitespacesAndNewlines)
        let recipient = recipient.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !actor.isEmpty, !recipient.isEmpty else { throw Failure.missingActor }
        let lock = open(package.appendingPathComponent(".record-lock").path,
                        O_WRONLY | O_CREAT | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC, 0o600)
        guard lock >= 0 else { throw Failure.system("Opening the evidence record lock", errno) }
        defer { close(lock) }
        guard flock(lock, LOCK_EX | LOCK_NB) == 0 else { throw Failure.system("Locking the evidence record", errno) }
        var (manifest, _) = try verify(package, cancelled: cancelled, progress: progress)
        guard manifest.record.id == expectedID else { throw Failure.invalidRecord }
        try manifest.append(.transfer, actor: actor, recipient: recipient)
        if cancelled() { throw CancellationError() }
        try write(manifest, in: package)
        return manifest
    }

    private static func write(_ manifest: EvidenceManifest, in package: URL) throws {
        let data = try encode(manifest)
        guard data.count <= manifestLimit else { throw Failure.invalidRecord }
        try data.write(to: package.appendingPathComponent(manifestName), options: [.atomic])
    }
}
