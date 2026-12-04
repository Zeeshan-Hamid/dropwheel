import Foundation
import Testing
@testable import TidyCore

let fm = FileManager.default

func tempDir() throws -> URL {
    let url = fm.temporaryDirectory.appendingPathComponent("tidy-\(UUID().uuidString)").resolvingSymlinksInPath()
    try fm.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

func write(_ root: URL, _ path: String, _ content: String) throws {
    let url = root.appendingPathComponent(path)
    try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try content.write(to: url, atomically: true, encoding: .utf8)
}

func tree(_ root: URL) -> [String: String] {
    var result: [String: String] = [:]
    for path in (try? fm.subpathsOfDirectory(atPath: root.path)) ?? [] {
        result[path] = (try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)) ?? "<dir>"
    }
    return result
}

func categories(_ plan: [PlannedMove]) -> [String: Bucket] {
    Dictionary(uniqueKeysWithValues: plan.map { ($0.source.lastPathComponent, $0.category) })
}

@Test func planApplyUndoRoundTrip() throws {
    let root = try tempDir(), state = try tempDir()
    defer { try? fm.removeItem(at: root); try? fm.removeItem(at: state) }
    for (path, content) in [
        ("photo.png", "p"), ("paper.pdf", "pdf"), ("bundle.zip", "zz"), ("app/package.json", "{}"),
        ("app/index.js", "x"), ("holiday/note.txt", "keep"), ("a.txt", "same"), ("a copy.txt", "same"),
        ("b.txt", "one!"), ("b 2.txt", "two!"), (".hidden", "h"), ("movie.crdownload", "half"),
        ("Deck.key/data", "k"), ("Images/photo.png", "older"),
    ] { try write(root, path, content) }
    let before = tree(root)

    let plan = try Planner.plan(root)
    let expected: [String: Bucket] = [
        "photo.png": .images, "paper.pdf": .docs, "bundle.zip": .archives, "app": .projects,
        "a.txt": .docs, "a copy.txt": .duplicates, "b.txt": .docs, "b 2.txt": .docs, "Deck.key": .docs,
    ]
    #expect(categories(plan) == expected)

    let mover = Mover(journal: state.appendingPathComponent("j.json"))
    let result = try mover.apply(plan)
    #expect(result.moved == 9 && result.failed.isEmpty)
    #expect(tree(root)["Images/photo.png"] == "older")        // never overwritten
    #expect(tree(root)["Images/photo (1).png"] == "p")
    #expect(tree(root)["Projects/app/index.js"] == "x")       // project insides untouched
    #expect(try Planner.plan(root).isEmpty)                   // second run is a no-op

    try mover.undo(in: root)
    #expect(tree(root) == before)
    #expect(mover.history(of: root).runs == 0)
}

@Test func undoNeverOverwritesAndStacks() throws {
    let root = try tempDir(), state = try tempDir()
    defer { try? fm.removeItem(at: root); try? fm.removeItem(at: state) }
    let mover = Mover(journal: state.appendingPathComponent("j.json"))
    try write(root, "one.png", "1")
    try mover.apply(try Planner.plan(root))
    try write(root, "two.pdf", "2")
    try mover.apply(try Planner.plan(root))
    try write(root, "two.pdf", "newer")

    try mover.undo(in: root)
    #expect(tree(root)["two.pdf"] == "newer")
    #expect(tree(root)["two (1).pdf"] == "2")
    try mover.undo(in: root)
    #expect(tree(root)["one.png"] == "1")
}

@Test func historyIsPerFolderAndPermanent() throws {
    let a = try tempDir(), b = try tempDir(), state = try tempDir()
    defer { for url in [a, b, state] { try? fm.removeItem(at: url) } }
    let mover = Mover(journal: state.appendingPathComponent("j.json"))
    try write(a, "first.png", "1")
    let original = tree(a)
    try mover.apply(try Planner.plan(a))
    for i in 0..<25 {  // many later runs elsewhere must not push folder a out
        try write(b, "f\(i).png", "x")
        try mover.apply(try Planner.plan(b))
    }
    let view = ViewState(view: 2, arrangement: 0, column: 1, positions: [:])
    try mover.record(view, of: a)
    #expect(mover.history(of: a).runs == 2 && mover.history(of: b).runs == 25)

    // a view that can't be restored stays in the history
    struct Nope: Error {}
    #expect(throws: Nope.self) { try mover.undo(in: a) { _ in throw Nope() } }
    #expect(mover.history(of: a).runs == 2)

    var restored: [ViewState] = []
    let result = try mover.undo(in: a, all: true) { restored.append($0) }
    #expect(result.runs == 2 && restored == [view])
    var after = tree(a); after[".DS_Store"] = nil
    #expect(after == original)
    #expect(mover.history(of: b).runs == 25)
    let log = try String(contentsOf: mover.log, encoding: .utf8)
    #expect(log.contains("moved") && log.contains("restored") && log.contains("sorted") && log.contains("unsorted"))
}

@Test func undoAllPreflightsFinderSortBeforeRestoringAnyBatch() throws {
    let root = try tempDir(), state = try tempDir()
    defer { try? fm.removeItem(at: root); try? fm.removeItem(at: state) }
    let mover = Mover(journal: state.appendingPathComponent("j.json"))
    let view = ViewState(view: 2, arrangement: 0, column: 1, positions: [:])
    try mover.record(view, of: root)
    try write(root, "first.png", "first")
    try mover.apply(try Planner.plan(root))
    let before = tree(root)

    #expect(throws: UndoError.finderSortRequiresApp) {
        try mover.undo(in: root, all: true)
    }
    #expect(tree(root) == before)
    #expect(mover.history(of: root).runs == 2)
}

@Test func damagedJournalIsNeverOverwritten() throws {
    let root = try tempDir()
    defer { try? fm.removeItem(at: root) }
    try write(root, "j.json", "not json")
    try write(root, "work/a.png", "a")
    let mover = Mover(journal: root.appendingPathComponent("j.json"))
    #expect(throws: (any Error).self) { try mover.apply(try Planner.plan(root.appendingPathComponent("work"))) }
    #expect(tree(root)["work/a.png"] == "a" && tree(root)["j.json"] == "not json")
}

@Test func refusesProjectsAndProtectedFolders() throws {
    let root = try tempDir()
    defer { try? fm.removeItem(at: root) }
    try write(root, "repo/.git/HEAD", "ref")
    try write(root, "repo/src/deep/a.txt", "a")
    try write(root, "home/package.json", "{}")
    try write(root, "home/Downloads/a.png", "a")
    #expect(throws: Refusal.self) { try Planner.plan(root.appendingPathComponent("repo")) }
    #expect(throws: Refusal.self) { try Planner.plan(root.appendingPathComponent("repo/src/deep")) }
    let home = root.appendingPathComponent("home")
    #expect(Planner.refusal(for: home, home: home) != nil)
    #expect(Planner.refusal(for: home.appendingPathComponent("Library/x"), home: home) != nil)
    #expect(Planner.refusal(for: URL(fileURLWithPath: "/")) != nil)
    #expect(Planner.refusal(for: URL(fileURLWithPath: "/Applications")) != nil)
    // a stray package.json in home must not block everything under it
    #expect(Planner.refusal(for: home.appendingPathComponent("Downloads"), home: home) == nil)
}

@Test func wheelGeometry() {
    func hit(_ x: CGFloat, _ y: CGFloat, _ n: Int = 4) -> WheelHit { Wheel.hit(dx: x, dy: y, slices: n) }
    #expect(hit(0, 0) == .center)
    #expect(hit(0, 100) == .slice(0))
    #expect(hit(-5, 100) == .slice(0))
    #expect(hit(100, 0) == .slice(1))
    #expect(hit(0, -100) == .slice(2))
    #expect(hit(-100, 0) == .slice(3))
    #expect(hit(0, 200) == .outside)
    #expect(hit(0, 100, 0) == .outside)
}

@Test func droppedFiles() throws {
    let root = try tempDir()
    defer { try? fm.removeItem(at: root) }
    for path in ["a.png", "Images/b.png", "plain/x", "repo/.git/HEAD", "repo/c.png"] { try write(root, path, path) }
    func drop(_ path: String) throws -> [Bucket] {
        try Planner.planDrop([root.appendingPathComponent(path)]).map(\.category)
    }
    #expect(try drop("a.png") == [.images])
    #expect(try drop("Images/b.png") == [])   // already filed, no Images/Images
    #expect(try drop("Images") == [])
    #expect(try drop("plain") == [])
    #expect(throws: Refusal.self) { try drop("repo/c.png") }
}

/// Unticked files in the organizer: only the chosen part of a plan moves, the rest stays put,
/// a rescan offers the skipped files again, and undo restores the folder exactly.
@Test func partialPlanMovesOnlyChosen() throws {
    let root = try tempDir(), state = try tempDir()
    defer { try? fm.removeItem(at: root); try? fm.removeItem(at: state) }
    for (path, content) in [("photo.png", "p"), ("shot.png", "s"), ("paper.pdf", "d"), ("a.txt", "same"), ("a copy.txt", "same")] {
        try write(root, path, content)
    }
    let before = tree(root)
    let plan = try Planner.plan(root)
    let skipped: Set<String> = ["shot.png", "a.txt"]  // a duplicate's kept original may be skipped too
    let chosen = plan.filter { !skipped.contains($0.source.lastPathComponent) }
    #expect(chosen.count == plan.count - 2)

    let mover = Mover(journal: state.appendingPathComponent("j.json"))
    let result = try mover.apply(chosen)
    #expect(result.moved == chosen.count && result.failed.isEmpty)
    let after = tree(root)
    #expect(after["shot.png"] == "s" && after["a.txt"] == "same")          // skipped: untouched
    #expect(after["Images/photo.png"] == "p" && after["Docs/paper.pdf"] == "d")
    #expect(after["_Duplicates/a copy.txt"] == "same")                      // nothing deleted
    #expect(Set(try Planner.plan(root).map(\.source.lastPathComponent)) == skipped)

    try mover.undo(in: root)
    #expect(tree(root) == before)
}
