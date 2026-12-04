import AppKit
import PDFKit
import Testing
@testable import TidyCore

private let sample = """
# Quarterly Report

An opening **paragraph** with enough words to be treated as ordinary body text by the reader.

## Findings

- first finding
- second finding

| Name | Value |
|------|-------|
| alpha | 42 |

```mermaid
flowchart LR
  Ingest[Ingest] --> Publish[Publish]
```

<script>document.body.innerHTML = 'HIJACKED'</script>
<img src="x" onerror="document.body.innerHTML = 'HIJACKED'">
<meta http-equiv="refresh" content="0;url=https://example.com">
"""

@MainActor @Suite(.serialized) struct Rendering {
    @Test func markdownWithDiagramToPDF() async throws {
        let dir = try tempDir()
        defer { try? fm.removeItem(at: dir) }
        try write(dir, "report.md", sample)
        let pdf = try await Converter.convert(dir.appendingPathComponent("report.md"), to: .pdf)
        let text = try #require(PDFDocument(url: pdf)?.string)
        for word in ["Quarterly Report", "Findings", "second finding", "alpha", "42", "Ingest", "Publish"] {
            #expect(text.contains(word), "missing \(word)")
        }
        #expect(!text.contains("# Quarterly") && !text.contains("flowchart") && !text.contains("HIJACKED"))

        // and back again: headings and bullets survive
        let md = try String(contentsOf: try await Converter.convert(pdf, to: .md), encoding: .utf8)
        #expect(md.contains("# Quarterly Report") && md.contains("## Findings"), "\(md)")
        #expect(md.contains("ordinary body text"))
        #expect(!md.contains("first finding second finding"), "short lines must not merge: \(md)")

        let docx = try await Converter.convert(pdf, to: .docx)
        let word = try NSAttributedString(url: docx, options: [:], documentAttributes: nil).string
        #expect(word.contains("Quarterly Report") && word.contains("second finding"))
    }

    @Test func longMarkdownPaginates() async throws {
        let dir = try tempDir()
        defer { try? fm.removeItem(at: dir) }
        try write(dir, "long.md", (1...150).map { "Paragraph number \($0) of a long document." }.joined(separator: "\n\n"))
        let pdf = try await Converter.convert(dir.appendingPathComponent("long.md"), to: .pdf)
        let doc = try #require(PDFDocument(url: pdf))
        #expect(doc.pageCount > 2)
        #expect(doc.string?.contains("number 150") == true)
        #expect(abs((doc.page(at: 0)?.bounds(for: .mediaBox).width ?? 0) - 595) < 2)
    }

    @Test func mermaidToPDF() async throws {
        let dir = try tempDir()
        defer { try? fm.removeItem(at: dir) }
        try write(dir, "flow.mmd", "sequenceDiagram\n  Alice->>Bob: Handshake\n")
        let pdf = try await Converter.convert(dir.appendingPathComponent("flow.mmd"), to: .pdf)
        let doc = try #require(PDFDocument(url: pdf))
        #expect(doc.pageCount == 1 && doc.string?.contains("Handshake") == true)

        try write(dir, "bad.mmd", "flowchart LR\n  A --> ((((")
        await #expect(throws: (any Error).self) { try await Converter.convert(dir.appendingPathComponent("bad.mmd"), to: .pdf) }
        #expect(!fm.fileExists(atPath: dir.appendingPathComponent("bad.pdf").path))
    }

    @Test func imagesOnlyFromTheDocumentFolder() throws {
        let dir = try tempDir()
        defer { try? fm.removeItem(at: dir) }
        try write(dir, "docs/pic.png", "p")
        try write(dir, "secret.png", "s")
        let out = Renderer.inlineImages("![a](pic.png) ![b](../secret.png) ![c](https://x.test/y.png)", folder: dir.appendingPathComponent("docs"))
        #expect(out.contains("![a](data:image/png;base64,cA==)"))
        #expect(out.contains("![b](../secret.png)") && out.contains("![c](https://x.test/y.png)"))
    }
}
