import Foundation
let m = FileManager.default
let root = m.temporaryDirectory.appendingPathComponent("probe-" + UUID().uuidString, isDirectory: true)
try m.createDirectory(at: root, withIntermediateDirectories: true)
func say(_ name: String, _ body: () throws -> Any) {
    do { print("FACT \(name): ok \(try body())") } catch { print("FACT \(name): \(error)") }
}
func file(_ name: String, _ size: Int = 200_000) throws -> URL {
    let url = root.appendingPathComponent(name)
    try Data(count: size).write(to: url)
    return url
}
print("FACT tmp [\(NSTemporaryDirectory())]")
for options in [Data.ReadingOptions.mappedIfSafe, .alwaysMapped] {
    let a = try file("map-a"), held = try Data(contentsOf: a, options: options)
    say("remove while mapped \(options.rawValue)") { try m.removeItem(at: a); return held.count }
    let b = try file("map-b"), kept = try Data(contentsOf: b, options: options)
    say("atomic write over mapped \(options.rawValue)") { try Data([1]).write(to: b, options: .atomic); return kept.count }
    let c = try file("map-c"), more = try Data(contentsOf: c, options: options)
    say("plain write over mapped \(options.rawValue)") { try Data([1]).write(to: c); return more.count }
}
let r = try file("open"), reader = try FileHandle(forReadingFrom: r)
say("atomic write over a file open for reading") { try Data([1]).write(to: r, options: .atomic) }
say("move a file open for reading") { try m.moveItem(at: r, to: root.appendingPathComponent("moved")) }
say("remove a file open for reading") { try m.removeItem(at: m.fileExists(atPath: r.path) ? r : root.appendingPathComponent("moved")) }
try reader.close()
let w = try file("writing"), writer = try FileHandle(forWritingTo: w)
say("read a file open for writing") { try Data(contentsOf: w).count }
say("copy a file open for writing") { try m.copyItem(at: w, to: root.appendingPathComponent("copy")) }
say("remove a file open for writing") { try m.removeItem(at: w) }
try writer.close()
let d = root.appendingPathComponent("dir", isDirectory: true)
try m.createDirectory(at: d, withIntermediateDirectories: true)
let inner = d.appendingPathComponent("x"); try Data([1]).write(to: inner)
let hold = try FileHandle(forReadingFrom: inner)
say("move a folder with an open file") { try m.moveItem(at: d, to: root.appendingPathComponent("dir2")) }
try hold.close()
let e1 = try file("e1", 1), e2 = try file("e2", 1)
say("move onto a file") { try m.moveItem(at: e1, to: e2) }
say("copy onto a file") { try m.copyItem(at: e1, to: e2) }
for name in ["con", "aux.loom", "nul.txt", "com1", "a:b", "a?b", "end.", "end ", "bs\\x"] {
    say("write [\(name)]") {
        let url = root.appendingPathComponent(name)
        try Data([7]).write(to: url)
        return "read \((try? Data(contentsOf: url)).map { "\($0.count)" } ?? "nil") listed \(try m.contentsOfDirectory(atPath: root.path).contains(name))"
    }
    say("folder [\(name)]") {
        let url = root.appendingPathComponent("f-" + UUID().uuidString).appendingPathComponent(name)
        try m.createDirectory(at: url, withIntermediateDirectories: true)
        return try m.contentsOfDirectory(atPath: url.deletingLastPathComponent().path)
    }
}
let ro = try file("ro", 1)
say("read-only attribute") { try m.setAttributes([.posixPermissions: 0o400], ofItemAtPath: ro.path) }
say("remove read-only") { try m.removeItem(at: ro) }
let long = root.appendingPathComponent(String(repeating: "l", count: 200)).appendingPathComponent(String(repeating: "m", count: 120))
say("long folder") { try m.createDirectory(at: long, withIntermediateDirectories: true) }
say("long file") { try Data([1]).write(to: long.appendingPathComponent("a")); return try Data(contentsOf: long.appendingPathComponent("a")).count }
say("long atomic") { try Data([1]).write(to: long.appendingPathComponent("b"), options: .atomic) }
say("long handle") { FileHandle(forReadingAtPath: long.appendingPathComponent("a").path) as Any }
say("percent") { let u = try file("50% #1.txt", 1); return "\(u.absoluteString) \(URL(string: u.absoluteString)?.path ?? "nil")" }
