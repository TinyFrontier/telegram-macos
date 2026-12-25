import Foundation
import XCTest
import ColorPalette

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

    func testFacts() throws {
        print("FACT tmp", NSTemporaryDirectory(), "|", FileManager.default.temporaryDirectory.path)
        print("FACT home", NSHomeDirectory())
        print("FACT url", URL(fileURLWithPath: "C:\\Users\\Public").path)
        let file = try folder().appendingPathComponent("a.txt")
        try Data([1]).write(to: file)
        print("FACT share", try share(file).path, "->", try share(file).resolvingSymlinksInPath().path)
    }

    func testPaletteOnAShare() throws {
        let file = try folder().appendingPathComponent("a.palette")
        try Data("name = Imported\r\nparent = Night Blue\r\ntext = #123456\r\n".utf8).write(to: file)
        XCTAssertEqual(importPalette(file.path)?.name, "Imported", "local")
        XCTAssertEqual(importPalette(try share(file).path)?.name, "Imported", "share")
    }
}
