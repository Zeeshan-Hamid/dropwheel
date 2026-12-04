import PDFKit
import Vision

/// Reads scanned PDFs with on-device text recognition (Vision). Nothing leaves the Mac.
enum OCR {
    /// Text of every page, lines in reading order, pages separated by a blank line.
    static func text(_ source: URL) async throws -> String {
        guard let doc = PDFDocument(url: source), !doc.isLocked else {
            throw Converter.Failure("Couldn't open that PDF (locked or damaged)")
        }
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        var pages: [String] = []
        for index in 0..<doc.pageCount {
            try Task.checkCancellation()
            guard let page = doc.page(at: index), let image = render(page) else { continue }
            let lines = try await request.perform(on: image).compactMap { $0.topCandidates(1).first?.string }
            if !lines.isEmpty { pages.append(lines.joined(separator: "\n")) }
        }
        return pages.joined(separator: "\n\n")
    }

    /// The page as a bitmap at 2× (144 dpi): sharp enough for body text without huge memory use per page.
    private static func render(_ page: PDFPage) -> CGImage? {
        var size = page.bounds(for: .cropBox).size
        if page.rotation % 180 != 0 { size = CGSize(width: size.height, height: size.width) }
        let image = page.thumbnail(of: CGSize(width: size.width * 2, height: size.height * 2), for: .cropBox)
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }
}
