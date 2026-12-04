import AppKit
import PDFKit
import Testing
@testable import TidyCore

private func u(_ name: String) -> URL { URL(fileURLWithPath: "/x/\(name)") }

/// A PDF whose pages are blank images of the given sizes (distinct sizes identify pages).
private func makePDF(_ url: URL, sizes: [CGSize]) throws {
    let doc = PDFDocument()
    for size in sizes {
        let image = NSImage(size: size)
        image.lockFocus(); NSColor.white.set(); NSRect(origin: .zero, size: size).fill(); image.unlockFocus()
        doc.insert(PDFPage(image: image)!, at: doc.pageCount)
    }
    #expect(doc.write(to: url))
}

private func noisePDF(_ url: URL) throws {
    let n = 1500
    var bytes = [UInt8](repeating: 0, count: n * n * 4)
    var rng = SystemRandomNumberGenerator()
    for i in 0..<bytes.count { bytes[i] = i % 4 == 3 ? 255 : UInt8.random(in: 0...255, using: &rng) }
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    bytes.withUnsafeBufferPointer { rep.bitmapData!.update(from: $0.baseAddress!, count: min($0.count, rep.bytesPerRow * n)) }
    let image = NSImage(size: NSSize(width: n, height: n))
    image.addRepresentation(rep)
    let doc = PDFDocument()
    doc.insert(PDFPage(image: image)!, at: 0)
    #expect(doc.write(to: url))
}

@Test func actionsTable() {
    #expect(Converter.actions(for: [u("a.png")]).filter { $0 == .combine || $0 == .compress || $0 == .rotate }.isEmpty)
    let two = Converter.actions(for: [u("a.png"), u("b.png")])
    #expect(two.contains(.combine) && !two.contains(.compress) && !two.contains(.rotate))
    #expect(Converter.actions(for: [u("a.png"), u("b.pdf")]).filter { $0 == .combine || $0 == .compress || $0 == .rotate } == [.combine])
    let one = Converter.actions(for: [u("a.pdf")])
    #expect(one.contains(.compress) && one.contains(.rotate) && !one.contains(.combine))
    let pdfs = Converter.actions(for: [u("a.pdf"), u("b.pdf")])
    #expect(pdfs.contains(.combine) && pdfs.contains(.compress) && pdfs.contains(.rotate))
    let mixed = Converter.actions(for: [u("a.pdf"), u("b.txt")])
    #expect(!mixed.contains(.combine) && !mixed.contains(.compress) && !mixed.contains(.rotate))
    let files = [u("a.png"), u("b.jpg")]
    #expect(Converter.actions(for: files).compactMap { if case .convert(let f) = $0 { f } else { nil } } == Converter.targets(for: files))
}

@Test func combineMixedInNaturalOrder() throws {
    let dir = try tempDir()
    defer { try? fm.removeItem(at: dir) }
    let p2 = dir.appendingPathComponent("p2.pdf"), p10 = dir.appendingPathComponent("p10.pdf"), png = dir.appendingPathComponent("z.png")
    try makePDF(p2, sizes: [CGSize(width: 100, height: 100)])
    try makePDF(p10, sizes: [CGSize(width: 200, height: 200), CGSize(width: 200, height: 200)])
    try makePNG(png)
    let before = try [p2, p10, png].map { try Data(contentsOf: $0) }

    let out = try PDFTools.combine([png, p10, p2])
    #expect(out.lastPathComponent == "p2 combined.pdf")
    let doc = try #require(PDFDocument(url: out))
    #expect(doc.pageCount == 4)
    #expect(doc.page(at: 0)?.bounds(for: .mediaBox).width == 100)  // p2 before p10
    #expect(doc.page(at: 1)?.bounds(for: .mediaBox).width == 200)
    #expect(try [p2, p10, png].map { try Data(contentsOf: $0) } == before)
    #expect(try PDFTools.combine([png, p10, p2]).lastPathComponent == "p2 combined (1).pdf")
    #expect(throws: (any Error).self) { try PDFTools.combine([p2]) }
}

@Test func combineLockedFails() throws {
    let dir = try tempDir()
    defer { try? fm.removeItem(at: dir) }
    let good = dir.appendingPathComponent("a.pdf"), locked = dir.appendingPathComponent("b.pdf")
    try makePDF(good, sizes: [CGSize(width: 100, height: 100)])
    let doc = PDFDocument(url: good)!
    #expect(doc.write(to: locked, withOptions: [.userPasswordOption: "pw", .ownerPasswordOption: "pw"]))
    let count = try fm.contentsOfDirectory(atPath: dir.path).count
    #expect(throws: (any Error).self) { try PDFTools.combine([good, locked]) }
    #expect(try fm.contentsOfDirectory(atPath: dir.path).count == count)
}

@Test func compressShrinksImageHeavyPDF() throws {
    let dir = try tempDir()
    defer { try? fm.removeItem(at: dir) }
    let src = dir.appendingPathComponent("scan.pdf")
    try noisePDF(src)
    let before = try Data(contentsOf: src)
    let out = try PDFTools.compress(src)
    let (a, b) = (before.count, try Data(contentsOf: out).count)
    print("compress sizes: \(a) -> \(b)")
    #expect(out.lastPathComponent == "scan compressed.pdf")
    #expect(b < a)
    #expect(PDFDocument(url: out)?.pageCount == 1)
    #expect(try Data(contentsOf: src) == before)
}

@Test func compressAlreadySmallThrowsAndLeavesNothingThrowsAndLeavesNothing() throws {
    let dir = try tempDir()
    defer { try? fm.removeItem(at: dir) }
    let pdf = dir.appendingPathComponent("t.pdf")
    try makePDF(pdf, sizes: [CGSize(width: 20, height: 20)])  // tiny: rewriting can't make it smaller
    let count = try fm.contentsOfDirectory(atPath: dir.path).count
    #expect(throws: (any Error).self) { try PDFTools.compress(pdf) }
    #expect(try fm.contentsOfDirectory(atPath: dir.path).count == count)
}

@Test func rotateTurnsEveryPageAndLeavesOriginalAlone() throws {
    let dir = try tempDir()
    defer { try? fm.removeItem(at: dir) }
    let source = dir.appendingPathComponent("deck.pdf")
    try makePDF(source, sizes: [
        CGSize(width: 100, height: 140),
        CGSize(width: 200, height: 120),
        CGSize(width: 120, height: 180),
    ])
    let before = try Data(contentsOf: source)

    let output = try PDFTools.rotate(source)
    #expect(output.lastPathComponent == "deck rotated.pdf")
    let document = try #require(PDFDocument(url: output))
    #expect(document.pageCount == 3)
    for index in 0..<document.pageCount {
        #expect(document.page(at: index)?.rotation == 90)
    }
    #expect(PDFDocument(url: source)?.page(at: 0)?.rotation == 0)
    #expect(try Data(contentsOf: source) == before)

    let second = try PDFTools.rotate(source)
    #expect(second.lastPathComponent == "deck rotated (1).pdf")
}

@Test func rotateDamagedPDFLeavesNoPartialOutput() throws {
    let dir = try tempDir()
    defer { try? fm.removeItem(at: dir) }
    let source = dir.appendingPathComponent("broken.pdf")
    try Data("not a pdf".utf8).write(to: source)
    let before = try fm.contentsOfDirectory(atPath: dir.path)

    #expect(throws: (any Error).self) { try PDFTools.rotate(source) }
    #expect(try fm.contentsOfDirectory(atPath: dir.path) == before)
}

@MainActor @Test func performCarriesOn() async throws {
    let dir = try tempDir()
    defer { try? fm.removeItem(at: dir) }
    let good = dir.appendingPathComponent("a.pdf"), bad = dir.appendingPathComponent("b.pdf")
    try noisePDF(good)
    try Data("not a pdf".utf8).write(to: bad)
    let shrink = await Converter.perform(.compress, on: [good, bad])
    #expect(shrink.made.count == 1 && shrink.failure != nil)
    let copy = dir.appendingPathComponent("c.pdf")
    try fm.copyItem(at: good, to: copy)
    let merged = await Converter.perform(.combine, on: [good, copy])
    #expect(merged.made.count == 1)
}
