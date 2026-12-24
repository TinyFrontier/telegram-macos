import DocumentRecords
@testable import DocumentTextCore
import Foundation
import XCTest

@available(macOS 12.0, *)
final class MarkdownDigest: XCTestCase {
    private struct Generator: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return (state ^ (state >> 32)) &* 0xd6e8_feb8_6659_fd93
        }
    }

    private static let blocks = [
        "- ", "* ", "1. ", "2) ", "> ", "# ", "## ", "    ", "  ", " ", "\t", "\n", "\n\n", "```\n", "~~~ x\n", "---\n", "===\n", "***", "a\n", "b", "|", "| a | b |\n", "|-|:-:|\n", "-|-\n",
        "[a]: /u\n", "[b]: <https://example.org/x> 't'\n", "^[c]: d\n", "<div>\n", "</div>", "<!-- ", "-->", "<pre>\n", "</pre>", "x\ny", "\\",
    ]
    private static let inlines = [
        "*", "**", "***", "_", "__", "~", "~~", "`", "``", "[", "]", "(", ")", "![", "^[", "](u)", "](https://example.org/v 't')", "[a]", "[b][]", "[c]", "<b>", "</b>", "<x y='", "'", "\"", "\\", "&amp;", "&#42;", "&",
        ";", "a", "b", " ", "  \n", "\n", "é", "“", "🙂", "www.a.b ", "http://a.b ", "a@b.c", "_a", "!", "-", "<http://q.r>", "\u{a0}", "\\\n", "<!--", "--->", "<?", "?>", "<![CDATA[", "]]>",
    ]


    func testDigest() {
        var random = Generator(state: 77), total: UInt64 = 0
        for batch in 0 ..< 20 {
            var hash: UInt64 = 0xcbf29ce484222325
            for count in 0 ..< 10_000 {
                let source = (0 ..< Int.random(in: 1 ... 30, using: &random)).map { _ in ((count + Int.random(in: 0 ... 2, using: &random)) % 3 == 0 ? Self.blocks : Self.inlines).randomElement(using: &random)! }.joined()
                let read = DocumentMarkdownReader.read(source)
                for byte in ((read?.text ?? "nil") + (described(read) ?? []).joined()).utf8 { hash = (hash ^ UInt64(byte)) &* 0x100000001b3 }
            }
            total ^= hash &* UInt64(batch * 2 + 1)
        }
        XCTFail("DIGEST 200000 documents \(String(total, radix: 16))")
    }

    func testTime() {
        let page = "# Title\n\nSome **bold** and *italic* text with [a link](https://example.org/path) and `code`, long enough to wrap over the line.\n\n- one item\n- another item with **bold**\n  - nested item\n\n> a quote with text\n\n| a | b |\n|---|---|\n| 1 | 2 |\n| 3 | 4 |\n\n```swift\nlet a = 1\nprint(a)\n```\n\n"
        for count in [30, 300] {
            let source = String(repeating: page, count: count)
            var times: [Double] = []
            for _ in 0 ..< 21 { let start = Date(); XCTAssertNotNil(DocumentMarkdownReader.read(source)); times.append(Date().timeIntervalSince(start) * 1000) }
            XCTFail("TIME \(source.utf8.count) bytes " + String(format: "%.2f ms", times.sorted()[10]))
        }
    }

    private func described(_ markdown: DocumentMarkdownText?) -> [String]? {
        markdown?.runs.map { run in
            "\(run.location)+\(run.length) \(run.inline) \(run.link ?? "") \(run.alternate ?? "") " + run.components.map { "\($0.identity):\($0.kind):\($0.value):\($0.hint ?? ""):\($0.columns)" }.joined(separator: " ")
        }
    }
}
