import Foundation
import PlatformServices

let mode = CommandLine.arguments[1], path = CommandLine.arguments[2], rounds = Int(CommandLine.arguments[3])!
let url = URL(fileURLWithPath: path), files = Platform.headless().regularFiles, size = Int(PlatformFiles.size(url)!), most = 1 << 30
func once() -> Int? {
    switch mode {
    case "readFile": return files.readFile(url, maximumBytes: most)?.bytes.count
    case "range": return files.readFile(path) { 0 ..< $0 }?.bytes.count
    case "contents": return PlatformFiles.contents(url, maximumLength: most)?.count
    case "open": return try? files.openFile(path).read(upTo: size + 1).count
    case "limit": return try? files.openFile(path).read(upTo: (2 << 20) + 1).count
    default: return size
    }
}
var times = [Double]()
for _ in 0 ..< rounds {
    let start = DispatchTime.now().uptimeNanoseconds
    let count = once()
    times.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1000)
    guard count == (mode == "limit" ? min(size, (2 << 20) + 1) : size) else { fatalError("\(mode) \(String(describing: count))") }
}
times.sort()
let peak = (try? String(contentsOfFile: "/proc/self/status", encoding: .utf8))?.split(separator: "\n").first { $0.hasPrefix("VmHWM") } ?? ""
print(times[times.count / 2], peak.split(whereSeparator: { !$0.isNumber }).first ?? "0")
