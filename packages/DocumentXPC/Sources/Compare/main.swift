import DocumentIcons
import DocumentPDF
import DocumentWindowsPDFNative
import Foundation

let arguments = CommandLine.arguments
let data = try Data(contentsOf: URL(fileURLWithPath: arguments[1]))
let folder = arguments[2]
document_windows_pdf_prepare()
let bytes = [UInt8](data)
let native = document_windows_pdf_open(bytes, UInt32(bytes.count))
let shared = PDFDocument(data, fonts: PortableFonts.fonts)
let nativePages = native.map { Int(document_windows_pdf_page_count($0)) } ?? -1
let sharedPages = shared?.pageCount ?? -1
print("DOC \(nativePages) \(sharedPages)")
func save(_ pixels: [UInt8], _ width: Int, _ height: Int, _ name: String) throws {
    var file = Data("P6 \(width) \(height) 255\n".utf8)
    for index in 0 ..< width * height { file.append(contentsOf: pixels[index * 4 ..< index * 4 + 3]) }
    try file.write(to: URL(fileURLWithPath: folder + "/" + name))
}
for page in 0 ..< min(3, max(nativePages, sharedPages, 0)) {
    var w = 0.0, h = 0.0
    if let native { _ = document_windows_pdf_page_size(native, Int32(page), &w, &h) }
    let size = shared?.size(ofPage: page) ?? .zero
    let from = w > 0 ? CGSize(width: w, height: h) : size
    guard from.width >= 1, from.height >= 1 else { print("PAGE \(page) nosize"); continue }
    let scale = min(2, 1000 / max(from.width, from.height))
    let width = max(1, Int((from.width * scale).rounded())), height = max(1, Int((from.height * scale).rounded()))
    var a: [UInt8]? = nil
    var clock = Date()
    if let native {
        var output = [UInt8](repeating: 0, count: width * height * 4)
        if document_windows_pdf_render_bgra(native, Int32(page), Int32(width), Int32(height), &output, UInt32(output.count)) != 0 {
            for index in stride(from: 0, to: output.count, by: 4) { output.swapAt(index, index + 2) }
            a = output
        }
    }
    let first = Date().timeIntervalSince(clock)
    clock = Date()
    let b = shared?.pixels(ofPage: page, width: width, height: height)
    let second = Date().timeIntervalSince(clock)
    var mean = -1.0, far = -1.0
    if let a, let b {
        var sum = 0, count = 0
        for index in 0 ..< width * height {
            let d = max(abs(Int(a[index * 4]) - Int(b[index * 4])), abs(Int(a[index * 4 + 1]) - Int(b[index * 4 + 1])), abs(Int(a[index * 4 + 2]) - Int(b[index * 4 + 2])))
            sum += d
            if d > 48 { count += 1 }
        }
        mean = Double(sum) / Double(width * height)
        far = Double(count) * 100 / Double(width * height)
    }
    print("PAGE \(page) native=\(a != nil) shared=\(b != nil) size=\(Int(w.rounded()))x\(Int(h.rounded()))/\(Int(size.width.rounded()))x\(Int(size.height.rounded())) mean=\(String(format: "%.2f", mean)) far=\(String(format: "%.2f", far)) ms=\(Int(first * 1000))/\(Int(second * 1000))")
    if let a { try save(a, width, height, "\(page)-a.ppm") }
    if let b { try save(b, width, height, "\(page)-b.ppm") }
}
