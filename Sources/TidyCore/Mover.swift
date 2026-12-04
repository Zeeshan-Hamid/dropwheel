import Foundation

public extension URL {
    /// This URL, or "name (n).ext" if something is already there.
    var unused: URL {
        let fm = FileManager.default
        let folder = deletingLastPathComponent()
        let stem = deletingPathExtension().lastPathComponent
        var candidate = self
        var n = 1
        // attributesOfItem also sees broken symlinks, which fileExists does not.
        while (try? fm.attributesOfItem(atPath: candidate.path)) != nil {
            let name = "\(stem) (\(n))"
            candidate = folder.appendingPathComponent(pathExtension.isEmpty ? name : "\(name).\(pathExtension)")
            n += 1
        }
        return candidate
    }
}

/// How a Finder window looked before Tidy re-sorted it.
public struct ViewState: Codable, Sendable, Equatable {
    public var view, arrangement, column: Int
    public var positions: [String: [Int]]
    public init(view: Int, arrangement: Int, column: Int, positions: [String: [Int]]) {
        (self.view, self.arrangement, self.column, self.positions) = (view, arrangement, column, positions)
    }
}

public enum UndoError: LocalizedError, Equatable, Sendable {
    case finderSortRequiresApp

    public var errorDescription: String? {
        switch self {
        case .finderSortRequiresApp:
            "This undo includes a Finder sort-in-place action.\nPlease undo this operation from the Tidy app."
        }
    }
}

/// Every run is remembered per folder until it is undone, and every action is also appended to history.log.
public struct Mover: Sendable {
    struct Batch: Codable {
        var folder: String?
        var date: Date?
        var moves: [[String]] = []  // [from, to]
        var createdFolders: [String] = []
        var view: ViewState?

        // Runs saved by the first version have no folder; their first move tells it.
        var home: String { folder ?? moves.first.map { ($0[0] as NSString).deletingLastPathComponent } ?? "" }
    }

    public struct Result: Sendable {
        public var moved = 0
        public var failed: [String] = []
        public var runs = 0
    }

    let journal: URL
    public var log: URL { journal.deletingLastPathComponent().appendingPathComponent("history.log") }

    public init(journal: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Tidy/journal.json")) {
        self.journal = journal
    }

    /// Throws on a damaged journal, so it is never silently replaced by an empty one.
    func load() throws -> [Batch] {
        guard FileManager.default.fileExists(atPath: journal.path) else { return [] }
        return try JSONDecoder().decode([Batch].self, from: Data(contentsOf: journal))
    }

    func save(_ batches: [Batch]) throws {
        try FileManager.default.createDirectory(at: journal.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(batches).write(to: journal, options: .atomic)
    }

    func note(_ line: String) {
        let entry = Data("\(Date().ISO8601Format())  \(line)\n".utf8)
        if let handle = try? FileHandle(forWritingTo: log) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: entry)
        } else {
            try? entry.write(to: log)
        }
    }

    static func key(_ folder: URL) -> String { folder.standardizedFileURL.resolvingSymlinksInPath().path }

    /// Runs still undoable in this folder, and when the latest one happened.
    public func history(of folder: URL) -> (runs: Int, last: Date?) {
        let key = Self.key(folder)
        let mine = ((try? load()) ?? []).filter { Self.key(URL(fileURLWithPath: $0.home)) == key }
        return (mine.count, mine.last?.date)
    }

    @discardableResult
    public func apply(_ plan: [PlannedMove]) throws -> Result {
        var history = try load()
        try save(history)  // fail before moving anything if the journal can't be written
        var result = Result()
        let byFolder = Dictionary(grouping: plan) { $0.source.deletingLastPathComponent().path }

        for (path, moves) in byFolder.sorted(by: { $0.key < $1.key }) {
            let fm = FileManager.default
            var batch = Batch(folder: path, date: Date())
            for move in moves {
                let folder = move.destination.deletingLastPathComponent()
                do {
                    if !fm.fileExists(atPath: folder.path) {
                        try fm.createDirectory(at: folder, withIntermediateDirectories: false)
                        batch.createdFolders.append(folder.path)
                    }
                    let target = move.destination.unused
                    try fm.moveItem(at: move.source, to: target)
                    batch.moves.append([move.source.path, target.path])
                    result.moved += 1
                    note("moved     \(move.source.path) -> \(target.path)")
                    try save(history + [batch])  // after every move, so a crash stays undoable
                } catch {
                    result.failed.append(move.source.lastPathComponent)
                    note("failed    \(move.source.path): \(error.localizedDescription)")
                }
            }
            if batch.moves.isEmpty { removeIfEmpty(batch.createdFolders) }
            else { history.append(batch); result.runs += 1 }
        }
        return result
    }

    /// Remembers a re-sort so it can be reversed. Call before changing the view.
    public func record(_ view: ViewState, of folder: URL) throws {
        try save(try load() + [Batch(folder: folder.path, date: Date(), view: view)])
        note("sorted    \(folder.path) (view arranged by kind)")
    }

    /// Reverses the latest run in this folder, or with `all`, every run back to the original shape.
    /// If selected history includes a view change, a restoration callback is required.
    @discardableResult
    public func undo(in folder: URL, all: Bool = false,
                     restoreView: ((ViewState) throws -> Void)? = nil) throws -> Result {
        let fm = FileManager.default
        var history = try load()
        var result = Result()
        let key = Self.key(folder)
        var mine = history.indices.filter { Self.key(URL(fileURLWithPath: history[$0].home)) == key }
        if !all { mine = Array(mine.suffix(1)) }

        if restoreView == nil, mine.contains(where: { history[$0].view != nil }) {
            throw UndoError.finderSortRequiresApp
        }

        for index in mine.reversed() {  // newest first; indices below stay valid after removal
            var batch = history[index]
            var stuck: [[String]] = []
            for pair in batch.moves.reversed() {
                let original = URL(fileURLWithPath: pair[0])
                do {
                    let target = original.unused
                    try fm.moveItem(at: URL(fileURLWithPath: pair[1]), to: target)
                    result.moved += 1
                    note("restored  \(pair[1]) -> \(target.path)")
                } catch {
                    result.failed.append(original.lastPathComponent)
                    stuck.insert(pair, at: 0)
                    note("failed    restore of \(pair[0]): \(error.localizedDescription)")
                }
            }
            if let view = batch.view {
                try restoreView?(view)
                note("unsorted  \(batch.home)")
            }
            removeIfEmpty(batch.createdFolders)
            // Keep what could not be restored, unless the file is simply gone.
            batch.moves = stuck.filter { fm.fileExists(atPath: $0[1]) }
            if batch.moves.isEmpty { history.remove(at: index) } else { history[index] = batch }
            result.runs += 1
            try save(history)
        }
        return result
    }

    func removeIfEmpty(_ folders: [String]) {
        for path in folders.reversed() {
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: path),
                  names.allSatisfy({ $0 == ".DS_Store" }) else { continue }
            try? FileManager.default.removeItem(atPath: path)
        }
    }
}
