import SwiftUI
import TidyCore

@MainActor @Observable
final class AppModel {
    enum Phase: Equatable { case scanning, ready, refused(String), done(String) }

    var folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
    var hint: String?
    var phase = Phase.scanning
    var plan: [PlannedMove] = []
    /// Files the user unticked; they stay where they are. Cleared with every new plan.
    var skipped: Set<URL> = []
    var chosen: [PlannedMove] { plan.filter { !skipped.contains($0.source) } }
    var runs = 0
    var lastRun: Date?
    var inPlace = UserDefaults.standard.bool(forKey: "sortInPlace") {
        didSet { UserDefaults.standard.set(inPlace, forKey: "sortInPlace"); rescan() }
    }

    let mover = Mover()
    private var scan: Task<Void, Never>?

    func refresh(folder: URL? = nil) {
        if let folder { (self.folder, hint) = (folder, nil) }
        else { (self.folder, hint) = FinderBridge.frontFolder() }
        rescan()
    }

    func rescan(then result: String? = nil) {
        scan?.cancel()
        reloadHistory()
        plan = []
        skipped = []
        phase = result.map(Phase.done) ?? .scanning
        if result != nil { return }
        // Sorting in place changes no files, so it needs no plan and is safe anywhere.
        if inPlace { phase = .ready; return }
        let target = folder
        scan = Task {
            let outcome = await Task.detached { Result { try Planner.plan(target) } }.value
            if Task.isCancelled { return }
            switch outcome {
            case .success(let moves): plan = moves; phase = .ready
            case .failure(let refusal as Refusal): phase = .refused(refusal.reason)
            case .failure: phase = .refused("Can't read this folder. Check Privacy › Files and Folders.")
            }
        }
    }

    func include(_ moves: [PlannedMove], _ on: Bool) {
        let sources = moves.map(\.source)
        if on { skipped.subtract(sources) } else { skipped.formUnion(sources) }
    }

    func reloadHistory() { (runs, lastRun) = mover.history(of: folder) }

    func organize() {
        if inPlace { return sort() }
        let moves = chosen
        guard phase == .ready, !moves.isEmpty else { return }
        let left = plan.count - moves.count
        do {
            let result = try mover.apply(moves)
            rescan(then: summary("Moved", result) + (left > 0 ? ", left \(left) unticked" : ""))
        } catch {
            phase = .refused("Couldn't read or save the history, so nothing was moved.")
        }
    }

    private func sort() {
        do {
            let before = try FinderBridge.viewState(of: folder)
            try mover.record(before, of: folder)  // saved first, so it can always be reversed
            try FinderBridge.sortByKind(folder)
            rescan(then: "Sorted by kind, then name")
        } catch {
            rescan(then: "Finder didn't accept the sort. Check Privacy, Automation.")
        }
    }

    /// `all` brings the folder back to how it was before Tidy ever touched it.
    func undo(all: Bool = false) {
        let target = folder
        do {
            let result = try mover.undo(in: target, all: all) { try FinderBridge.restore($0, of: target) }
            rescan(then: result.moved == 0 && result.failed.isEmpty ? "Restored the previous view" : summary("Restored", result))
        } catch {
            rescan(then: "Couldn't restore. The history is kept, so try again.")
        }
    }

    func showLog() { NSWorkspace.shared.open(mover.log) }

    private func summary(_ verb: String, _ result: Mover.Result) -> String {
        var text = "\(verb) \(result.moved) item\(result.moved == 1 ? "" : "s")"
        if !result.failed.isEmpty { text += ", \(result.failed.count) skipped (\(result.failed.prefix(2).joined(separator: ", ")))" }
        return text
    }
}
