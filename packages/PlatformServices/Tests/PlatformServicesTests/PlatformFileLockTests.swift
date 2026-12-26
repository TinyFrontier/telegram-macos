import Foundation
import PlatformServices
import XCTest

final class PlatformFileLockTests: XCTestCase {
    private let file = FileManager.default.temporaryDirectory.appendingPathComponent("lock-" + UUID().uuidString)

    override func tearDown() { try? FileManager.default.removeItem(at: file) }

    func testOnlyOneHoldsTheLockUntilItLetsGo() throws {
        var first = try PlatformFileLock.hold(file.path)
        XCTAssertNotNil(first)
        XCTAssertNil(try PlatformFileLock.hold(file.path))
        first = nil
        XCTAssertNotNil(try PlatformFileLock.hold(file.path))
    }

    func testAMissingFolderIsNotTakenForAHeldLock() {
        XCTAssertThrowsError(try PlatformFileLock.hold(file.appendingPathComponent("lock").path)) { XCTAssertTrue($0 is PlatformFileLock.Unavailable) }
    }

    private static let heldFile = "FILE_LOCK_TEST_FILE"

    func testTheChildThatHoldsTheLock() throws {
        guard let path = ProcessInfo.processInfo.environment[Self.heldFile] else { return }
        let lock = try PlatformFileLock.hold(path), mark = path + ".held", end = Date(timeIntervalSinceNow: 60)
        try Data([lock == nil ? 0 : 1]).write(to: URL(fileURLWithPath: mark))
        while FileManager.default.fileExists(atPath: mark), Date() < end { Thread.sleep(forTimeInterval: 0.02) }
        withExtendedLifetime(lock) {}
    }

    func testAnotherProcessKeepsTheLockUntilItLetsGo() throws {
        let child = Process(), mark = URL(fileURLWithPath: file.path + ".held"), (tries, entered) = (DispatchSemaphore(value: 0), DispatchSemaphore(value: 0))
        child.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
        child.arguments = ["PlatformServicesTests.PlatformFileLockTests/testTheChildThatHoldsTheLock"]
        #if canImport(Darwin)
        child.arguments = ["-XCTest"] + child.arguments! + [Bundle(for: Self.self).bundlePath]
        #endif
        child.environment = ProcessInfo.processInfo.environment.merging([Self.heldFile: file.path]) { $1 }
        child.standardOutput = FileHandle.nullDevice
        try child.run()
        defer {
            try? FileManager.default.removeItem(at: mark)
            if child.isRunning { child.terminate() }
            child.waitUntilExit()
        }
        let end = Date(timeIntervalSinceNow: 30)
        while (try? Data(contentsOf: mark)) != Data([1]), Date() < end { Thread.sleep(forTimeInterval: 0.02) }
        XCTAssertEqual(try? Data(contentsOf: mark), Data([1]))
        XCTAssertNil(try PlatformFileLock.hold(file.path))
        DispatchQueue.global().async { [file] in
            tries.signal()
            try? PlatformFiles.withExclusiveLock(at: file) { _ = entered.signal() }
        }
        XCTAssertEqual(tries.wait(timeout: .now() + 30), .success)
        XCTAssertEqual(entered.wait(timeout: .now() + 0.3), .timedOut)
        try FileManager.default.removeItem(at: mark)
        XCTAssertEqual(entered.wait(timeout: .now() + 30), .success)
    }
}
