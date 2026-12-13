import Combine
import Darwin
import XCTest
@testable import iTERMiNAL

final class EvidenceTests: XCTestCase {
    private var scratch: URL!

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: false)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: scratch)
    }

    func testCaptureLargeFileAndVerifyIndependentDigest() throws {
        let source = try sparseFile()
        let package = destination("large")
        let manifest = try EvidencePackage.capture(from: source, to: package, actor: "Acquisition operator")
        XCTAssertEqual(manifest.record.metadata.bytes, (129 << 20) + 11)
        XCTAssertEqual(manifest.record.sha256, try shasum(source))
        XCTAssertEqual(manifest.record.sha256, try shasum(EvidencePackage.payload(in: package)))
        XCTAssertEqual(try EvidencePackage.verify(package).0, manifest)
        XCTAssertEqual(manifest.events.map(\.entry.action), [.acquired])
        XCTAssertLessThanOrEqual(manifest.record.started.utc, manifest.record.captured.utc)
        XCTAssertEqual(TimeZone(identifier: manifest.record.captured.zone)?.secondsFromGMT(for: manifest.record.captured.utc),
                       manifest.record.captured.offsetSeconds)
        let mode = try FileManager.default.attributesOfItem(atPath: EvidencePackage.payload(in: package).path)[.posixPermissions] as? NSNumber
        XCTAssertEqual(mode?.intValue, 0o400)
    }

    func testCancelledCopyAndCancelledReadbackLeaveNoPublishedOrStagedCopy() throws {
        for stopAt in [0.01, 0.55] {
            let source = try sparseFile(name: "interrupt-\(stopAt)")
            let package = destination("cancelled-\(stopAt)")
            var lastProgress: Double = 0
            XCTAssertThrowsError(try EvidencePackage.capture(from: source, to: package, actor: "Operator",
                cancelled: { lastProgress >= stopAt }, progress: { lastProgress = $0 })) {
                XCTAssertTrue($0 is CancellationError)
            }
            XCTAssertFalse(FileManager.default.fileExists(atPath: package.path))
        }
        XCTAssertFalse(try FileManager.default.contentsOfDirectory(atPath: scratch.path)
            .contains { $0.hasPrefix(".iterminal-capture-") })
    }

    func testInterruptedCaptureRecoveryRechecksIdentityAndPreservesCitation() throws {
        let original = try file("source.txt", bytes: Data("stable evidence".utf8))
        let package = destination("complete")
        let manifest = try EvidencePackage.capture(from: original, to: package, actor: "Operator")
        let locator = try EvidenceExcerptLocator(record: manifest.record, range: 0..<6)
        let stage = scratch.appendingPathComponent(".iterminal-capture-AB1234")
        try FileManager.default.moveItem(at: package, to: stage)
        let marker = stage.appendingPathComponent(".capture-lock")
        let fd = open(marker.path, O_RDWR | O_CREAT | O_EXCL, 0o600)
        XCTAssertGreaterThanOrEqual(fd, 0)
        guard fd >= 0 else { return }
        defer { close(fd) }

        XCTAssertEqual(flock(fd, LOCK_EX | LOCK_NB), 0)
        XCTAssertTrue(try EvidencePackage.interruptedCaptures(in: scratch).isEmpty)
        XCTAssertEqual(flock(fd, LOCK_UN), 0)
        let staged = try XCTUnwrap(EvidencePackage.interruptedCaptures(in: scratch).first)
        XCTAssertEqual(staged.status, .needsVerification)

        XCTAssertThrowsError(try EvidencePackage.recover(staged, cancelled: { true }))
        XCTAssertTrue(FileManager.default.fileExists(atPath: stage.path))
        let occupied = destination("Recovered-" + manifest.record.id.uuidString)
        try Data("keep".utf8).write(to: occupied)
        XCTAssertThrowsError(try EvidencePackage.recover(staged))
        XCTAssertEqual(try Data(contentsOf: occupied), Data("keep".utf8))
        try FileManager.default.removeItem(at: occupied)

        let restored = try EvidencePackage.recover(staged)
        // macOS may spell the same temporary directory as /var or /private/var.
        var recoveredInfo = stat()
        var expectedInfo = stat()
        XCTAssertEqual(stat(restored.path, &recoveredInfo), 0)
        XCTAssertEqual(stat(occupied.path, &expectedInfo), 0)
        XCTAssertEqual(recoveredInfo.st_dev, expectedInfo.st_dev)
        XCTAssertEqual(recoveredInfo.st_ino, expectedInfo.st_ino)
        XCTAssertEqual(try locator.verify(in: restored).read(0..<6), Data("stable".utf8))
        XCTAssertEqual(try EvidencePackage.read(restored), manifest)
        XCTAssertFalse(FileManager.default.fileExists(atPath: restored.appendingPathComponent(".capture-lock").path))
        XCTAssertThrowsError(try EvidencePackage.recover(staged))
    }

    func testInterruptedCaptureListingAndRecoveryRejectTampering() throws {
        let original = try file("source.txt", bytes: Data("original".utf8))
        let package = destination("complete")
        _ = try EvidencePackage.capture(from: original, to: package, actor: "Operator")
        let stage = scratch.appendingPathComponent(".iterminal-capture-AB1234")
        try FileManager.default.moveItem(at: package, to: stage)
        try Data().write(to: stage.appendingPathComponent(".capture-lock"))

        let legacy = scratch.appendingPathComponent(".iterminal-incomplete-CD5678")
        let partial = scratch.appendingPathComponent(".iterminal-capture-EF1234")
        for directory in [legacy, partial] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                                    attributes: [.posixPermissions: 0o700])
        }
        let alias = scratch.appendingPathComponent(".iterminal-capture-GH5678")
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: stage)
        let listed = try EvidencePackage.interruptedCaptures(in: scratch)
        XCTAssertEqual(listed.count, 3)
        XCTAssertEqual(listed.first { $0.id.lastPathComponent == legacy.lastPathComponent }?.status, .legacy)
        XCTAssertEqual(listed.first { $0.id.lastPathComponent == partial.lastPathComponent }?.status, .incomplete)
        let staged = try XCTUnwrap(listed.first { $0.status == .needsVerification })

        let payload = EvidencePackage.payload(in: stage)
        XCTAssertEqual(chmod(payload.path, 0o600), 0)
        try Data("modified".utf8).write(to: payload)
        XCTAssertThrowsError(try EvidencePackage.recover(staged))
        XCTAssertTrue(FileManager.default.fileExists(atPath: stage.path))

        try FileManager.default.moveItem(at: stage, to: scratch.appendingPathComponent("moved-aside"))
        try FileManager.default.createDirectory(at: stage, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        XCTAssertThrowsError(try EvidencePackage.recover(staged))
        XCTAssertEqual(try Data(contentsOf: original), Data("original".utf8))
    }

    func testTruncationDuringCaptureAndDestinationCollision() throws {
        let source = try sparseFile()
        let interrupted = destination("truncated")
        let handle = try FileHandle(forWritingTo: source)
        defer { try? handle.close() }
        var truncated = false
        XCTAssertThrowsError(try EvidencePackage.capture(from: source, to: interrupted, actor: "Operator", progress: { progress in
            if progress > 0, !truncated {
                truncated = true
                try? handle.truncate(atOffset: 16)
            }
        }))
        XCTAssertEqual(try handle.seekToEnd(), 16)
        XCTAssertFalse(FileManager.default.fileExists(atPath: interrupted.path))
        let existing = destination("existing")
        try Data("keep me".utf8).write(to: existing)
        XCTAssertThrowsError(try EvidencePackage.capture(from: source, to: existing, actor: "Operator"))
        XCTAssertEqual(try String(contentsOf: existing, encoding: .utf8), "keep me")
    }

    func testDerivationTransferAndEvidenceRecordTampering() throws {
        let source = try file("original", bytes: Data("a test file".utf8))
        let original = destination("original")
        let captured = try EvidencePackage.capture(from: source, to: original, actor: "Operator")
        let recipient = "Reviewer"
        let moved = try EvidencePackage.transfer(in: original, actor: "Operator", recipient: recipient,
                                                expectedID: captured.record.id)
        XCTAssertEqual(moved.events.last?.entry.recipient, recipient)
        XCTAssertEqual(moved.events.last?.entry.previousHash, moved.events.first?.hash)
        XCTAssertEqual(try EvidencePackage.verify(original).0, moved)
        let parent = EvidenceRecord.Parent(id: captured.record.id, sha256: captured.record.sha256)
        let derivativeSource = try file("derivative", bytes: Data("test file".utf8))
        let derivative = destination("derivative")
        let derived = try EvidencePackage.capture(from: derivativeSource, to: derivative, actor: recipient, parent: parent)
        XCTAssertEqual(try EvidencePackage.verify(derivative).0.record.parent, parent)
        XCTAssertEqual(derived.events.first?.entry.action, .derived)
        XCTAssertNotEqual(derived.record.sha256, parent.sha256)

        let record = original.appendingPathComponent("record.json")
        let json = try String(contentsOf: record, encoding: .utf8)
        try json.replacingOccurrences(of: recipient, with: "Changed").write(to: record, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try EvidencePackage.verify(original))
        try json.write(to: record, atomically: true, encoding: .utf8)
        let payload = EvidencePackage.payload(in: original)
        XCTAssertEqual(chmod(payload.path, 0o600), 0)
        try Data("b test file".utf8).write(to: payload)
        XCTAssertThrowsError(try EvidencePackage.verify(original))
    }

    @MainActor
    func testReadOnlyViewerAndSeparateBookmarks() throws {
        let source = try file("writable", bytes: Data([0x12, 0x34, 0x56]))
        let package = destination("read-only")
        _ = try EvidencePackage.capture(from: source, to: package, actor: "Operator")
        let (manifest, identity) = try EvidencePackage.verify(package)
        let model = BytesViewerModel()
        defer { model.close() }
        model.open(url: source)
        XCTAssertTrue(model.isWritable)
        model.open(url: EvidencePackage.payload(in: package))
        XCTAssertEqual(model.fileURL, source)
        try model.openEvidence(package, manifest: manifest, identity: identity)
        XCTAssertFalse(model.isWritable)
        model.select(ByteSelection(at: 0))
        model.fillSelection(with: 0xff)
        model.typeText("edit")
        model.deleteForward()
        model.undo()
        model.redo()
        model.revert()
        XCTAssertFalse(model.isDirty)
        XCTAssertEqual(model.inspectedRange(0..<3), [0x12, 0x34, 0x56])
        XCTAssertNil(model.saveNow())
        let recordURL = package.appendingPathComponent("record.json")
        let recordBefore = try Data(contentsOf: recordURL)
        let payloadBefore = try Data(contentsOf: EvidencePackage.payload(in: package))
        model.addBookmark()
        XCTAssertEqual(model.bookmarks.count, 1)
        if let bookmark = model.bookmarks.first { model.removeBookmark(bookmark.id) }
        XCTAssertEqual(try Data(contentsOf: recordURL), recordBefore)
        XCTAssertEqual(try Data(contentsOf: EvidencePackage.payload(in: package)), payloadBefore)
    }

    @MainActor
    func testWholeFileHashUsesSavedBytesAndPairedGoToCanReachTheRightTail() throws {
        let left = try file("left.bin", bytes: Data([0x12, 0x34]))
        let right = try file("right.bin", bytes: Data([0x12, 0x34, 0x56, 0x78]))
        let model = BytesViewerModel()
        let originalMode = UserDefaults.standard.object(forKey: "bytes.mode")
        defer {
            model.close()
            UserDefaults.standard.set(originalMode, forKey: "bytes.mode")
        }
        model.open(url: left)
        model.fillSelection(with: 0xff)
        XCTAssertTrue(model.isDirty)
        let digestReady = expectation(description: "File digest computed")
        let expected = try shasum(left)
        let observation = model.$wholeFileSHA256.compactMap { $0 }.sink { digest in
            XCTAssertEqual(digest, expected)
            digestReady.fulfill()
        }
        model.hashWholeFile()
        withExtendedLifetime(observation) { wait(for: [digestReady], timeout: 5) }

        model.mode = .compare
        model.compare(with: right)
        model.goToText = "3"
        model.goTo()
        XCTAssertEqual(model.reveal?.offset, 3)
        XCTAssertNil(model.selection)
    }

    func testMetadataExtendedAttributesRequireOptInForValues() throws {
        let source = try file("metadata", bytes: Data("content".utf8))
        let name = "com.iterminal.step9-test"
        let attribute = Data("private attribute".utf8)
        let result = attribute.withUnsafeBytes { setxattr(source.path, name, $0.baseAddress, $0.count, 0, 0) }
        XCTAssertEqual(result, 0)
        let namesOnly = try EvidencePackage.capture(from: source, to: destination("names"), actor: "Operator")
        XCTAssertTrue(namesOnly.record.metadata.xattrNames.contains(name))
        XCTAssertNil(namesOnly.record.metadata.xattrValues)
        let withValues = try EvidencePackage.capture(from: source, to: destination("values"), actor: "Operator",
                                                     includeAttributeValues: true)
        XCTAssertEqual(withValues.record.metadata.xattrValues?[name], attribute)
        XCTAssertEqual(namesOnly.record.sha256, withValues.record.sha256)
    }

    func testEmptyCaptureAndCompareTailsInBothDirections() throws {
        let url = try file("empty", bytes: Data())
        let package = destination("empty")
        let captured = try EvidencePackage.capture(from: url, to: package, actor: "Operator")
        XCTAssertEqual(captured.record.sha256, "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        XCTAssertEqual(try EvidencePackage.verify(package).0, captured)
        let longer = DataByteSource([0x00, 0x01, 0x02])
        let shorter = DataByteSource([0xff])
        for result in [ByteComparer.compare(shorter, longer), ByteComparer.compare(longer, shorter)] {
            XCTAssertEqual(result.runs, [0..<1])
            XCTAssertEqual(result.extra, 1..<3)
            XCTAssertEqual(result.next(after: 0), 1..<3)
        }
        XCTAssertFalse(ByteComparer.compare(shorter, DataByteSource([0x01]), maxRuns: 0).isIdentical)
    }

    func testSignatureAliasesMismatchesTruncationAndAmbiguity() {
        let jpeg = DataByteSource([0xff, 0xd8, 0xff] + [UInt8](repeating: 0, count: 32))
        XCTAssertTrue(EvidenceSignature.inspect(jpeg, name: "image.JPEG").extensionFinding.contains("consistent"))
        XCTAssertTrue(EvidenceSignature.inspect(jpeg, name: "image.png").extensionFinding.contains("Possible mismatch"))
        let partial = DataByteSource([0x89, 0x50, 0x4e])
        XCTAssertTrue(EvidenceSignature.inspect(partial, name: "image.png").extensionFinding.contains("inconclusive"))
        let zip = DataByteSource([0x50, 0x4b, 0x03, 0x04] + [UInt8](repeating: 0, count: 32))
        XCTAssertTrue(EvidenceSignature.inspect(zip, name: "container.docx").signature.contains("ZIP"))
        XCTAssertTrue(EvidenceSignature.inspect(zip, name: "container.docx").extensionFinding.contains("inconclusive"))
    }

    func testSampledEntropyLabelsMatchLayout() throws {
        var limits = ByteMapAnalyzer.Limits.standard
        limits.budget = 1024
        limits.sampleSize = 16
        let analysis = try XCTUnwrap(ByteMapAnalyzer.analyze(
            DataByteSource([UInt8](repeating: 42, count: 123_457)), limits: limits))
        XCTAssertTrue(analysis.isSampled)
        XCTAssertTrue(analysis.summaryLine.hasPrefix("Sampled:"))
        XCTAssertTrue(analysis.summaryLine.contains("graph windows"))
        XCTAssertTrue(analysis.summaryLine.contains(analysis.layout.windowRange(0).count.formatted()))
        XCTAssertTrue(analysis.summaryLine.contains(analysis.layout.windowRange(analysis.layout.windowCount - 1).count.formatted()))
        XCTAssertTrue(analysis.coverageNote?.contains("sampled") == true)
        XCTAssertTrue(analysis.windowLine(0).contains("bytes read"))
    }

    func testTimelineNormalizesOffsetsAndPreservesUnresolvedLines() throws {
        let lines = "2026-12-12T16:00:00.123456-0500 A\r\n2026-12-12 21:01:00 zone missing  \r\n2026-02-30T00:00:00Z invalid\nraw"
        let left = try file("left.log", bytes: Data(lines.utf8))
        let right = try file("right.log", bytes: Data("2026-12-12T22:00:00.123449+01:00 B\n".utf8) + Data([0xff, 0x0a]))
        let result = try EvidenceTimeline.read([left, right])
        XCTAssertEqual(result.events.count, 6)
        XCTAssertEqual(result.events.prefix(2).map(\.id.source), [right, left])
        XCTAssertTrue(result.events[2].original.hasSuffix("  "))
        if case .missingZone = result.events[2].time {} else { XCTFail("Expected unresolved zone") }
        if case .invalid = result.events[3].time {} else { XCTFail("Expected invalid date") }
        if case .missing = result.events[4].time {} else { XCTFail("Expected missing timestamp") }
        XCTAssertEqual(result.events[4].original, "raw")
        XCTAssertEqual(Data(base64Encoded: result.events[5].original), Data([0xff]))
        XCTAssertTrue(result.events[5].isBase64)
    }

    func testTimelineSamplesOnlyCompleteLines() throws {
        var bytes = Data("keep this line\n".utf8)
        bytes.append(Data(repeating: 0x78, count: Int(EvidenceTimeline.maxBytesPerFile)))
        let log = try file("sampled.log", bytes: bytes)
        let result = try EvidenceTimeline.read([log])
        XCTAssertEqual(result.events.map(\.original), ["keep this line"])
        XCTAssertTrue(result.notes.first?.contains("sampled") == true)
    }

    private func destination(_ name: String) -> URL {
        scratch.appendingPathComponent(name).appendingPathExtension(EvidencePackage.pathExtension)
    }

    private func file(_ name: String, bytes: Data) throws -> URL {
        let result = scratch.appendingPathComponent(name)
        try bytes.write(to: result)
        return result
    }

    private func sparseFile(name: String = "big.dat") throws -> URL {
        let source = try file(name, bytes: Data([0x12, 0x34]))
        let writer = try FileHandle(forWritingTo: source)
        try writer.seek(toOffset: 129 << 20)
        try writer.write(contentsOf: Data("tail marker".utf8))
        try writer.close()
        return source
    }

    private func shasum(_ path: URL) throws -> String {
        let tool = Process()
        let out = Pipe()
        tool.executableURL = URL(fileURLWithPath: "/usr/bin/shasum")
        tool.arguments = ["-a", "256", path.path]
        tool.standardOutput = out
        try tool.run()
        tool.waitUntilExit()
        XCTAssertEqual(tool.terminationStatus, 0)
        let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        return String(text.prefix(64))
    }
}
