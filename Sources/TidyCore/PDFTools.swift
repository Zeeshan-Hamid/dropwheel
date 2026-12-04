import Foundation
import PDFKit

/// PDF operations that are not one-format-to-another conversions. Same rules as `Converter`:
/// the result is a new file next to the (first) source, sources are never modified, partial output is removed.
enum PDFTools {
    /// Joins PDFs and images into one PDF, ordered by file name (natural order), since Finder's drop order is unreliable.
    static func combine(_ sources: [URL]) throws -> URL {
        guard sources.count >= 2 else { throw Converter.Failure("Pick at least two files to combine") }
        let sorted = sources.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        let output = sorted[0].deletingLastPathComponent()
            .appendingPathComponent("\(sorted[0].deletingPathExtension().lastPathComponent) combined.pdf").unused
        do {
            let result = PDFDocument()
            for source in sorted {
                if Converter.kind(source.pathExtension) == .pdf {
                    let doc = try open(source)
                    for index in 0..<doc.pageCount {
                        guard let page = doc.page(at: index)?.copy() as? PDFPage else { throw unreadable(source) }
                        result.insert(page, at: result.pageCount)
                    }
                } else {
                    result.insert(try Converter.page(image: source), at: result.pageCount)
                }
            }
            guard result.write(to: output) else { throw Converter.Failure("Couldn't write the PDF") }
        } catch {
            try? FileManager.default.removeItem(at: output)
            throw error
        }
        return output
    }

    /// Saves a smaller copy by downsampling images; text-only PDFs usually can't shrink.
    static func compress(_ source: URL) throws -> URL {
        let output = source.deletingLastPathComponent()
            .appendingPathComponent("\(source.deletingPathExtension().lastPathComponent) compressed.pdf").unused
        do {
            let options: [PDFDocumentWriteOption: Any] = [.saveImagesAsJPEGOption: true, .optimizeImagesForScreenOption: true]
            guard try open(source).write(to: output, withOptions: options) else { throw Converter.Failure("Couldn't write the PDF") }
            func size(_ url: URL) -> Int { (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0 }
            guard size(output) < size(source) else {
                throw Converter.Failure("\(source.lastPathComponent) is already as small as it gets")
            }
        } catch {
            try? FileManager.default.removeItem(at: output)
            throw error
        }
        return output
    }

    /// Saves a copy with every page rotated another 90° clockwise.
    static func rotate(_ source: URL) throws -> URL {
        let output = source.deletingLastPathComponent()
            .appendingPathComponent("\(source.deletingPathExtension().lastPathComponent) rotated.pdf").unused
        do {
            let document = try open(source)
            for index in 0..<document.pageCount {
                guard let page = document.page(at: index) else { throw unreadable(source) }
                page.rotation = (page.rotation + 90 + 360) % 360
            }
            guard document.write(to: output) else { throw Converter.Failure("Couldn't write the PDF") }
        } catch {
            try? FileManager.default.removeItem(at: output)
            throw error
        }
        return output
    }

    private static func open(_ source: URL) throws -> PDFDocument {
        guard let doc = PDFDocument(url: source), !doc.isLocked else { throw unreadable(source) }
        return doc
    }

    private static func unreadable(_ source: URL) -> Converter.Failure {
        Converter.Failure("Couldn't open \(source.lastPathComponent) (locked or damaged)")
    }
}
