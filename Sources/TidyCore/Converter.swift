import AVFoundation
import AppKit
import ImageIO
import PDFKit
import UniformTypeIdentifiers

public enum Format: String, CaseIterable, Sendable {
    case png, jpeg, heic, tiff, gif, pdf, txt, docx, md, rtf, odt, html, mp4, mov, m4a, wav, aiff

    public var label: String { rawValue.uppercased() }
    public var ext: String { self == .jpeg ? "jpg" : rawValue }
    /// Text formats; from a scanned PDF these are made with OCR.
    public var isText: Bool { [.txt, .md, .docx].contains(self) }
}

public enum Converter {
    public struct Failure: LocalizedError {
        public let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    enum Kind { case image, pdf, document, diagram, video, audio }

    static func kind(_ ext: String) -> Kind? {
        switch ext.lowercased() {
        case "png", "jpg", "jpeg", "heic", "tif", "tiff", "gif", "bmp": .image
        case "pdf": .pdf
        case "docx", "doc", "rtf", "odt", "html", "htm", "txt", "md", "markdown": .document
        case "mmd", "mermaid": .diagram
        case "mov", "mp4", "m4v": .video
        case "m4a", "mp3", "wav", "aif", "aiff", "caf": .audio
        default: nil
        }
    }

    public static func targets(for url: URL) -> [Format] {
        let ext = url.pathExtension.lowercased()
        let all: [Format]
        switch kind(ext) {
        case .image: all = [.png, .jpeg, .heic, .tiff, .gif, .pdf]
        case .pdf: all = [.docx, .md, .txt, .png, .jpeg]
        case .diagram: all = [.pdf]
        case .document: all = [.pdf, .docx, .rtf, .odt, .html, .txt]  // .md is only made from PDFs
        case .video: all = [.mp4, .mov, .m4a]
        case .audio: all = [.m4a, .wav, .aiff]
        case nil: all = []
        }
        let same = ["jpg": "jpeg", "tif": "tiff", "htm": "html", "aif": "aiff", "markdown": "md"][ext] ?? ext
        return all.filter { $0.rawValue != same }
    }

    /// Formats every file in the selection can become.
    public static func targets(for urls: [URL]) -> [Format] {
        guard let first = urls.first else { return [] }
        return targets(for: first).filter { format in urls.allSatisfy { targets(for: $0).contains(format) } }
    }

    /// Writes a new file next to the source and returns it. The source is never modified.
    @MainActor
    public static func convert(_ source: URL, to format: Format) async throws -> URL {
        guard targets(for: source).contains(format), let kind = kind(source.pathExtension) else {
            throw Failure("Can't turn .\(source.pathExtension) into \(format.label)")
        }
        let output = source.deletingPathExtension().appendingPathExtension(format.ext).unused
        do {
            switch kind {
            case .image: try await Task.detached { try image(source, format, output) }.value
            case .pdf: try await pdf(source, format, output)
            case .document:
                if ["md", "markdown"].contains(source.pathExtension.lowercased()) && format == .pdf {
                    let markdown = try String(contentsOf: source, encoding: .utf8)
                    try await Renderer.markdownPDF(Renderer.inlineImages(markdown, folder: source.deletingLastPathComponent()), to: output)
                } else {
                    try document(source, format, output)
                }
            case .diagram: try await Renderer.mermaidPDF(String(contentsOf: source, encoding: .utf8), to: output)
            case .video, .audio: try await media(source, format, output)
            }
        } catch {
            try? FileManager.default.removeItem(at: output)
            throw error
        }
        return output
    }

    static func image(_ source: URL, _ format: Format, _ output: URL) throws {
        if format == .pdf {
            let doc = PDFDocument()
            doc.insert(try page(image: source), at: 0)
            guard doc.write(to: output) else { throw Failure("Couldn't write the PDF") }
            return
        }
        guard let input = CGImageSourceCreateWithURL(source as CFURL, nil),
              var cg = CGImageSourceCreateImageAtIndex(input, 0, nil) else { throw Failure("Couldn't read that image") }
        let properties = CGImageSourceCopyPropertiesAtIndex(input, 0, nil)
        let type: UTType = switch format {
        case .png: .png
        case .jpeg: .jpeg
        case .heic: .heic
        case .tiff: .tiff
        default: .gif
        }
        if format == .jpeg { cg = try onWhite(cg) }  // JPEG has no alpha; transparent would turn black
        guard let out = CGImageDestinationCreateWithURL(output as CFURL, type.identifier as CFString, 1, nil) else {
            throw Failure("This Mac can't write \(format.label)")
        }
        CGImageDestinationAddImage(out, cg, properties)
        guard CGImageDestinationFinalize(out) else { throw Failure("Couldn't write \(format.label)") }
    }

    static func page(image source: URL) throws -> PDFPage {
        guard let picture = NSImage(contentsOf: source), let page = PDFPage(image: picture) else {
            throw Failure("Couldn't read that image")
        }
        return page
    }

    static func onWhite(_ image: CGImage) throws -> CGImage {
        let rect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        guard let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
            throw Failure("Image is too large")
        }
        context.setFillColor(.white)
        context.fill(rect)
        context.draw(image, in: rect)
        guard let flat = context.makeImage() else { throw Failure("Couldn't flatten the image") }
        return flat
    }

    @MainActor
    static func pdf(_ source: URL, _ format: Format, _ output: URL) async throws {
        guard let doc = PDFDocument(url: source), !doc.isLocked, let page = doc.page(at: 0) else {
            throw Failure("Couldn't open that PDF (locked or damaged)")
        }
        // shortcut: OCR only when the whole PDF has no text layer; a part-scanned PDF keeps just its selectable text.
        if format.isText, isScan(doc) {
            let text = try await OCR.text(source)
            guard !text.isEmpty else { throw Failure("Couldn't find any text in this PDF, even by reading the pages") }
            return try write(plain: text, as: format, to: output)
        }
        if format == .md || format == .docx {
            let text = PDFText.attributed(doc)
            guard text.length > 0 else { throw Failure("No selectable text in this PDF (it may be a scan)") }
            if format == .md {
                try PDFText.markdown(doc).write(to: output, atomically: true, encoding: .utf8)
            } else {
                try text.data(from: NSRange(location: 0, length: text.length),
                              documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML]).write(to: output)
            }
            return
        }
        if format == .txt {
            guard let text = doc.string, !text.isEmpty else { throw Failure("No selectable text in this PDF") }
            try text.write(to: output, atomically: true, encoding: .utf8)
            return
        }
        // shortcut: first page only; loop over pages if multi-page export is wanted.
        var size = page.bounds(for: .cropBox).size
        if page.rotation % 180 != 0 { size = CGSize(width: size.height, height: size.width) }
        let thumbnail = page.thumbnail(of: CGSize(width: size.width * 2, height: size.height * 2), for: .cropBox)
        guard let tiff = thumbnail.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
              let data = bitmap.representation(using: format == .png ? .png : .jpeg, properties: [:]) else {
            throw Failure("Couldn't render the page")
        }
        try data.write(to: output)
    }

    /// True for a PDF with no selectable text on any page: TXT, Markdown and DOCX read it with OCR.
    public static func isScan(_ url: URL) -> Bool {
        guard kind(url.pathExtension) == .pdf, let doc = PDFDocument(url: url), !doc.isLocked else { return false }
        return isScan(doc)
    }

    /// Stops at the first page with text, so ordinary PDFs answer after one page.
    static func isScan(_ doc: PDFDocument) -> Bool {
        !(0..<doc.pageCount).contains { doc.page(at: $0)?.string?.contains { !$0.isWhitespace } == true }
    }

    /// Plain text saved as TXT, Markdown (plain lines read fine as Markdown) or Word.
    static func write(plain text: String, as format: Format, to output: URL) throws {
        if format == .docx {
            let styled = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 12)])
            try styled.data(from: NSRange(location: 0, length: styled.length),
                            documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML]).write(to: output)
        } else {
            try text.write(to: output, atomically: true, encoding: .utf8)
        }
    }

    @MainActor
    static func document(_ source: URL, _ format: Format, _ output: URL) throws {
        let text: NSAttributedString
        let ext = source.pathExtension.lowercased()
        if ext == "md" || ext == "markdown" {
            let markdown = try String(contentsOf: source, encoding: .utf8)
            let parsed = try AttributedString(markdown: markdown, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))
            text = NSAttributedString(parsed)
        } else if ext == "txt" {
            var encoding = String.Encoding.utf8
            text = NSAttributedString(string: try String(contentsOf: source, usedEncoding: &encoding),
                                      attributes: [.font: NSFont.systemFont(ofSize: 12)])
        } else {
            text = try NSAttributedString(url: source, options: [:], documentAttributes: nil)
        }

        if format == .pdf { return try printPDF(text, to: output) }
        if format == .txt {
            try text.string.write(to: output, atomically: true, encoding: .utf8)
            return
        }
        let type: NSAttributedString.DocumentType = switch format {
        case .docx: .officeOpenXML
        case .rtf: .rtf
        case .odt: .openDocument
        default: .html
        }
        try text.data(from: NSRange(location: 0, length: text.length), documentAttributes: [.documentType: type])
            .write(to: output)
    }

    @MainActor
    static func printPDF(_ text: NSAttributedString, to output: URL) throws {
        let info = NSPrintInfo(dictionary: [.jobDisposition: NSPrintInfo.JobDisposition.save, .jobSavingURL: output])
        info.paperSize = NSSize(width: 595, height: 842)  // A4
        info.topMargin = 56; info.bottomMargin = 56; info.leftMargin = 56; info.rightMargin = 56
        info.isVerticallyCentered = false
        info.horizontalPagination = .fit

        let view = NSTextView(frame: NSRect(x: 0, y: 0, width: 595 - 112, height: 842 - 112))
        view.appearance = NSAppearance(named: .aqua)  // keep text dark when the Mac is in dark mode
        view.textStorage?.setAttributedString(text)
        view.sizeToFit()
        let operation = NSPrintOperation(view: view, printInfo: info)
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false
        guard operation.run() else { throw Failure("Couldn't write the PDF") }
    }

    static func media(_ source: URL, _ format: Format, _ output: URL) async throws {
        if format == .wav || format == .aiff {
            return try await Task.detached { try pcm(source, format, output) }.value
        }
        let preset = format == .m4a ? AVAssetExportPresetAppleM4A : AVAssetExportPresetHighestQuality
        guard let session = AVAssetExportSession(asset: AVURLAsset(url: source), presetName: preset) else {
            throw Failure("Couldn't read that media file")
        }
        let type: AVFileType = switch format {
        case .mp4: .mp4
        case .mov: .mov
        default: .m4a
        }
        try await session.export(to: output, as: type)
    }

    static func pcm(_ source: URL, _ format: Format, _ output: URL) throws {
        let input = try AVAudioFile(forReading: source)
        let rate = input.processingFormat.sampleRate
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate,
            AVNumberOfChannelsKey: input.processingFormat.channelCount,
            AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: format == .aiff,
        ]
        let out = try AVAudioFile(forWriting: output, settings: settings)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: input.processingFormat, frameCapacity: 32768) else {
            throw Failure("Couldn't allocate an audio buffer")
        }
        while input.framePosition < input.length {
            try input.read(into: buffer)
            if buffer.frameLength == 0 { break }
            try out.write(from: buffer)
        }
    }
}
