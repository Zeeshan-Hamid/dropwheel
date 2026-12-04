import Foundation
import Testing
import TidyCLI
import TidyCore

private let fileManager = FileManager.default

private func temporaryWorkspace() throws -> (base: URL, folder: URL, mover: Mover) {
    let base = fileManager.temporaryDirectory
        .appendingPathComponent("tidy-cli-\(UUID().uuidString)", isDirectory: true)
    let folder = base.appendingPathComponent("folder", isDirectory: true)
    let state = base.appendingPathComponent("state", isDirectory: true)
    try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
    try fileManager.createDirectory(at: state, withIntermediateDirectories: true)
    return (base, folder, Mover(journal: state.appendingPathComponent("journal.json")))
}

private func write(_ content: String, to url: URL) throws {
    try content.write(to: url, atomically: true, encoding: .utf8)
}

@Test func planPrintsMovesWithoutChangingFiles() throws {
    let workspace = try temporaryWorkspace()
    defer { try? fileManager.removeItem(at: workspace.base) }
    let photo = workspace.folder.appendingPathComponent("photo.png")
    let existingPhoto = workspace.folder.appendingPathComponent("Images/photo.png")
    try fileManager.createDirectory(at: existingPhoto.deletingLastPathComponent(), withIntermediateDirectories: true)
    try write("photo", to: photo)
    try write("existing", to: existingPhoto)
    var output: [String] = []
    var errors: [String] = []

    let status = TidyCLI.run(
        ["plan", workspace.folder.path],
        mover: workspace.mover,
        output: { output.append($0) },
        error: { errors.append($0) }
    )

    #expect(status == 0)
    #expect(output.first(where: { $0.contains("photo.png ->") })?.hasSuffix("Images/photo (1).png") == true)
    #expect(fileManager.fileExists(atPath: photo.path))
    #expect(try String(contentsOf: existingPhoto, encoding: .utf8) == "existing")
    #expect(errors.isEmpty)
    #expect(workspace.mover.history(of: workspace.folder).runs == 0)
}

@Test func applyAndUndoUseTheMoverJournal() throws {
    let workspace = try temporaryWorkspace()
    defer { try? fileManager.removeItem(at: workspace.base) }
    let photo = workspace.folder.appendingPathComponent("photo.png")
    let filedPhoto = workspace.folder.appendingPathComponent("Images/photo.png")
    try write("photo", to: photo)
    var errors: [String] = []

    let applyStatus = TidyCLI.run(
        ["apply", workspace.folder.path],
        mover: workspace.mover,
        output: { _ in },
        error: { errors.append($0) }
    )
    #expect(applyStatus == 0)
    #expect(fileManager.fileExists(atPath: filedPhoto.path))
    #expect(workspace.mover.history(of: workspace.folder).runs == 1)

    let undoStatus = TidyCLI.run(
        ["undo", workspace.folder.path],
        mover: workspace.mover,
        output: { _ in },
        error: { errors.append($0) }
    )
    #expect(undoStatus == 0)
    #expect(fileManager.fileExists(atPath: photo.path))
    #expect(workspace.mover.history(of: workspace.folder).runs == 0)
    #expect(errors.isEmpty)
}

@Test func undoDefaultsToLatestRunAndAllRestoresEveryRun() throws {
    let workspace = try temporaryWorkspace()
    defer { try? fileManager.removeItem(at: workspace.base) }
    let first = workspace.folder.appendingPathComponent("first.png")
    try write("first", to: first)
    #expect(TidyCLI.run(["apply", workspace.folder.path], mover: workspace.mover, output: { _ in }, error: { _ in }) == 0)

    let second = workspace.folder.appendingPathComponent("second.pdf")
    try write("second", to: second)
    #expect(TidyCLI.run(["apply", workspace.folder.path], mover: workspace.mover, output: { _ in }, error: { _ in }) == 0)

    #expect(TidyCLI.run(["undo", workspace.folder.path], mover: workspace.mover, output: { _ in }, error: { _ in }) == 0)
    #expect(fileManager.fileExists(atPath: first.deletingLastPathComponent().appendingPathComponent("Images/first.png").path))
    #expect(fileManager.fileExists(atPath: second.path))
    #expect(workspace.mover.history(of: workspace.folder).runs == 1)

    #expect(TidyCLI.run(["undo", workspace.folder.path, "--all"], mover: workspace.mover, output: { _ in }, error: { _ in }) == 0)
    #expect(fileManager.fileExists(atPath: first.path))
    #expect(workspace.mover.history(of: workspace.folder).runs == 0)
}

@Test func cliDoesNotDiscardFinderViewHistoryItCannotRestore() throws {
    let workspace = try temporaryWorkspace()
    defer { try? fileManager.removeItem(at: workspace.base) }
    let view = ViewState(view: 2, arrangement: 0, column: 1, positions: [:])
    try workspace.mover.record(view, of: workspace.folder)
    var errors: [String] = []

    let status = TidyCLI.run(
        ["undo", workspace.folder.path],
        mover: workspace.mover,
        output: { _ in },
        error: { errors.append($0) }
    )

    #expect(status == 1)
    #expect(errors.first?.contains("Finder view change") == true)
    #expect(workspace.mover.history(of: workspace.folder).runs == 1)
}

@Test func invalidArgumentsReturnUsageError() throws {
    var errors: [String] = []

    let status = TidyCLI.run(
        ["undo", "/tmp", "--unexpected"],
        output: { _ in },
        error: { errors.append($0) }
    )

    #expect(status == 2)
    #expect(errors.first?.contains("tidy undo <folder> [--all]") == true)
}

@Test func planningShowsTheReasonForProtectedFolderRefusals() {
    var errors: [String] = []

    let status = TidyCLI.run(
        ["plan", "/"],
        output: { _ in },
        error: { errors.append($0) }
    )

    #expect(status == 1)
    #expect(errors == ["tidy: Too big to touch. Open a folder inside it."])
}
