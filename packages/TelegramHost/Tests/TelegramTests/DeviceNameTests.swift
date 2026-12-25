import ApiCredentials
import Foundation
import PlatformServices
import SwiftSignalKit
import TelegramCore
@testable import TelegramStart
import XCTest

final class DeviceNameTests: XCTestCase {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent("device-name-" + UUID().uuidString)

    override func tearDown() {
        ApiEnvironment.customDeviceModel = nil
        try? FileManager.default.removeItem(at: folder)
    }

    func testTheServerGetsTheNameThatTheUserChose() throws {
        let system = Platform.current.application.deviceModelName
        ApiEnvironment.customDeviceModel = "Work laptop"
        XCTAssertEqual(ApiEnvironment.customDeviceModel, "Work laptop")
        let shared = try StartAccounts.open(in: folder, usesTestServers: true, links: [], openLinks: { _ in }, warn: { print("FACT warn", $0) })
        let opened = expectation(description: "sign-in account")
        var network: Network?
        let disposable = (shared.activeAccounts |> deliverOnMainQueue).start(next: { state in
            guard network == nil, let account = state.currentAuth else { return }
            network = account.network
            opened.fulfill()
        })
        shared.openAccounts.start()
        wait(for: [opened], timeout: 30)
        XCTAssertEqual(network?.context.apiEnvironment.deviceModel, "Work laptop", "after a start")
        ApiEnvironment.customDeviceModel = "Studio"
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        XCTAssertEqual(network?.context.apiEnvironment.deviceModel, "Studio", "after a rename")
        ApiEnvironment.customDeviceModel = nil
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        XCTAssertEqual(network?.context.apiEnvironment.deviceModel, system, "after the name was cleared")
        XCTAssertEqual(ApiEnvironment.systemDeviceModel, system, "the name that the list of devices goes back to")
        disposable.dispose()
    }
}
