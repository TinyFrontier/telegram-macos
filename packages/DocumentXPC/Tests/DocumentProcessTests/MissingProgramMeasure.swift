import DocumentRecords
import DocumentXPC
import Foundation
import IsolatedProcess
import PlatformServices
import XCTest

private func record(_ values: Any...) { XCTFail(values.map { "\($0)" }.joined(separator: " ")) }

final class MissingProgramMeasure: XCTestCase {
    private func wait(_ start: (@escaping () -> Void) -> Void) -> Double {
        let done = expectation(description: "done"), began = Date()
        start { done.fulfill() }
        wait(for: [done], timeout: 60)
        return Date().timeIntervalSince(began)
    }

    private func measure(_ label: String, missing: Bool) throws {
        let programs = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
        let empty = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let service = Platform.headless(isolatedHelpers: ProcessIsolatedBackend(directory: missing ? empty : programs)).isolatedService(.documentRecognition)
        let layout = PlatformPixelLayout(width: 4, height: 4, bytesPerRow: 16, format: .rgba8, colorSpace: .deviceRGB)
        let image = try XCTUnwrap(PlatformImage(data: Data(count: 64), layout: layout))
        let client = DocumentClient(recognition: { service }) { service }
        let times = (0 ..< 6).map { _ in wait { done in _ = client.recognize(image: image, mode: .text) { XCTAssertNil($0); done() } } }
        record("MEASURE \(label) recognition seconds", times.map { String(format: "%.3f", $0) })
        let warm = (0 ..< 8).map { _ -> String in
            var ready = false
            let time = wait { done in client.prewarmRecognition { ready = $0; done() } }
            return String(format: "%.3f=", time) + "\(ready)"
        }
        record("MEASURE \(label) prewarm", warm)
    }

    func testPresent() throws { try measure("present", missing: false) }
    func testMissing() throws { try measure("missing", missing: true) }

    func testMissingRecognitionStopsWarmthOfTheTextHelper() throws {
        let previous = Platform.current
        defer { Platform.install(previous) }
        let programs = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for name in ["DocumentService", "DocumentFastService"] { try FileManager.default.copyItem(at: programs.appendingPathComponent(name), to: folder.appendingPathComponent(name)) }
        ProcessIsolatedBackend.install(directory: folder)
        func fast() -> Bool {
            var ready = false
            _ = wait { done in DocumentClient.fast.prewarm { ready = $0; done() } }
            return ready
        }
        record("MEASURE fast prewarm before", fast())
        for _ in 0 ..< 6 { _ = wait { done in DocumentClient.shared.prewarmRecognition { _ in done() } } }
        record("MEASURE fast prewarm after six failed recognition prewarms", fast())
    }
}
