import Darwin
import Foundation
import XCTest
@testable import iTERMiNAL

final class EvidenceSummaryTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    func testReviewUsesOnlySelectedExcerptsAndOpaqueIdentifiers() throws {
        let prefix = Data("DO NOT SEND\n".utf8)
        let excerpt = Data("chosen 🧪\npassword=hunter2\n".utf8)
        let (folder, manifest) = try capture(prefix + excerpt + Data("also unselected".utf8), named: "private-file.log")
        let source = try select(folder, manifest, Int64(prefix.count)..<Int64(prefix.count + excerpt.count))
        let (otherFolder, otherManifest) = try capture(Data("second package".utf8), named: "second-private-file.log")
        let other = try select(otherFolder, otherManifest, 0..<6)
        let route = try AssistantRoute(baseURL: "http://127.0.0.1/v1", model: "fixture")
        let request = try AssistantRequest(route: route, messages: [
            .init(role: "system", content: "Summarize"),
            .init(role: "user", content: source.message.content),
            .init(role: "user", content: other.message.content),
            .init(role: "user", content: "Summarize"),
        ], temperature: nil)

        XCTAssertEqual(source.excerpt, "UTF-8 excerpt\nchosen 🧪\npassword=[redacted]\n")
        XCTAssertEqual(other.excerpt, "UTF-8 excerpt\nsecond")
        let wire = String(decoding: request.body, as: UTF8.self)
        for omitted in [manifest.record.name, manifest.record.sourcePath, manifest.record.id.uuidString,
                        manifest.record.sha256, "DO NOT SEND", "also unselected", "hunter2"] {
            XCTAssertFalse(wire.contains(omitted), "The outbound request must omit \(omitted).")
        }
        XCTAssertEqual(try EvidenceSummarySource.approved([source, other], in: request).map(\.id), [source.id, other.id])
        let masked = try request.excludingMessages(at: [], replacing: [
            1: source.message.content.replacingOccurrences(of: "🧪", with: "[redacted]")
        ])
        XCTAssertEqual(try EvidenceSummarySource.approved([source, other], in: masked).map(\.id), [source.id, other.id])
        let changed = try request.excludingMessages(at: [], replacing: [1: source.message.content + " extra"])
        XCTAssertThrowsError(try EvidenceSummarySource.approved([source, other], in: changed)) { error in
            guard case EvidenceSummaryFailure.alteredExcerpt = error else {
                return XCTFail("Expected an altered excerpt error, got \(error)")
            }
        }
        let excluded = try request.excludingMessages(at: [1])
        let approved = try EvidenceSummarySource.approved([source, other], in: excluded)
        XCTAssertEqual(approved.map(\.id), [other.id])
        let result = EvidenceSummaryResult(text: "[\(other.id)] [\(source.id)] [e-invented] [\(other.id)]", approved: approved)
        XCTAssertEqual(result.citations.map(\.id), [other.id, source.id, "e-invented"])
        XCTAssertNotNil(result.citations[0].source)
        XCTAssertNil(result.citations[1].source)
        XCTAssertNil(result.citations[2].source)
        let empty = try request.excludingMessages(at: [1, 2])
        XCTAssertThrowsError(try EvidenceSummarySource.approved([source, other], in: empty))
    }

    @MainActor
    func testMovedCitationOpensExactReadOnlyRangeAndRejectsDifferentIdentity() throws {
        let content = Data("outside excerpt rest".utf8)
        let (folder, manifest) = try capture(content, named: "original.txt")
        let source = try select(folder, manifest, 8..<15)
        let moved = root.appendingPathComponent("Moved.iterminal-evidence", isDirectory: true)
        try FileManager.default.moveItem(at: folder, to: moved)
        XCTAssertThrowsError(try source.locator.verify(in: folder))
        let verified = try source.locator.verify(in: moved)
        let viewer = BytesViewerModel(persistsMode: false)
        defer { viewer.close() }
        try viewer.openEvidenceCitation(moved, verified: verified, locator: source.locator)
        XCTAssertEqual(viewer.evidence?.record.id, manifest.record.id)
        XCTAssertEqual(viewer.selection?.range, 8..<15)
        XCTAssertEqual(viewer.buffer?.read(8..<15), Array("excerpt".utf8))
        XCTAssertFalse(viewer.isWritable)
        let (different, _) = try capture(content, named: "same-bytes.txt")
        XCTAssertThrowsError(try source.locator.verify(in: different))
    }

    @MainActor
    func testTamperingAfterVerificationBlocksOpeningAndApproval() throws {
        let (folder, manifest) = try capture(Data("evidence bytes".utf8), named: "payload.txt")
        let source = try select(folder, manifest, 0..<8)
        let verified = try source.locator.verify(in: folder)
        let file = EvidencePackage.payload(in: folder)
        XCTAssertEqual(chmod(file.path, 0o600), 0)
        let writer = try FileHandle(forWritingTo: file)
        try writer.write(contentsOf: Data("E".utf8))
        try writer.close()
        let viewer = BytesViewerModel(persistsMode: false)
        XCTAssertThrowsError(try viewer.openEvidenceCitation(folder, verified: verified, locator: source.locator))
        XCTAssertFalse(viewer.hasFile)
        XCTAssertThrowsError(try source.locator.verify(in: folder))
        let route = try AssistantRoute(baseURL: "http://127.0.0.1/v1", model: "fixture")
        let request = try AssistantRequest(route: route, messages: [
            .init(role: "user", content: source.message.content),
            .init(role: "user", content: "Summarize"),
        ], temperature: nil)
        XCTAssertThrowsError(try EvidenceSummarySource.approved([source], in: request))
    }

    func testBinaryRangeBoundariesCancellationAndSeparateExport() throws {
        let (folder, manifest) = try capture(Data([0xee, 0x00, 0xff, 0x7f, 0x77]), named: "bin.dat")
        XCTAssertThrowsError(try EvidenceExcerptLocator(record: manifest.record, range: 3..<6))
        XCTAssertThrowsError(try EvidenceExcerptLocator(record: manifest.record, range: 3..<3))
        XCTAssertThrowsError(try EvidenceExcerptLocator(record: manifest.record, range: -1..<3))
        let source = try select(folder, manifest, 1..<4)
        XCTAssertEqual(source.excerpt, "Hex excerpt\n00 FF 7F")
        XCTAssertThrowsError(try source.locator.verify(in: folder, cancelled: { true })) { error in
            XCTAssertTrue(error is CancellationError)
        }
        let result = EvidenceSummaryResult(text: "Summary [\(source.id)]", approved: [source])
        XCTAssertThrowsError(try result.save(to: folder.appendingPathComponent("Summary.txt")))
        let alias = root.appendingPathComponent("alias", isDirectory: true)
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: folder)
        XCTAssertThrowsError(try result.save(to: alias.appendingPathComponent("Summary.txt")))
        let destination = root.appendingPathComponent("Summary.txt")
        try result.save(to: destination)
        let saved = try String(contentsOf: destination, encoding: .utf8)
        XCTAssertTrue(saved.contains(manifest.record.id.uuidString))
        XCTAssertTrue(saved.contains(manifest.record.sha256))
        XCTAssertTrue(saved.contains("Bytes 1–3"))
        XCTAssertEqual(try EvidencePackage.verify(folder).0, manifest)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("Summary.txt").path))
    }

    private func capture(_ data: Data, named name: String) throws -> (URL, EvidenceManifest) {
        let original = root.appendingPathComponent(name)
        try data.write(to: original)
        let folder = root.appendingPathComponent(UUID().uuidString + ".iterminal-evidence", isDirectory: true)
        return (folder, try EvidencePackage.capture(from: original, to: folder, actor: "Fixture"))
    }

    private func select(_ folder: URL, _ manifest: EvidenceManifest, _ range: Range<Int64>) throws -> EvidenceSummarySource {
        try EvidenceSummarySource(package: folder, locator: EvidenceExcerptLocator(record: manifest.record, range: range))
    }
}
