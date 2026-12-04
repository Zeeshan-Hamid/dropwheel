import AppKit
import WebKit

/// Markdown and Mermaid to PDF, drawn by WebKit with the vendored marked and mermaid libraries.
/// Input files are untrusted: the page's policy blocks every script and network load of its own;
/// only the code injected from here runs.
@MainActor
final class Renderer: NSObject, WKNavigationDelegate {
    private let width: CGFloat = 483  // A4 width minus 56 pt margins
    private var web: WKWebView!
    private var window: NSWindow!
    private var loaded: CheckedContinuation<Void, Never>?
    private var printed: CheckedContinuation<Bool, Never>?
    private var allowLoad = true

    static func library(_ name: String) throws -> String {
        // Bundle.module only looks beside the app, so check Resources first.
        let packaged = Bundle.main.resourceURL?.appendingPathComponent("Tidy_TidyCore.bundle")
        let bundle = packaged.flatMap(Bundle.init(url:)) ?? Bundle.module
        guard let url = bundle.url(forResource: name, withExtension: "js", subdirectory: "Web") else {
            throw Converter.Failure("Missing \(name).js in the app bundle")
        }
        return try String(contentsOf: url, encoding: .utf8)
    }

    private static let page = """
    <!doctype html><html><head><meta charset="utf-8">
    <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; img-src data:; font-src data:">
    <style>
    html,body{margin:0;padding:0;background:#fff;color:#1a1a1a}
    body{font:11pt/1.5 Helvetica,Arial,sans-serif;word-wrap:break-word}
    h1,h2,h3,h4{line-height:1.25;margin:1.2em 0 .5em;break-after:avoid}
    h1{font-size:21pt}h2{font-size:16pt}h3{font-size:13pt}h1:first-child{margin-top:0}
    pre{background:#f4f4f5;padding:8pt;border-radius:4pt;white-space:pre-wrap;break-inside:avoid}
    code{font:9.5pt Menlo,monospace}
    table{border-collapse:collapse;width:100%}th,td{border:.5pt solid #bbb;padding:3pt 6pt;text-align:left}
    tr,img,svg{break-inside:avoid}
    img{max-width:100%}
    blockquote{margin:0;padding-left:10pt;border-left:2pt solid #ccc;color:#555}
    .diagram{text-align:center;margin:10pt 0;break-inside:avoid}
    .diagram svg{max-width:100%;max-height:700pt;height:auto}
    .broken{color:#b00020;font-size:9pt}
    </style></head><body></body></html>
    """

    private func load(libraries: [String]) async throws {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let frame = NSRect(x: 0, y: 0, width: width, height: 730)
        web = WKWebView(frame: frame, configuration: configuration)
        web.navigationDelegate = self
        web.appearance = NSAppearance(named: .aqua)
        window = NSWindow(contentRect: frame.offsetBy(dx: -4000, dy: -4000), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = web
        await withCheckedContinuation { loaded = $0; web.loadHTMLString(Self.page, baseURL: nil) }
        // The trailing 0 keeps the result a value WebKit can hand back.
        for name in libraries { _ = try await web.evaluateJavaScript(try Self.library(name) + "\n;0") }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        allowLoad = false
        loaded?.resume()
        loaded = nil
    }

    // Nothing in a document may navigate the page away (links, meta refresh).
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        allowLoad ? .allow : .cancel
    }

    private static let draw = """
    mermaid.initialize({startOnLoad:false, securityLevel:'strict', theme:'neutral', fontFamily:'Helvetica,Arial,sans-serif', htmlLabels:false, flowchart:{htmlLabels:false}});
    let failed = 0, n = 0;
    async function diagram(source, host) {
        try { host.innerHTML = (await mermaid.render('d' + (n++), source)).svg; }
        catch (e) {
            failed++;
            host.innerHTML = '<p class="broken">This diagram has a syntax error.</p><pre></pre>';
            host.querySelector('pre').textContent = source;
        }
    }
    """

    /// A Markdown document, paginated on A4, with ```mermaid blocks drawn as diagrams.
    static func markdownPDF(_ markdown: String, to output: URL) async throws {
        let renderer = Renderer()
        defer { renderer.window?.close() }
        try await renderer.load(libraries: ["marked", "mermaid.min"])
        _ = try await renderer.web.callAsyncJavaScript(draw + """
        document.body.innerHTML = marked.parse(markdown.replace(/^---\\n[\\s\\S]*?\\n---\\n/, ''), {gfm:true});
        for (const code of document.querySelectorAll('pre > code.language-mermaid')) {
            const host = document.createElement('div');
            host.className = 'diagram';
            const source = code.textContent;
            code.parentElement.replaceWith(host);
            await diagram(source, host);
        }
        await Promise.all([...document.images].map(i => i.decode().catch(() => {})));
        return failed;
        """, arguments: ["markdown": markdown], contentWorld: .page)
        try await renderer.paginate(to: output)
    }

    /// A single diagram on a page cut to its size.
    static func mermaidPDF(_ source: String, to output: URL) async throws {
        let renderer = Renderer()
        defer { renderer.window?.close() }
        try await renderer.load(libraries: ["mermaid.min"])
        let size = try await renderer.web.callAsyncJavaScript(draw + """
        const host = document.createElement('div');
        host.style.cssText = 'display:inline-block;padding:24px';
        document.body.appendChild(host);
        await diagram(source, host);
        if (failed) return null;
        const svg = host.querySelector('svg'), box = svg.viewBox.baseVal;
        svg.style.maxWidth = 'none';
        svg.setAttribute('width', box.width);
        svg.setAttribute('height', box.height);
        return [box.width + 48, box.height + 48];
        """, arguments: ["source": source], contentWorld: .page) as? [Double]
        guard let size, size.count == 2 else { throw Converter.Failure("That Mermaid diagram has a syntax error") }
        renderer.web.frame.size = NSSize(width: size[0], height: size[1])
        let configuration = WKPDFConfiguration()
        configuration.rect = CGRect(x: 0, y: 0, width: size[0], height: size[1])
        try await renderer.web.pdf(configuration: configuration).write(to: output)
    }

    private func paginate(to output: URL) async throws {
        let info = NSPrintInfo(dictionary: [.jobDisposition: NSPrintInfo.JobDisposition.save, .jobSavingURL: output])
        info.paperSize = NSSize(width: 595, height: 842)
        info.topMargin = 56; info.bottomMargin = 56; info.leftMargin = 56; info.rightMargin = 56
        info.isVerticallyCentered = false
        info.horizontalPagination = .fit
        let operation = web.printOperation(with: info)
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false
        operation.view?.frame = web.bounds
        // WebKit prints blank pages with run(); it needs the window-modal form.
        let ok = await withCheckedContinuation { continuation in
            printed = continuation
            operation.runModal(for: window, delegate: self, didRun: #selector(didPrint(_:success:contextInfo:)), contextInfo: nil)
        }
        if !ok { throw Converter.Failure("Couldn't write the PDF") }
    }

    @objc private func didPrint(_ operation: NSPrintOperation, success: Bool, contextInfo: UnsafeMutableRawPointer?) {
        printed?.resume(returning: success)
        printed = nil
    }

    /// Puts pictures that sit next to the document into it, since the page may not read files.
    static func inlineImages(_ markdown: String, folder: URL) -> String {
        let root = folder.standardizedFileURL.resolvingSymlinksInPath().path + "/"
        let types = ["png": "png", "jpg": "jpeg", "jpeg": "jpeg", "gif": "gif", "webp": "webp", "svg": "svg+xml"]
        var result = markdown
        let pattern = try! NSRegularExpression(pattern: #"!\[[^\]]*\]\(([^)\s]+)"#)
        for match in pattern.matches(in: markdown, range: NSRange(markdown.startIndex..., in: markdown)).reversed() {
            guard let range = Range(match.range(at: 1), in: markdown) else { continue }
            let link = String(markdown[range])
            let url = URL(fileURLWithPath: link.removingPercentEncoding ?? link, relativeTo: folder)
                .standardizedFileURL.resolvingSymlinksInPath()
            // Only files inside the document's own folder.
            guard !link.contains("://"), url.path.hasPrefix(root), let type = types[url.pathExtension.lowercased()],
                  let data = try? Data(contentsOf: url) else { continue }
            result.replaceSubrange(range, with: "data:image/\(type);base64,\(data.base64EncodedString())")
        }
        return result
    }
}
