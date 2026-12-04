import AppKit
import PDFKit

/// Rebuilds paragraphs and headings from a PDF's positioned lines.
/// shortcut: text only. Tables, columns and pictures are not reconstructed.
enum PDFText {
    struct Block {
        var text: NSMutableAttributedString
        var size: CGFloat
        var heading = 0
        var bullet = false
    }

    private static let bulletPattern = #"^\s*[•◦▪‣●–]\s+"#

    static func blocks(_ document: PDFDocument) -> [Block] {
        var blocks: [Block] = []
        var weight: [CGFloat: Int] = [:]
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index),
                  let all = page.selection(for: page.bounds(for: .cropBox)) else { continue }
            var previous: CGRect?
            let lines = all.selectionsByLine()
            // The text column's right edge: a line that stops well short of it ended its paragraph.
            let margin = lines.map { $0.bounds(for: page).maxX }.max() ?? 0
            let left = lines.map { $0.bounds(for: page).minX }.min() ?? 0
            for line in lines {
                guard let attributed = line.attributedString else { continue }
                let raw = attributed.string.trimmingCharacters(in: .whitespacesAndNewlines)
                if raw.isEmpty { continue }
                let bounds = line.bounds(for: page)
                var size: CGFloat = 0
                attributed.enumerateAttribute(.font, in: NSRange(location: 0, length: attributed.length)) { font, _, _ in
                    size = max(size, ((font as? NSFont)?.pointSize ?? 0).rounded())
                }
                weight[size, default: 0] += raw.count

                let text = NSMutableAttributedString(attributedString: attributed)
                while text.string.last?.isWhitespace == true { text.deleteCharacters(in: NSRange(location: text.length - 1, length: 1)) }
                let bullet = raw.range(of: bulletPattern, options: .regularExpression) != nil
                // A line continues the paragraph when it sits right under it in the same size.
                let continues = previous.map {
                    $0.minY - bounds.maxY < bounds.height * 0.6 && bounds.minY < $0.minY
                        && $0.maxX > left + (margin - left) * 0.8
                } ?? false
                if continues, !bullet, let last = blocks.last, last.size == size {
                    last.text.append(NSAttributedString(string: " ", attributes: text.attributes(at: 0, effectiveRange: nil)))
                    last.text.append(text)
                    blocks[blocks.count - 1] = last
                } else {
                    blocks.append(Block(text: text, size: size, bullet: bullet))
                }
                previous = bounds
            }
        }
        // The most used size is body text; clearly larger ones are headings, biggest first.
        let body = weight.max { $0.value < $1.value }?.key ?? 12
        let levels = weight.keys.filter { $0 >= body * 1.15 }.sorted(by: >)
        for i in blocks.indices {
            if let level = levels.firstIndex(of: blocks[i].size), blocks[i].text.length < 200 {
                blocks[i].heading = min(level + 1, 4)
            }
        }
        return blocks
    }

    static func markdown(_ document: PDFDocument) -> String {
        var out = ""
        var inList = false
        for block in blocks(document) {
            var line = block.text.string.trimmingCharacters(in: .whitespaces)
            if block.bullet {
                line = "- " + line.replacingOccurrences(of: bulletPattern, with: "", options: .regularExpression)
            } else if block.heading > 0 {
                line = String(repeating: "#", count: block.heading) + " " + line
            }
            out += (out.isEmpty ? "" : block.bullet && inList ? "\n" : "\n\n") + line
            inList = block.bullet
        }
        return out.isEmpty ? "" : out + "\n"
    }

    static func attributed(_ document: PDFDocument) -> NSAttributedString {
        let out = NSMutableAttributedString()
        for block in blocks(document) {
            let paragraph = block.text
            paragraph.append(NSAttributedString(string: "\n"))
            let style = NSMutableParagraphStyle()
            style.paragraphSpacing = 6
            style.headerLevel = block.heading
            paragraph.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: paragraph.length))
            out.append(paragraph)
        }
        return out
    }
}
