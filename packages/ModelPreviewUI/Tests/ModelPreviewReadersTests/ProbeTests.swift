import Foundation
import XCTest
@testable import ModelPreviewReaders

final class ProbeTests: XCTestCase {
    private func share(_ url: URL) throws -> URL {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: "//localhost/C$"), "no administrative share")
        let path = "//localhost/" + url.path.replacingOccurrences(of: ":", with: "$")
        XCTAssertTrue(FileManager.default.fileExists(atPath: path), path)
        return URL(fileURLWithPath: path)
    }

    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("probe-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func testTextureOnAShare() throws {
        let folder = try folder()
        try Data([2]).write(to: folder.appendingPathComponent("inside.png"))
        XCTAssertEqual(ModelReaderResources.files(in: folder)("inside.png", 10), Data([2]), "local")
        XCTAssertEqual(ModelReaderResources.files(in: try share(folder))("inside.png", 10), Data([2]), "share")
    }
}
