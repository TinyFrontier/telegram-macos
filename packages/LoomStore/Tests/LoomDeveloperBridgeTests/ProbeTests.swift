import Foundation
import XCTest
@testable import LoomDeveloperBridge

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

    func testDirectoryOnAShare() throws {
        let shared = try share(try folder())
        let folder = try DeveloperDirectory.privateFolder(shared.appendingPathComponent("s", isDirectory: true))
        try folder.write("a.json", bytes: Data([1]), preservePermissions: false)
        XCTAssertEqual(try folder.read("a.json", limit: 10), Data([1]))
        print("FACT resolved", shared.resolvingSymlinksInPath().path)
        XCTAssertNoThrow(try DeveloperDirectory(shared.resolvingSymlinksInPath()), "resolved")
    }
}
