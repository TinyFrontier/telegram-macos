import DocumentRecords
import DocumentXPC
import Foundation
import PlatformServices
import SwiftMath

enum PortableFormulas {
    private static let fonts = Platform.headless().formulaFonts
    private static let isFontLoaded: Bool = {
        let folder = Bundle.main.bundleURL
        let hasResources = ["bundle", "resources"].contains { FileManager.default.fileExists(atPath: folder.appendingPathComponent("SwiftMath_SwiftMath." + $0).path) }
        return hasResources && formula("x", isBlock: false) != nil
    }()

    static func prepare() { _ = isFontLoaded }

    static func draw(_ latex: String, isBlock: Bool) -> DocumentFormulaRaster? {
        guard isFontLoaded, let formula = formula(latex, isBlock: isBlock), formula.size.width <= 2048, formula.size.height <= 1024,
              hasEveryLetter(formula.drawing), let picture = formula.drawing.raster(scale: 2, color: PlatformColor(red: 0, green: 0, blue: 0)),
              let image = DocumentImagePreview(image: picture, size: formula.size) else { return nil }
        return DocumentFormulaRaster(image: image, fontSize: 20, ascent: Double(formula.ascent), descent: Double(formula.descent))
    }

    private static func formula(_ latex: String, isBlock: Bool) -> MTMathRenderedFormula? {
        MTMathRenderer.render(latex: latex, fontSize: 20, mode: isBlock ? .display : .text, fonts: fonts)
    }

    private static func hasEveryLetter(_ drawing: PlatformFormulaDrawing) -> Bool {
        drawing.marks.allSatisfy { mark in
            guard case let .text(text, _, _, _) = mark else { return true }
            return text.allSatisfy { $0.isWhitespace || drawing.font.glyph(for: $0) != 0 }
        }
    }
}
