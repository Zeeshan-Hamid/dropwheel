import AppKit
import PDFKit
import Testing
@testable import TidyCore

/// A "scan": each page is only a picture of text, with no text layer.
func makeScannedPDF(_ url: URL, pages: [String]) throws {
    let doc = PDFDocument()
    for text in pages {
        let image = NSImage(size: NSSize(width: 1240, height: 1754), flipped: false) { rect in
            NSColor.white.setFill()
            rect.fill()
            (text as NSString).draw(in: rect.insetBy(dx: 100, dy: 150),
                                    withAttributes: [.font: NSFont.systemFont(ofSize: 44), .foregroundColor: NSColor.black])
            return true
        }
        doc.insert(try #require(PDFPage(image: image)), at: doc.pageCount)
    }
    #expect(doc.write(to: url))
}

@MainActor @Test func scannedPDFReadsWithOCR() async throws {
    let dir = try tempDir()
    defer { try? fm.removeItem(at: dir) }
    let scan = dir.appendingPathComponent("scan.pdf")
    try makeScannedPDF(scan, pages: ["Quarterly invoice from Dropwheel", "Second page says thank you"])
    #expect(PDFDocument(url: scan)?.string?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    let original = try Data(contentsOf: scan)

    for format in [Format.txt, .md, .docx] {
        let out = try await Converter.convert(scan, to: format)
        let text = format == .docx
            ? try NSAttributedString(url: out, options: [:], documentAttributes: nil).string
            : try String(contentsOf: out, encoding: .utf8)
        #expect(text.localizedCaseInsensitiveContains("invoice"), "\(format.label): \(text)")
        #expect(text.localizedCaseInsensitiveContains("thank you"), "\(format.label): \(text)")
        // page order kept, pages separated by a blank line
        let first = try #require(text.range(of: "invoice", options: .caseInsensitive))
        let second = try #require(text.range(of: "thank", options: .caseInsensitive))
        #expect(first.lowerBound < second.lowerBound)
        if format != .docx { #expect(text.contains("\n\n")) }
    }
    #expect(try Data(contentsOf: scan) == original)
}

@MainActor @Test func blankScanFailsCleanly() async throws {
    let dir = try tempDir()
    defer { try? fm.removeItem(at: dir) }
    let blank = dir.appendingPathComponent("blank.pdf")
    try makeScannedPDF(blank, pages: [""])
    let before = try fm.contentsOfDirectory(atPath: dir.path).count
    await #expect(throws: Converter.Failure.self) { try await Converter.convert(blank, to: .txt) }
    #expect(try fm.contentsOfDirectory(atPath: dir.path).count == before)
}

/// PDFs with a text layer keep using it: no OCR, formatting and headings preserved.
@MainActor @Test func textPDFSkipsOCR() async throws {
    let dir = try tempDir()
    defer { try? fm.removeItem(at: dir) }
    try write(dir, "notes.txt", "Selectable text stays exact")
    let pdf = try await Converter.convert(dir.appendingPathComponent("notes.txt"), to: .pdf)
    let out = try await Converter.convert(pdf, to: .txt)
    #expect(try String(contentsOf: out, encoding: .utf8).contains("Selectable text stays exact"))
}

/// The wheel's "Read with OCR" hint: only PDFs with no text on any page count as scans.
@MainActor @Test func scanDetection() async throws {
    let dir = try tempDir()
    defer { try? fm.removeItem(at: dir) }
    let scan = dir.appendingPathComponent("scan.pdf")
    try makeScannedPDF(scan, pages: ["Words in a picture", "More words"])
    try write(dir, "notes.txt", "Real text")
    let text = try await Converter.convert(dir.appendingPathComponent("notes.txt"), to: .pdf)
    let png = dir.appendingPathComponent("pic.png")
    try makePNG(png)
    let mixed = try PDFTools.combine([scan, text])  // scanned pages plus one text page

    #expect(Converter.isScan(scan))
    #expect(!Converter.isScan(text))
    #expect(!Converter.isScan(mixed))
    #expect(!Converter.isScan(png))
    #expect(!Converter.isScan(dir.appendingPathComponent("missing.pdf")))
    #expect(Format.allCases.filter(\.isText) == [.txt, .docx, .md])
}
