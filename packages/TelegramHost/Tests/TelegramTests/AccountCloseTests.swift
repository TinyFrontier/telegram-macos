import PlatformServices
import Postbox
import SwiftSignalKit
import TelegramContext
import TelegramCore
import TelegramHelpers
@testable import TelegramStart
import XCTest

final class AccountCloseTests: XCTestCase {
    private static var running: [StartShared] = []
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent("account-close-" + UUID().uuidString)

    private func state(_ shared: StartShared, _ isReady: @escaping (OpenAccounts.State) -> Bool) throws -> OpenAccounts.State {
        let ready = expectation(description: "state")
        var found: OpenAccounts.State?
        let states = (shared.activeAccounts |> deliverOnMainQueue).start(next: { state in
            guard found == nil, isReady(state) else { return }
            found = state
            ready.fulfill()
        })
        defer { states.dispose() }
        wait(for: [ready], timeout: 60)
        return try XCTUnwrap(found)
    }

    private func pause(_ seconds: Double) { RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds)) }

    private func open(signsIn: Bool) throws -> StartShared {
        let shared = try StartAccounts.open(in: folder, usesTestServers: true, links: [], openLinks: { _ in }, warn: { _ in })
        shared.openAccounts.start()
        let auth = try XCTUnwrap(state(shared) { $0.currentAuth != nil }.currentAuth)
        if signsIn {
            OfflineAccountSeed.run(folder.path, account: auth, accountManager: shared.accountManager, folder: folder.path)
            _ = try state(shared) { $0.primary != nil }
        }
        pause(3)
        print("STEP open"); fflush(stdout)
        return shared
    }

    func testKept() throws {
        Self.running.append(try open(signsIn: true))
        pause(10)
        print("STEP end"); fflush(stdout)
    }

    func testDropped() throws {
        do { _ = try open(signsIn: true) }
        print("STEP dropped"); fflush(stdout)
        pause(10)
        print("STEP end"); fflush(stdout)
    }

    func testSignInDropped() throws {
        do { _ = try open(signsIn: false) }
        print("STEP dropped"); fflush(stdout)
        pause(10)
        print("STEP end"); fflush(stdout)
    }

    func testFolderRemoved() throws {
        Self.running.append(try open(signsIn: true))
        try FileManager.default.removeItem(at: folder)
        print("STEP removed"); fflush(stdout)
        pause(10)
        print("STEP end"); fflush(stdout)
    }

    func testSignOut() throws {
        let shared = try open(signsIn: true)
        Self.running.append(shared)
        let id = try XCTUnwrap(shared.openAccounts.state?.primary?.id)
        _ = logoutFromAccount(id: id, accountManager: shared.accountManager, alreadyLoggedOutRemotely: false).start()
        _ = try state(shared) { $0.primary == nil && $0.currentAuth != nil }
        print("STEP signed out"); fflush(stdout)
        pause(20)
        print("STEP end"); fflush(stdout)
    }
}
