import DocumentRecords
import DocumentXPC
import Foundation
import Glibc
import IsolatedProcess
import PlatformServices
import XCTest

final class DocumentProcessTests: XCTestCase {
    private static let programs = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
    private static let card = Data("BEGIN:VCARD\r\nVERSION:3.0\r\nN:Иванов;Иван;;;\r\nFN:Иван Иванов\r\nTEL;TYPE=CELL:+14155552671\r\nEMAIL:ivan@example.org\r\nBDAY:1985-04-12\r\nEND:VCARD\r\n".utf8)
    private var scratch = URL(fileURLWithPath: "")

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory.appendingPathComponent("documents-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: scratch) }

    private func service(_ helper: IsolatedHelper = .documentFast, in directory: URL = DocumentProcessTests.programs) -> IsolatedService {
        Platform.headless(isolatedHelpers: ProcessIsolatedBackend(directory: directory)).isolatedService(helper)
    }

    private func client(_ service: IsolatedService) -> DocumentClient {
        DocumentClient(poisonFile: scratch.appendingPathComponent("poison")) { service }
    }

    private var poison: Data? { try? Data(contentsOf: scratch.appendingPathComponent("poison.keys")) }

    private func answer<Value>(_ start: (@escaping (Value?) -> Void) -> DocumentCancellation) -> Value? {
        let done = expectation(description: "answer")
        var result: Value?
        _ = start { value in
            result = value
            done.fulfill()
        }
        wait(for: [done], timeout: 30)
        return result
    }

    private func html(_ client: DocumentClient, _ source: String) -> DocumentAttributedText? {
        answer { client.importSanitizedText(data: Data(source.utf8), format: .html, completion: $0) }
    }

    private func outcome(_ service: IsolatedService, _ request: DocumentRequest) throws -> Result<Data, IsolatedServiceError> {
        let message = try XCTUnwrap(request.message)
        do {
            return .success(try service.submitAndWait(request.operation.id, payload: message.data, timeout: 30))
        } catch {
            return .failure(try XCTUnwrap(error as? IsolatedServiceError))
        }
    }

    private func running(_ helper: IsolatedHelper = .documentFast) -> [pid_t] {
        let tasks = (try? FileManager.default.contentsOfDirectory(atPath: "/proc/self/task")) ?? []
        let children = tasks.flatMap { ((try? String(contentsOfFile: "/proc/self/task/\($0)/children", encoding: .utf8)) ?? "").split(separator: " ").compactMap { pid_t($0) } }
        return children.filter { (try? String(contentsOfFile: "/proc/\($0)/comm", encoding: .utf8)) == String(helper.name.prefix(15)) + "\n" }
    }

    private func checkParsing(_ client: DocumentClient) throws {
        let page = try XCTUnwrap(html(client, "<p>web <b>page</b> 😀</p><script>alert(1)</script><img src=\"file:///etc/passwd\"><a href=\"https://example.org\">site</a>"))
        XCTAssertTrue(page.text.contains("web page 😀"))
        XCTAssertFalse(page.text.contains("alert"))
        XCTAssertEqual(page.runs.compactMap(\.link), ["https://example.org"])
        let source = Data("**bold** [web](https://example.org)".utf8)
        for (arriving, display) in [(false, true), (true, true), (false, false)] {
            let markdown = try XCTUnwrap(answer { client.importInlineMarkdown(data: source, arriving: arriving, display: display, completion: $0) })
            XCTAssertEqual(markdown.text, "bold web")
            XCTAssertEqual(markdown.entities.map(\.type), [.Bold, .TextUrl(url: "https://example.org")])
        }
        let labels = DocumentMarkdownLockdown(imageWithAlt: "{alt}", image: "{host}")
        let locked = try XCTUnwrap(answer { client.importInlineMarkdown(data: source, lockdown: labels, completion: $0) })
        XCTAssertEqual(locked.entities.map(\.type).filter { $0 != .Bold }, [])
        let contact = try XCTUnwrap(answer { client.parseContact(data: Self.card, completion: $0) })
        XCTAssertEqual([contact.givenName, contact.familyName], ["Иван", "Иванов"])
        XCTAssertEqual(contact.fields.map(\.value), ["+14155552671", "ivan@example.org"])
        XCTAssertEqual([contact.birthday?.year, contact.birthday?.month, contact.birthday?.day], [1985, 4, 12])
    }

    func testTheClientReadsTextAndContactsThroughBothPrograms() throws {
        for helper in [IsolatedHelper.document, .documentFast] {
            let client = client(service(helper))
            XCTAssertEqual(answer { done in
                client.prewarm { done($0) }
                return DocumentCancellation()
            }, true)
            try checkParsing(client)
            XCTAssertEqual(running(helper).count, 1)
        }
    }

    func testTheSharedClientUsesTheInstalledHelper() throws {
        let previous = Platform.current
        defer { Platform.install(previous) }
        ProcessIsolatedBackend.install()
        try checkParsing(.fast)
        XCTAssertEqual(running().count, 1)
    }

    func testDamagedInputIsRefusedAndTheHelperKeepsRunning() throws {
        let service = service(), client = client(service)
        XCTAssertNotNil(html(client, "<p>first</p>"))
        let first = running()
        XCTAssertEqual(first.count, 1)
        let damaged = [Data("BEGIN:VCARD".utf8), Data([0, 0xff, 0xfe, 0x80]), Self.card.prefix(60)]
        for card in damaged {
            XCTAssertEqual(try outcome(service, DocumentRequest(.native(.contact), data: Data(card))), .failure(.rejected(.malformedInput)))
            XCTAssertNil(answer { client.parseContact(data: Data(card), completion: $0) } as DocumentContact?)
        }
        XCTAssertNil(html(client, String(repeating: "<div>", count: 10_000)))
        XCTAssertNotNil(html(client, "<p>open <b>tags"))
        XCTAssertEqual(running(), first)
    }

    func testRequestsWithoutADecoderAreRefusedAndNotRemembered() throws {
        let bytes = Data("%PDF-1.4".utf8), point = CGPoint(x: 0.5, y: 0.5)
        let surface = try XCTUnwrap(DocumentSurface(width: 2, height: 2, bytesPerRow: 8, pixels: Data(count: 16)))
        var requests = [DocumentRequest(.receivedPDF, data: bytes), DocumentRequest(.naturalPDF(page: 0, includeText: true), data: bytes)]
        requests += [DocumentTextFormat.sanitizedRTF, .sanitizedRTFD, .preparedMarkdown].map { DocumentRequest(.text($0, nil), data: bytes) }
        requests += [DocumentNativeKind.phone, .favicon, .wallpaper, .sizedImage, .preparedSVG, .boundedImage].map { DocumentRequest(.native($0), data: bytes) }
        requests += [DocumentRequest(.recognize(.text, reportsProgress: false), surface: surface), DocumentRequest(.liftSubject(point), data: bytes, surface: surface)]
        for helper in IsolatedHelper.documentHelpers {
            let service = service(helper)
            for request in requests {
                XCTAssertEqual(try outcome(service, request), .failure(.rejected(.unsupportedInput)), "\(helper.name) \(request.kind)")
            }
            XCTAssertEqual(running(helper).count, 1)
        }
        let service = service(), client = client(service)
        XCTAssertNil(answer { client.renderPDFNatural(data: bytes, completion: $0) } as DocumentPDFPage?)
        XCTAssertNil(answer { client.importSanitizedText(data: Data("{\\rtf1 text}".utf8), format: .rtf, completion: $0) } as DocumentAttributedText?)
        XCTAssertNil(poison)
        XCTAssertNotNil(html(client, "<p>next</p>"))
    }

    func testInputAboveTheLimitNeverReachesAHelper() throws {
        let service = service(), client = client(service)
        let text = Data(repeating: 0x61, count: DocumentTextPolicy.maximumInputBytes + 1)
        XCTAssertNil(answer { client.importSanitizedText(data: text, format: .html, completion: $0) } as DocumentAttributedText?)
        XCTAssertNil(answer { client.importInlineMarkdown(data: text, completion: $0) } as DocumentInlineMarkdown?)
        XCTAssertNil(answer { client.parseContact(data: Data(count: DocumentLimits.maximumContactBytes + 1), completion: $0) } as DocumentContact?)
        XCTAssertNil(DocumentRequest(.text(.sanitizedHTML, nil), data: text).message)
        XCTAssertEqual(running(), [])
        let comment = "<!--" + String(repeating: "a", count: DocumentTextPolicy.maximumInputBytes - 11) + "-->"
        XCTAssertEqual(html(client, comment + "text")?.text.trimmingCharacters(in: .whitespacesAndNewlines), "text")
        XCTAssertEqual(running().count, 1)
    }

    func testAKilledHelperFailsItsRequestAndTheNextOneStartsAgain() throws {
        let service = service(), client = client(service)
        XCTAssertNotNil(html(client, "<p>first</p>"))
        let first = try XCTUnwrap(running().first)
        XCTAssertEqual(kill(first, SIGSTOP), 0)
        let lost = expectation(description: "lost")
        _ = client.importSanitizedText(data: Data("<p>busy</p>".utf8), format: .html) { value in
            XCTAssertNil(value)
            lost.fulfill()
        }
        Thread.sleep(forTimeInterval: 0.3)
        XCTAssertEqual(kill(first, SIGKILL), 0)
        wait(for: [lost], timeout: 10)
        XCTAssertNil(poison)
        XCTAssertNotNil(html(client, "<p>busy</p>"))
        let second = try XCTUnwrap(running().first)
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(kill(second, SIGKILL), 0)
        let limit = Date(timeIntervalSinceNow: 10)
        while running().contains(second), Date() < limit { Thread.sleep(forTimeInterval: 0.02) }
        try checkParsing(client)
        XCTAssertFalse(running().contains(second))
    }

    func testInputThatAlwaysCrashesTheHelperIsNotSentAgainAndBlocksNoOtherRequest() throws {
        let service = service(), client = client(service)
        XCTAssertNotNil(html(client, "<p>first</p>"))
        var seen: Set<pid_t> = []
        for round in 0 ..< 6 {
            let process = try XCTUnwrap(running().first)
            XCTAssertTrue(seen.insert(process).inserted)
            XCTAssertEqual(kill(process, SIGSTOP), 0)
            let lost = expectation(description: "lost"), served = expectation(description: "served")
            _ = client.importSanitizedText(data: Data("<p>fatal</p>".utf8), format: .html) { value in
                XCTAssertNil(value)
                lost.fulfill()
            }
            _ = client.importSanitizedText(data: Data("<p>other \(round)</p>".utf8), format: .html) { value in
                XCTAssertEqual(value?.text.contains("other \(round)"), true)
                served.fulfill()
            }
            Thread.sleep(forTimeInterval: 0.2)
            XCTAssertEqual(kill(process, SIGKILL), 0)
            wait(for: [lost, served], timeout: 5)
        }
        let last = running()
        XCTAssertEqual(last.count, 1)
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(running(), last)
    }

    func testTheProgramsRunLockedDownWithLimits() throws {
        let own = try XCTUnwrap(status("self")["Seccomp_filters"].flatMap { Int($0) })
        for helper in IsolatedHelper.documentHelpers {
            let service = service(helper)
            XCTAssertEqual(try outcome(service, DocumentRequest(.warmUp(.text))), .success(Data()))
            let process = try XCTUnwrap(running(helper).first), status = try status("\(process)")
            XCTAssertEqual(status["NoNewPrivs"], "1")
            XCTAssertEqual(status["Seccomp"], "2")
            XCTAssertGreaterThan(try XCTUnwrap(status["Seccomp_filters"].flatMap { Int($0) }), own)
            let limits = try String(contentsOfFile: "/proc/\(process)/limits", encoding: .utf8).split(separator: "\n").map { $0.split(separator: " ").map(String.init) }
            XCTAssertTrue(limits.contains { $0.starts(with: ["Max", "address", "space", "1073741824", "1073741824"]) })
            XCTAssertTrue(limits.contains { $0.starts(with: ["Max", "file", "size", "0", "0"]) })
            XCTAssertTrue(limits.contains { $0.starts(with: ["Max", "open", "files", "32", "32"]) })
        }
    }

    private func status(_ process: String) throws -> [String: String] {
        let lines = try String(contentsOfFile: "/proc/\(process)/status", encoding: .utf8).split(separator: "\n").map { $0.split(separator: ":", maxSplits: 1) }
        return Dictionary(lines.filter { $0.count == 2 }.map { (String($0[0]), $0[1].trimmingCharacters(in: .whitespaces)) }, uniquingKeysWith: { first, _ in first })
    }

    func testAProgramOutsideTheSandboxRefusesToRunAndAMissingOneIsUnavailable() throws {
        for helper in IsolatedHelper.documentHelpers {
            let program = Process()
            program.executableURL = Self.programs.appendingPathComponent(helper.name)
            program.standardInput = FileHandle.nullDevice
            try program.run()
            program.waitUntilExit()
            XCTAssertEqual(program.terminationStatus, 1, helper.name)
        }
        let service = service(in: scratch)
        XCTAssertEqual(try outcome(service, DocumentRequest(.text(.sanitizedHTML, nil), data: Data("<p>text</p>".utf8))), .failure(.unavailable))
        XCTAssertNil(html(client(service), "<p>text</p>"))
    }
}
