import DocumentXPC
import Foundation
import IsolatedProcess
import PlatformServices
import XCTest

final class MarkdownProcessTime: XCTestCase {
    func testDiag() throws {
        let programs = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
        let service = Platform.headless(isolatedHelpers: ProcessIsolatedBackend(directory: programs)).isolatedService(.documentFast)
        let client = DocumentClient(poisonFile: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)) { service }
        let done = expectation(description: "diag")
        _ = client.importPreparedMarkdown(data: Data("$$\nx^2\n$$".utf8)) { XCTFail("PROCESS diag \($0?.formulas.map(\.latex) ?? [])"); done.fulfill() }
        wait(for: [done], timeout: 30)
        XCTFail("PROCESS files \(try FileManager.default.contentsOfDirectory(atPath: programs.path).filter { $0.contains("SwiftMath") })")
    }

    func testTime() throws {
        let programs = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
        let service = Platform.headless(isolatedHelpers: ProcessIsolatedBackend(directory: programs)).isolatedService(.documentFast)
        let client = DocumentClient(poisonFile: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)) { service }
        let part = "# Title\n\nSome **bold** and *italic* text with [a link](https://example.org/path) and `code`, long enough to wrap over the line.\n\n- one item\n- another item with **bold**\n  - nested item\n\n> a quote with text\n\n| a | b |\n|---|---|\n| 1 | 2 |\n| 3 | 4 |\n\n```swift\nlet a = 1\nprint(a)\n```\n\n"
        for (name, page) in [("first", part), ("small", part), ("10 KB", String(repeating: part, count: 30)), ("100 KB", String(repeating: part, count: 300)), ("20 formulas", String(repeating: "$$\n\\int_0^\\infty e^{-x^2}dx = \\frac{\\sqrt{\\pi}}{2}\n$$\n\n", count: 20))] {
            var times: [Double] = []
            for _ in 0 ..< (name == "first" ? 1 : 21) {
                let done = expectation(description: name), start = Date()
                _ = client.importPreparedMarkdown(data: Data(page.utf8)) { XCTAssertNotNil($0); times.append(Date().timeIntervalSince(start) * 1000); done.fulfill() }
                wait(for: [done], timeout: 30)
            }
            XCTFail("PROCESS \(name) \(page.utf8.count) bytes " + String(format: "%.2f ms", times.sorted()[times.count / 2]))
        }
    }
}
