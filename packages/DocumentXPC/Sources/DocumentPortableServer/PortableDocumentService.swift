import DocumentImportCore
import DocumentMessages
import DocumentTextCore
import DocumentXPC
import Foundation
import PlatformServices

public enum PortableDocumentService {
    private static let importer = DocumentImporter { $0 }

    public static func prepare() { PortableFormulas.prepare() }

    public static func answer(_ request: IsolatedHelperRequest, isCancelled _: () -> Bool) -> Result<Data, IsolatedFailureCode> {
        guard let document = DocumentRequest(request.message, as: request.operation), let data = document.copyData() else { return .failure(.malformedInput) }
        switch document.kind {
        case .warmUp: return .success(Data())
        case let .text(format, lockdown) where format.isInlineMarkdown || format.sourceFormat == .html: return parse(.text(data, format, lockdown))
        case .text(.preparedMarkdown, nil): return preparedMarkdown(data).map { .success($0) } ?? .failure(.malformedInput)
        case .native(.contact): return parse(.contact(data))
        case .text, .native, .receivedPDF, .naturalPDF, .recognize, .liftSubject: return .failure(.unsupportedInput)
        }
    }

    private static func parse(_ request: DocumentImportRequest) -> Result<Data, IsolatedFailureCode> {
        let reply = importer.reply(to: request)
        if case .rejected = reply { return .failure(.malformedInput) }
        return .success(reply.encode())
    }

    private static func preparedMarkdown(_ data: Data) -> Data? {
        guard let source = markdownPreparedSource(data: data), let markdown = DocumentMarkdownReader.read(source.text) else { return nil }
        let formulas = source.formulasByPlaceholder.values.map {
            DocumentPreparedMarkdown.Formula(placeholder: $0.placeholder, latex: $0.latex, block: $0.mode == .block, raster: PortableFormulas.draw($0.latex, isBlock: $0.mode == .block))
        }
        return DocumentWire.encode(DocumentPreparedMarkdown(markdown: markdown, formulas: formulas))
    }
}
