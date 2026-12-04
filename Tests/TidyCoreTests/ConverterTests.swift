import AVFoundation
import AppKit
import PDFKit
import Testing
@testable import TidyCore

func makePNG(_ url: URL) throws {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 40, pixelsHigh: 30, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    try rep.representation(using: .png, properties: [:])!.write(to: url)  // fully transparent
}

func makeWAV(_ url: URL) throws {
    let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
    let file = try AVAudioFile(forWriting: url, settings: format.settings)
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44100)!
    buffer.frameLength = 44100
    for i in 0..<44100 { buffer.floatChannelData![0][i] = sin(Float(i) * 0.06) * 0.3 }
    try file.write(from: buffer)
}

@Test func targetTable() {
    let png = URL(fileURLWithPath: "/x/a.png"), jpg = URL(fileURLWithPath: "/x/b.JPG")
    #expect(!Converter.targets(for: png).contains(.png))
    #expect(!Converter.targets(for: jpg).contains(.jpeg))
    #expect(Converter.targets(for: [png, jpg]) == [.heic, .tiff, .gif, .pdf])
    #expect(Converter.targets(for: URL(fileURLWithPath: "/x/a.pages")).isEmpty)
    #expect(Converter.targets(for: [png, URL(fileURLWithPath: "/x/a.mp4")]).isEmpty)
}

/// Every image and document target, from a real file, checked by reading the output back.
@MainActor @Test func everyImageConversion() async throws {
    let dir = try tempDir()
    defer { try? fm.removeItem(at: dir) }
    let png = dir.appendingPathComponent("pic.png")
    try makePNG(png)
    let original = try Data(contentsOf: png)
    for format in Converter.targets(for: png) {
        let out = try await Converter.convert(png, to: format)
        if format == .pdf {
            #expect(PDFDocument(url: out)?.pageCount == 1)
        } else {
            let image = NSBitmapImageRep(data: try Data(contentsOf: out))
            #expect(image?.pixelsWide == 40, "\(format.label)")
            if format == .jpeg { #expect((image?.colorAt(x: 5, y: 5)?.redComponent ?? 0) > 0.9) }
        }
    }
    #expect(try Data(contentsOf: png) == original)
    let again = try await Converter.convert(png, to: .jpeg)
    #expect(again.lastPathComponent == "pic (1).jpg")
}

@MainActor @Test func everyDocumentConversion() async throws {
    let dir = try tempDir()
    defer { try? fm.removeItem(at: dir) }
    try write(dir, "seed.txt", String(repeating: "Hello Tidy line\n", count: 200))
    var sources = [dir.appendingPathComponent("seed.txt")]
    for format in [Format.docx, .rtf, .odt, .html] {
        sources.append(try await Converter.convert(sources[0], to: format))
    }
    try write(dir, "readme.md", "# Title\n\nHello **Tidy**")
    sources.append(dir.appendingPathComponent("readme.md"))
    for source in sources {
        for format in Converter.targets(for: source) {
            let out = try await Converter.convert(source, to: format)
            if format == .pdf {
                let doc = PDFDocument(url: out)
                #expect(doc?.string?.contains("Tidy") == true, "\(source.lastPathComponent) pdf")
                if source.lastPathComponent != "readme.md" { #expect((doc?.pageCount ?? 0) > 1) }
            } else {
                let text = try NSAttributedString(url: out, options: [:], documentAttributes: nil).string
                #expect(text.contains("Tidy"), "\(source.lastPathComponent) -> \(format.label)")
            }
        }
    }
    let pdf = try await Converter.convert(sources[0], to: .pdf)
    for format in Converter.targets(for: pdf) {
        let out = try await Converter.convert(pdf, to: format)
        #expect(try Data(contentsOf: out).count > 100)
    }
}

@MainActor @Test func audioAndVideoConversion() async throws {
    let dir = try tempDir()
    defer { try? fm.removeItem(at: dir) }
    let wav = dir.appendingPathComponent("tone.wav")
    try makeWAV(wav)
    let m4a = try await Converter.convert(wav, to: .m4a)
    let aiff = try await Converter.convert(wav, to: .aiff)
    let back = try await Converter.convert(m4a, to: .wav)
    for url in [m4a, aiff, back] {
        let seconds = try await AVURLAsset(url: url).load(.duration).seconds
        #expect(abs(seconds - 1) < 0.2, "\(url.lastPathComponent)")
    }

    let mov = dir.appendingPathComponent("clip.mov")
    try await makeMovie(mov)
    let mp4 = try await Converter.convert(mov, to: .mp4)
    #expect(try await AVURLAsset(url: mp4).load(.duration).seconds > 0.5)
    let mov2 = try await Converter.convert(mp4, to: .mov)
    #expect(try await AVURLAsset(url: mov2).load(.duration).seconds > 0.5)
    // no audio track: must fail cleanly and leave nothing behind
    let before = try fm.contentsOfDirectory(atPath: dir.path).count
    await #expect(throws: (any Error).self) { try await Converter.convert(mov, to: .m4a) }
    #expect(try fm.contentsOfDirectory(atPath: dir.path).count == before)
}

@MainActor func makeMovie(_ url: URL) async throws {
    let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 64,
    ])
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
    writer.add(input)
    writer.startWriting()
    writer.startSession(atSourceTime: .zero)
    var buffer: CVPixelBuffer?
    CVPixelBufferCreate(nil, 64, 64, kCVPixelFormatType_32ARGB, nil, &buffer)
    for frame in 0..<30 {
        while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
        adaptor.append(buffer!, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 30))
    }
    input.markAsFinished()
    await writer.finishWriting()
}
