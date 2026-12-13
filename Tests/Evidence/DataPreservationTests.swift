import Foundation
import XCTest
@testable import iTERMiNAL

final class DataPreservationTests: XCTestCase {
    func testSameFileTransferPreservesOriginal() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("original")
        let original = Data("original".utf8)
        try original.write(to: file)

        XCTAssertThrowsError(try StagedFileTransfer.copy(from: file, to: file))
        XCTAssertEqual(try Data(contentsOf: file), original)
    }

    func testFolderTransferIntoItselfLeavesNoStagingFiles() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let destination = directory.appendingPathComponent("nested")
        XCTAssertThrowsError(try StagedFileTransfer.copy(from: directory, to: destination))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path), [])
    }

    func testPublishRefusesAConcurrentDestinationAndCanPublishANewFile() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let destination = directory.appendingPathComponent("document")
        let staged = try StagedFileTransfer(to: destination)
        let payload = Data("payload".utf8)
        let existing = Data("existing".utf8)
        try payload.write(to: staged.file)
        try existing.write(to: destination)

        XCTAssertThrowsError(try staged.publish())
        XCTAssertEqual(try Data(contentsOf: destination), existing)
        XCTAssertEqual(try Data(contentsOf: staged.file), payload)

        try FileManager.default.removeItem(at: destination)
        try staged.publish()
        staged.cleanUp()
        XCTAssertEqual(try Data(contentsOf: destination), payload)
        XCTAssertFalse(FileManager.default.fileExists(atPath: staged.directory.path))
    }

    func testUnversionedStateDecodesAndFutureStateIsRejected() throws {
        let decoder = JSONDecoder()
        let original = try decoder.decode(AppStateSnapshot.self, from: Data(#"{"workspaces":[]}"#.utf8))
        XCTAssertNoThrow(try original.validateVersion())
        let future = try decoder.decode(
            AppStateSnapshot.self, from: Data(#"{"schemaVersion":999,"workspaces":[]}"#.utf8)
        )
        XCTAssertThrowsError(try future.validateVersion())
    }

    private func temporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        return directory
    }
}
