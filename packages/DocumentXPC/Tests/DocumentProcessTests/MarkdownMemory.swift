import DocumentMessages
import DocumentXPC
import Foundation
import IsolatedProcess
import PlatformServices
import XCTest

final class MarkdownMemory: XCTestCase {
    func testMemory() throws {
        let programs = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
        func matrix(_ columns: Int, _ rows: String) -> String { "$$\n\\begin{matrix}" + String(repeating: "M", count: columns) + rows + "\\end{matrix}\n$$\n\n" }
        let wide = matrix(37, String(repeating: "\\\\", count: 18)), huge = matrix(100, String(repeating: "\\\\1", count: 39))
        for (name, source) in [("text only", "text"), ("3 wide", String(repeating: wide, count: 3)), ("4 wide", String(repeating: wide, count: 4)), ("1 huge", huge), ("200 wide", String(repeating: wide, count: 200)), ("80 huge", String(repeating: huge, count: 80))] {
            let service = Platform.headless(isolatedHelpers: ProcessIsolatedBackend(directory: programs)).isolatedService(.documentFast)
            let earlier = Set(HelperProcesses.running("DocumentFastService")), message = try XCTUnwrap(DocumentRequest(.text(.preparedMarkdown, nil), data: Data(source.utf8)).message)
            var peak = ["VmHWM": 0, "VmPeak": 0], isDone = false
            let lock = NSLock(), watcher = Thread {
                while !lock.withLock({ isDone }) {
                    for process in HelperProcesses.running("DocumentFastService") where !earlier.contains(process) {
                        guard let status = try? HelperProcesses.status("\(process)") else { continue }
                        for key in ["VmHWM", "VmPeak"] { lock.withLock { peak[key] = max(peak[key]!, status[key].flatMap { Int($0.split(separator: " ")[0]) } ?? 0) } }
                    }
                    Thread.sleep(forTimeInterval: 0.005)
                }
            }
            watcher.start()
            let start = Date(), answer = Result { try service.submitAndWait(DocumentRequest(.text(.preparedMarkdown, nil), data: Data(source.utf8)).operation.id, payload: message.data, timeout: 60).count }
            Thread.sleep(forTimeInterval: 0.05)
            lock.withLock { isDone = true }
            XCTFail("MEMORY \(name): \(answer), resident \(peak["VmHWM"]! / 1024) MB, address space \(peak["VmPeak"]! / 1024) MB, \(String(format: "%.2f s", Date().timeIntervalSince(start)))")
        }
    }
}
