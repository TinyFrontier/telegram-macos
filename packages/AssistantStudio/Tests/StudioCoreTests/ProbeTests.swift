import Foundation
import XCTest
@testable import StudioCore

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

    private func projects() throws -> LoomDeveloperProjects {
        LoomDeveloperProjects(root: try folder().appendingPathComponent("developer"), metadata: FixtureMetadata(), trash: { _ in nil })
    }

    func testProjectOnAShare() throws {
        let projects = try projects(), project = try folder()
        try Data("{}".utf8).write(to: project.appendingPathComponent("plugin.json"))
        let linked = try projects.link(try share(project))
        print("FACT linked", linked.key)
        XCTAssertNotNil(projects.project(linked.key))
        XCTAssertEqual(projects.list().count, 1)
    }

    func testToolFolderOnAShare() throws {
        let projects = try projects(), project = try folder()
        try Data("{}".utf8).write(to: project.appendingPathComponent("plugin.json"))
        print("FACT tool", try projects.toolFolder(try share(project)).path)
    }

    func testProjectsKeptOnAShare() throws {
        let projects = LoomDeveloperProjects(root: try share(try folder()).appendingPathComponent("developer"), metadata: FixtureMetadata(), trash: { _ in nil })
        let project = try projects.create(kind: "empty", name: "Shared")
        XCTAssertNotNil(projects.project(project.key))
    }

    func testReservedProjectNames() throws {
        for name in ["Con", "Aux", "Nul", "Com1"] {
            let projects = try projects()
            do {
                let project = try projects.create(kind: "empty", name: name)
                XCTAssertNotNil(projects.project(project.key), name)
                XCTAssertEqual(projects.list().count, 1, name)
            } catch { XCTFail("\(name): \(error)") }
        }
    }

    func testReservedDocumentNames() throws {
        for name in ["Con", "Aux", "Nul", "Com1"] {
            let projects = try projects()
            let project = try projects.create(kind: "empty", name: "Documents")
            do {
                let path = try projects.addDocument(project.key, name: name)
                XCTAssertTrue(projects.paths(project.key).contains(path), "\(path) is not listed: \(projects.paths(project.key))")
                XCTAssertTrue(try projects.read(project.key, path: path).contains(name), path)
            } catch { XCTFail("\(name): \(error)") }
        }
    }
}
