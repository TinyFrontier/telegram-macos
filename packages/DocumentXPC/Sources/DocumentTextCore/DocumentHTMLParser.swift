import Foundation
import DocumentRecords

public enum DocumentHTMLParser {
    private static let maximumNesting = 64
    private static let maximumTagCount = 8_000
    private static let breaking: Set<String> = [
        "address", "article", "aside", "blockquote", "br", "caption", "center", "dd", "details", "dialog", "div", "dl", "dt",
        "fieldset", "figcaption", "figure", "footer", "form", "h1", "h2", "h3", "h4", "h5", "h6", "header", "hr", "li",
        "main", "nav", "ol", "p", "pre", "section", "summary", "table", "tbody", "tfoot", "thead", "tr", "ul",
    ]
    private static let hidden: Set<String> = ["script", "style", "iframe", "object", "embed", "noscript", "template", "svg", "canvas", "video", "audio", "head", "title"]
    private static let dropped: Set<String> = ["img", "image", "source", "track", "link", "meta", "base", "input", "frame", "frameset", "applet", "param", "area", "map", "picture", "portal"]
    private static let voidTags: Set<String> = [
        "area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "param", "source", "track", "wbr",
    ]
    private static let headTags: Set<String> = ["base", "basefont", "bgsound", "head", "link", "meta", "noscript", "script", "style", "template", "title"]
    private static let ending: Set<String> = ["li", "dt", "dd", "td", "th", "tr", "thead", "tbody", "tfoot", "option", "optgroup"]
    private static let styling: Set<String> = ["b", "strong", "i", "em", "cite", "var", "u", "ins", "s", "strike", "del", "pre", "a"]
    private static let traits: [String: Traits] = {
        var result: [String: Traits] = [:]
        for (names, trait) in [(breaking, Traits.breaking), (hidden, .hidden), (dropped, .dropped), (voidTags, .void), (ending, .ending), (styling, .styling)] {
            for name in names { result[name, default: []].insert(trait) }
        }
        return result
    }()
    private static let rowParts: Set<String> = ["td", "th", "tr"]
    private static let tableParts: Set<String> = ["td", "th", "tr", "thead", "tbody", "tfoot"]
    private static let containers: Set<String> = ["table", "thead", "tbody", "tfoot", "tr", "ul", "ol"]
    private static let weights = ["normal": 400, "lighter": 400, "bold": 700, "bolder": 700]
    private static let slants = ["normal": false, "italic": true, "oblique": true]
    private static let widths: Set<String> = [
        "normal", "small-caps", "ultra-condensed", "extra-condensed", "condensed", "semi-condensed", "semi-expanded", "expanded", "extra-expanded", "ultra-expanded",
    ]
    private static let sizes: Set<String> = ["xx-small", "x-small", "small", "medium", "large", "x-large", "xx-large", "xxx-large", "smaller", "larger"]
    private static let units: Set<String> = ["", "%", "px", "pt", "pc", "em", "rem", "ex", "ch", "in", "cm", "mm", "q", "vw", "vh", "vmin", "vmax"]
    private static let plainFonts: Set<String> = ["initial", "caption", "icon", "menu", "message-box", "small-caption", "status-bar"]
    private static let whiteSpaces = [
        "pre": true, "pre-wrap": true, "pre-line": true, "preserve": true, "preserve nowrap": true, "preserve-breaks": true,
        "normal": false, "nowrap": false, "initial": false, "collapse": false, "break-spaces": false,
    ]
    private static let commentStart = Array("<!--".utf8)
    private static let doubleDash = Array("--".utf8)
    private static let dashClose = Array("->".utf8)
    private static let bangClose = Array("!>".utf8)
    private static let hrefBytes = Array("href".utf8)
    private static let styleBytes = Array("style".utf8)
    private static let properties: Set<String> = [
        "display", "font", "font-weight", "font-style", "text-decoration", "text-decoration-line", "white-space", "white-space-collapse",
    ]
    private static let hiddenBytes = Array("hidden".utf8)

    public static func importText(data: Data, sanitized: Bool) -> DocumentAttributedText? {
        guard !data.isEmpty, data.count <= (sanitized ? DocumentTextPolicy.maximumInputBytes : DocumentLimits.maximumRichTextBytes) else { return nil }
        var bytes = data
        if bytes.starts(with: [0xef, 0xbb, 0xbf]) { bytes = bytes.dropFirst(3) }
        guard let html = String(data: bytes, encoding: .utf8) else { return nil }
        return parse(html, sanitized: sanitized)
    }

    private static func isSpace(_ byte: UInt8) -> Bool {
        byte == 0x20 || byte == 0x0A || byte == 0x09 || byte == 0x0D || byte == 0x0C
    }

    private struct Traits: OptionSet {
        let rawValue: UInt8
        static let breaking = Traits(rawValue: 1)
        static let hidden = Traits(rawValue: 2)
        static let dropped = Traits(rawValue: 4)
        static let void = Traits(rawValue: 8)
        static let ending = Traits(rawValue: 16)
        static let styling = Traits(rawValue: 32)
    }

    private struct Style: Equatable {
        var bold = false
        var italic = false
        var underline: Int?
        var strikethrough: Int?
        var link: String?
        var pre = false
    }

    private struct Frame {
        var name: String
        var style: Style
        var hasCell = false
        var start = 0
    }

    private struct Declaration {
        let property: String
        let values: [String]
    }

    private struct Tag {
        let name: String
        let traits: Traits
        let closing: Bool
        var end: Int
        var href: String?
        var css: [Declaration] = []
        var isHidden = false
    }

    private static func parse(_ html: String, sanitized: Bool) -> DocumentAttributedText? {
        let source = Array(html.utf8)
        let bytes = !source.contains(0x0D) ? source : source.indices.compactMap {
            source[$0] != 0x0D ? source[$0] : $0 + 1 < source.count && source[$0 + 1] == 0x0A ? nil : 0x0A
        }
        let textLimit = sanitized ? DocumentTextPolicy.maximumTextUnits : DocumentLimits.maximumTextUnits
        let runLimit = sanitized ? DocumentTextPolicy.maximumRuns : DocumentLimits.maximumRuns
        var index = 0
        var depth = 0
        var tags = 0
        var skip: String?
        var style = Style()
        var stack: [Frame] = []
        var text: [UInt8] = []
        text.reserveCapacity(min(bytes.count, textLimit))
        var utf16 = 0
        var runs: [DocumentTextRun] = []
        var runStart = 0
        var space: Style?
        var wrote = false
        var closer = true
        var softEnd = -1
        var hiddenDepth = Int.max

        func emit(_ runStyle: Style? = nil) -> Bool {
            let length = utf16 - runStart
            guard length > 0 else { return true }
            guard runs.count < runLimit else { return false }
            let style = runStyle ?? style
            runs.append(DocumentTextRun(location: runStart, length: length, bold: style.bold, italic: style.italic, underline: style.underline, strikethrough: style.strikethrough, link: style.link))
            runStart = utf16
            return true
        }

        func append(_ run: ArraySlice<UInt8>) -> Bool {
            guard hiddenDepth == .max else { return true }
            var run = run
            if style.pre, run.first == UInt8(ascii: "\n") {
                if space == nil, softEnd == text.count { run = run.dropFirst() }
                space = nil
                softEnd = -1
            }
            if let spaced = space {
                text.append(UInt8(ascii: " "))
                utf16 += 1
                space = nil
                guard spaced == style || emit(spaced) else { return false }
            }
            text.append(contentsOf: run)
            for byte in run where byte & 0xC0 != 0x80 { utf16 += byte < 0xF0 ? 1 : 2 }
            wrote = true
            return utf16 <= textLimit
        }

        func appendSpace() {
            guard hiddenDepth == .max else { return }
            guard wrote, text.last != UInt8(ascii: "\n"), text.last != UInt8(ascii: "\t") else {
                space = nil
                return
            }
            if space == nil { space = style }
        }

        func textEnd(from position: Int) -> Int {
            let isPre = style.pre
            func isText(_ position: Int) -> Bool {
                guard position < bytes.count else { return false }
                let byte = bytes[position]
                return byte > 0x3C || byte != UInt8(ascii: "<") && byte != UInt8(ascii: "&") && (isPre || !isSpace(byte))
            }
            var end = position
            while isText(end) || end < bytes.count && bytes[end] == 0x20 && isText(end + 1) { end += 1 }
            return end
        }

        func newline(always: Bool = false) -> Bool {
            space = nil
            guard wrote else { return true }
            if always || text.last != UInt8(ascii: "\n") {
                text.append(UInt8(ascii: "\n"))
                utf16 += 1
                wrote = true
                softEnd = text.count
            }
            return utf16 <= textLimit
        }

        func starts(_ prefix: [UInt8], at position: Int) -> Bool {
            position + prefix.count <= bytes.count && prefix.indices.allSatisfy { bytes[position + $0] == prefix[$0] }
        }

        func find(_ needle: [UInt8], from position: Int) -> Int? {
            var cursor = position
            while let start = findByte(needle[0], from: cursor) {
                if starts(needle, at: start) { return start }
                cursor = start + 1
            }
            return nil
        }

        func findByte(_ needle: UInt8, from position: Int) -> Int? {
            position < bytes.count ? bytes[position...].firstIndex(of: needle) : nil
        }

        func lower(_ byte: UInt8) -> UInt8 {
            byte &- 0x41 < 26 ? byte + 0x20 : byte
        }

        func markupEnd(at position: Int) -> Int? {
            guard position + 1 < bytes.count else { return nil }
            if starts(commentStart, at: position) {
                let body = position + 4
                if body < bytes.count, bytes[body] == UInt8(ascii: ">") { return body + 1 }
                if starts(dashClose, at: body) { return body + 2 }
                var cursor = body
                while let dashes = find(doubleDash, from: cursor) {
                    if dashes + 2 < bytes.count, bytes[dashes + 2] == UInt8(ascii: ">") { return dashes + 3 }
                    if starts(bangClose, at: dashes + 2) { return dashes + 4 }
                    cursor = dashes + 1
                }
                return bytes.count
            }
            let closesNothing = bytes[position + 1] == UInt8(ascii: "/") && position + 2 < bytes.count && !isLetter(bytes[position + 2])
            guard bytes[position + 1] == UInt8(ascii: "!") || bytes[position + 1] == UInt8(ascii: "?") || closesNothing else { return nil }
            return findByte(UInt8(ascii: ">"), from: position + 2).map { $0 + 1 } ?? bytes.count
        }

        func isLetter(_ byte: UInt8) -> Bool {
            (byte | 0x20) &- 0x61 < 26
        }

        func isName(_ byte: UInt8) -> Bool {
            isLetter(byte) || byte &- 0x30 < 10 || byte == UInt8(ascii: "-") || byte == UInt8(ascii: ":")
        }

        func name(at position: Int) -> (name: String, end: Int)? {
            guard position < bytes.count, isLetter(bytes[position]) else { return nil }
            var cursor = position
            var hasCapital = false
            while cursor < bytes.count, isName(bytes[cursor]) {
                guard cursor < position + 64 else { return nil }
                hasCapital = hasCapital || bytes[cursor] != lower(bytes[cursor])
                cursor += 1
            }
            let name = String(decoding: bytes[position ..< cursor], as: UTF8.self)
            return (hasCapital ? name.lowercased() : name, cursor)
        }

        func decode(_ raw: ArraySlice<UInt8>) -> String {
            guard raw.contains(UInt8(ascii: "&")) else { return String(decoding: raw, as: UTF8.self) }
            let source = Array(raw)
            var result: [UInt8] = []
            result.reserveCapacity(source.count)
            var cursor = 0
            while cursor < source.count {
                if source[cursor] == UInt8(ascii: "&"), let value = DocumentHTMLReference.decode(source, at: cursor, inAttribute: true) {
                    result.append(contentsOf: String(value.value).utf8)
                    cursor = value.end
                    continue
                }
                result.append(source[cursor])
                cursor += 1
            }
            return String(decoding: result, as: UTF8.self)
        }

        func readAttributes(_ tag: inout Tag) -> Bool {
            var css: String?
            var isHidden: Bool?
            var isShort = true
            var cursor = tag.end
            func take(_ isPart: (UInt8) -> Bool) -> ArraySlice<UInt8> {
                let start = cursor
                while cursor < bytes.count, isPart(bytes[cursor]) { cursor += 1 }
                return bytes[start ..< cursor]
            }
            func isKey(_ key: ArraySlice<UInt8>, _ name: [UInt8]) -> Bool {
                key.count == name.count && zip(key, name).allSatisfy { lower($0) == $1 }
            }
            while true {
                _ = take { isSpace($0) || $0 == UInt8(ascii: "/") }
                guard cursor < bytes.count else { return false }
                if bytes[cursor] == UInt8(ascii: ">") { break }
                let start = cursor
                cursor += 1
                _ = take { !isSpace($0) && $0 != UInt8(ascii: "/") && $0 != UInt8(ascii: ">") && $0 != UInt8(ascii: "=") }
                let key = bytes[start ..< cursor]
                isShort = isShort && key.count <= 64
                _ = take(isSpace)
                var value = bytes[cursor ..< cursor]
                if cursor < bytes.count, bytes[cursor] == UInt8(ascii: "=") {
                    cursor += 1
                    _ = take(isSpace)
                    guard cursor < bytes.count else { return false }
                    let quote = bytes[cursor]
                    if quote == UInt8(ascii: "\"") || quote == UInt8(ascii: "'") {
                        guard let end = findByte(quote, from: cursor + 1) else { return false }
                        value = bytes[cursor + 1 ..< end]
                        cursor = end + 1
                    } else {
                        value = take { !isSpace($0) && $0 != UInt8(ascii: ">") }
                    }
                    isShort = isShort && (value.count <= 8192 || value.lazy.filter { $0 & 0xC0 != 0x80 }.count <= 8192)
                }
                guard isShort else { continue }
                if tag.href == nil, tag.name == "a", isKey(key, hrefBytes) {
                    tag.href = decode(value)
                } else if css == nil, isKey(key, styleBytes) {
                    css = decode(value)
                } else if isHidden == nil, isKey(key, hiddenBytes) {
                    isHidden = decode(value).lowercased() != "until-found"
                }
            }
            tag.end = cursor + 1
            if let css { tag.css = declarations(css) }
            tag.isHidden = tag.css.last { $0.property == "display" }.map { $0.values.first == "none" } ?? isHidden ?? false
            return true
        }

        func tag(at position: Int) -> Tag? {
            guard closer, position < bytes.count, bytes[position] == UInt8(ascii: "<") else { return nil }
            let closing = position + 1 < bytes.count && bytes[position + 1] == UInt8(ascii: "/")
            guard let parsed = name(at: position + (closing ? 2 : 1)) else { return nil }
            var tag = Tag(name: parsed.name, traits: traits[parsed.name] ?? [], closing: closing, end: parsed.end)
            closer = readAttributes(&tag)
            return closer ? tag : nil
        }

        func closing(_ name: String, from position: Int) -> Int {
            var cursor = position
            let closeLength = 2 + name.utf8.count
            while cursor + closeLength < bytes.count {
                if bytes[cursor] == UInt8(ascii: "<"), bytes[cursor + 1] == UInt8(ascii: "/") {
                    var matchCursor = cursor + 2
                    var matched = true
                    for expected in name.utf8 {
                        if lower(bytes[matchCursor]) != expected {
                            matched = false
                            break
                        }
                        matchCursor += 1
                    }
                    if matched {
                        let next = bytes[cursor + closeLength]
                        if next == UInt8(ascii: ">") || isSpace(next) || next == UInt8(ascii: "/") {
                            return findByte(UInt8(ascii: ">"), from: cursor + closeLength).map { $0 + 1 } ?? bytes.count
                        }
                    }
                }
                cursor += 1
            }
            closer = false
            return bytes.count
        }

        func headEnd(from position: Int) -> Int {
            var cursor = position
            while cursor < bytes.count {
                if closer, bytes[cursor] == UInt8(ascii: "<") {
                    if let end = markupEnd(at: cursor) {
                        cursor = end
                        continue
                    }
                    if let parsed = tag(at: cursor) {
                        if parsed.closing, parsed.name == "head" { return parsed.end }
                        if !parsed.closing, parsed.name == "body" || parsed.name == "frameset" || !headTags.contains(parsed.name) {
                            return cursor
                        }
                        cursor = !parsed.closing && parsed.name != "head" && hidden.contains(parsed.name) ? closing(parsed.name, from: parsed.end) : parsed.end
                        continue
                    }
                }
                cursor += 1
            }
            return bytes.count
        }

        func property(_ name: Substring) -> String {
            let name = name.drop { $0 == " " }
            let isPlain = name.utf8.allSatisfy { $0 > 0x20 && $0 < 0x7f }
            return isPlain ? String(name) : name.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        func declarations(_ css: String) -> [Declaration] {
            var normal: [Declaration] = []
            var important: [Declaration] = []
            for declaration in css.lowercased().split(separator: ";") {
                let parts = declaration.split(separator: ":", maxSplits: 1)
                guard parts.count == 2, case let name = property(parts[0]), properties.contains(name) else { continue }
                let value = parts[1].prefix { $0 != "!" }
                let result = Declaration(property: name, values: value.split(whereSeparator: \.isWhitespace).map(String.init))
                if value.endIndex == parts[1].endIndex { normal.append(result) } else { important.append(result) }
            }
            return normal + important
        }

        func font(_ values: [String], outer: Style) -> (bold: Bool, italic: Bool)? {
            if values.count == 1 {
                if values[0] == "inherit" || values[0] == "unset" { return (outer.bold, outer.italic) }
                return plainFonts.contains(values[0]) ? (false, false) : nil
            }
            let words = values.prefix { weights[$0] != nil || slants[$0] != nil || widths.contains($0) || (1 ... 1000).contains(Int($0) ?? 0) }
            let special = words.filter { $0 != "normal" }
            let heavy = special.compactMap { weights[$0] ?? Int($0) }
            let slanted = special.filter { slants[$0] != nil }
            guard words.count <= 4, heavy.count <= 1, slanted.count <= 1 else { return nil }
            let tail = values.dropFirst(words.count).joined(separator: " ")
            let size = tail.prefix { $0 != " " && $0 != "/" }
            let unit = size.drop { $0.isNumber || $0 == "." }
            guard sizes.contains(String(size)) || unit.count < size.count && units.contains(String(unit)) else { return nil }
            var family = tail.dropFirst(size.count).drop { $0 == " " }
            if family.first == "/" { family = family.dropFirst().drop { $0 == " " }.drop { $0 != " " }.dropFirst() }
            guard let first = family.first, !first.isNumber, !family.contains("var(") else { return nil }
            return (heavy.contains { $0 >= 600 }, !slanted.isEmpty)
        }

        func restyle(_ css: [Declaration]) {
            let outer = stack.last?.style ?? Style()
            for declaration in css {
                let values = declaration.values
                switch declaration.property {
                case "font":
                    if let font = font(values, outer: outer) { (style.bold, style.italic) = font }
                case "font-weight":
                    if let weight = values.first.flatMap({ weights[$0] ?? Int($0) }) { style.bold = weight >= 600 }
                case "font-style":
                    if let slant = values.first.flatMap({ slants[$0] }) { style.italic = slant }
                case "white-space", "white-space-collapse":
                    let value = values.joined(separator: " ")
                    style.pre = value == "inherit" || value == "unset" ? outer.pre : whiteSpaces[value] ?? style.pre
                case "text-decoration", "text-decoration-line":
                    style.underline = values.contains("underline") ? 1 : outer.underline
                    style.strikethrough = values.contains("line-through") ? 1 : outer.strikethrough
                default: break
                }
            }
        }

        func open(_ tag: Tag) -> Bool {
            guard emit() else { return false }
            stack.append(Frame(name: tag.name, style: style, start: text.count))
            if tag.isHidden { hiddenDepth = min(hiddenDepth, stack.count) }
            switch tag.name {
            case _ where !tag.traits.contains(.styling): break
            case "b", "strong": style.bold = true
            case "i", "em", "cite", "var": style.italic = true
            case "u", "ins": style.underline = 1
            case "s", "strike", "del": style.strikethrough = 1
            case "pre": style.pre = true
            case "a":
                if let href = tag.href {
                    style.link = sanitized ? DocumentTextPolicy.safeLink(href) : (href.utf8.count <= 8192 ? href : nil)
                }
            default: break
            }
            if !tag.css.isEmpty { restyle(tag.css) }
            return true
        }

        func close(_ name: String, _ traits: Traits = []) -> Bool {
            guard let match = stack.lastIndex(where: { $0.name == name }) else {
                return hiddenDepth != .max || !traits.contains(.breaking) || newline()
            }
            if match < hiddenDepth - 1, traits.contains(.breaking) {
                let isEmpty = (style.pre || name == "pre") && stack[match].start == text.count
                wrote = wrote || isEmpty
                guard newline(always: isEmpty) else { return false }
            }
            guard emit() else { return false }
            while stack.count > match {
                let frame = stack.removeLast()
                style = frame.style
                depth = max(0, depth - 1)
            }
            if match < hiddenDepth { hiddenDepth = .max }
            return true
        }

        func closeOpen(_ closes: (String) -> Bool) -> Bool {
            while let top = stack.last, closes(top.name) {
                guard close(top.name) else { return false }
            }
            return true
        }

        func prepare(_ name: String, _ traits: Traits, isHidden: Bool) -> Bool {
            if traits.contains(.breaking), name != "br", name != "hr" {
                guard closeOpen({ $0 == "p" }) else { return false }
            }
            guard traits.contains(.ending) else { return true }
            switch name {
            case "li": return closeOpen { $0 == "li" }
            case "dt", "dd": return closeOpen { $0 == "dt" || $0 == "dd" }
            case "td", "th":
                guard closeOpen({ $0 == "td" || $0 == "th" }) else { return false }
                guard hiddenDepth == .max, !isHidden else { return true }
                guard let row = stack.lastIndex(where: { $0.name == "tr" || $0.name == "table" }) else { return true }
                space = nil
                if stack[row].hasCell {
                    text.append(UInt8(ascii: "\t"))
                    utf16 += 1
                    wrote = true
                }
                stack[row].hasCell = true
                return utf16 <= textLimit
            case "tr": return closeOpen(rowParts.contains)
            case "thead", "tbody", "tfoot": return closeOpen(tableParts.contains)
            case "option": return closeOpen { $0 == "option" }
            case "optgroup": return closeOpen { $0 == "option" || $0 == "optgroup" }
            default: return true
            }
        }

        while index < bytes.count {
            if let name = skip {
                index = name == "head" ? headEnd(from: index) : closing(name, from: index)
                skip = nil
                continue
            }
            let byte = bytes[index]
            if closer, byte == UInt8(ascii: "<") {
                if let end = markupEnd(at: index) {
                    index = end
                    continue
                }
                if let parsed = tag(at: index) {
                    tags += 1
                    guard tags <= maximumTagCount else { return nil }
                    index = parsed.end
                    if parsed.traits.contains(.hidden) {
                        if !parsed.closing, !parsed.traits.contains(.void) { skip = parsed.name }
                        continue
                    }
                    if parsed.traits.contains(.dropped) { continue }
                    if parsed.name == "br" {
                        if parsed.isHidden || hiddenDepth != .max { continue }
                        guard newline(always: true) else { return nil }
                        continue
                    }
                    if parsed.closing {
                        if parsed.traits.contains(.void) { continue }
                        guard close(parsed.name, parsed.traits) else { return nil }
                        continue
                    }
                    guard prepare(parsed.name, parsed.traits, isHidden: parsed.isHidden) else { return nil }
                    if parsed.traits.contains(.breaking), !parsed.isHidden, hiddenDepth == .max {
                        guard newline() else { return nil }
                    }
                    if !parsed.traits.contains(.void) {
                        depth += 1
                        guard depth <= maximumNesting else { return nil }
                        guard open(parsed) else { return nil }
                        if parsed.name == "pre", index < bytes.count, bytes[index] == UInt8(ascii: "\n") { index += 1 }
                    }
                    continue
                }
            }
            let isPre = style.pre && stack.last.map { containers.contains($0.name) } != true
            if byte == UInt8(ascii: "&"), let value = DocumentHTMLReference.decode(bytes, at: index, inAttribute: false) {
                index = value.end
                if !isPre, value.value.isASCII, isSpace(UInt8(value.value.value)) {
                    appendSpace()
                } else {
                    guard append(Array(String(value.value).utf8)[...]) else { return nil }
                }
                continue
            }
            if !isPre, isSpace(byte) {
                appendSpace()
                index += 1
                continue
            }
            let end = textEnd(from: index + 1)
            guard append(bytes[index ..< end]) else { return nil }
            index = end
        }
        if text.last == UInt8(ascii: " ") {
            text.removeLast()
            utf16 -= 1
            if runStart > utf16 {
                runs[runs.count - 1].length -= 1
                if runs[runs.count - 1].length == 0 { runs.removeLast() }
            }
        }
        let output = String(decoding: text, as: UTF8.self)
        if !output.isEmpty, runStart < utf16 {
            guard runs.count < runLimit else { return nil }
            runs.append(DocumentTextRun(location: runStart, length: utf16 - runStart, bold: style.bold, italic: style.italic, underline: style.underline, strikethrough: style.strikethrough, link: style.link))
        }
        let result = DocumentAttributedText(text: output, runs: runs)
        return result.isValid && (!sanitized || result.isSanitized) && (runs.last.map { $0.location + $0.length } ?? 0) == output.utf16.count ? result : nil
    }
}
