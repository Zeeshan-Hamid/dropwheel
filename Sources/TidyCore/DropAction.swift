import Foundation

/// One slice of the wheel: convert each file to a format, or a PDF tool.
public enum DropAction: Hashable, Sendable {
    case convert(Format)
    /// Several PDFs and images joined into one PDF.
    case combine
    /// A smaller copy of each PDF.
    case compress
    /// A copy with every page turned 90° clockwise.
    case rotate

    public var label: String {
        switch self {
        case .convert(let format): format.label
        case .combine: "MERGE"
        case .compress: "SHRINK"
        case .rotate: "ROTATE"
        }
    }
}

extension Converter {
    /// What the wheel offers for a selection: shared formats first, then PDF tools.
    public static func actions(for urls: [URL]) -> [DropAction] {
        var actions = targets(for: urls).map(DropAction.convert)
        let kinds = urls.map { kind($0.pathExtension) }
        if urls.count > 1, kinds.allSatisfy({ $0 == .pdf || $0 == .image }) { actions.append(.combine) }
        if !urls.isEmpty, kinds.allSatisfy({ $0 == .pdf }) {
            actions.append(.compress)
            actions.append(.rotate)
        }
        return actions
    }

    /// Runs an action and returns the new files plus the last error. Per-file actions carry on past a failure.
    @MainActor
    public static func perform(_ action: DropAction, on urls: [URL]) async -> (made: [URL], failure: Error?) {
        var made: [URL] = []
        var failure: Error?
        func attempt(_ work: () async throws -> URL) async {
            do { made.append(try await work()) } catch { failure = error }
        }
        switch action {
        case .combine:
            await attempt { try await Task.detached { try PDFTools.combine(urls) }.value }
        case .compress:
            for url in urls { await attempt { try await Task.detached { try PDFTools.compress(url) }.value } }
        case .rotate:
            for url in urls { await attempt { try await Task.detached { try PDFTools.rotate(url) }.value } }
        case .convert(let format):
            for url in urls { await attempt { try await convert(url, to: format) } }
        }
        return (made, failure)
    }
}
