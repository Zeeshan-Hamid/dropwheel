import Foundation
import TidyCore

public enum TidyCLI {
    public static func run(
        _ arguments: [String],
        mover: Mover = Mover(),
        output: (String) -> Void = { print($0) },
        error emitError: (String) -> Void = {
            FileHandle.standardError.write(Data("\($0)\n".utf8))
        }
    ) -> Int32 {
        guard let command = arguments.first else {
            emitError(usage)
            return 2
        }

        switch command {
        case "plan", "apply":
            guard arguments.count == 2 else {
                emitError(usage)
                return 2
            }

            let folder = URL(fileURLWithPath: arguments[1]).standardizedFileURL
            do {
                let plan = try Planner.plan(folder)
                if command == "plan" {
                    if plan.isEmpty {
                        output("No moves planned.")
                    } else {
                        output("\(plan.count) move\(plan.count == 1 ? "" : "s") planned:")
                        for move in plan {
                            output("\(move.source.path) -> \(move.destination.unused.path)")
                        }
                    }
                    return 0
                }

                guard !plan.isEmpty else {
                    output("Nothing to apply.")
                    return 0
                }
                let result = try mover.apply(plan)
                report(result, verb: "Moved", output: output, emitError: emitError)
                return result.failed.isEmpty ? 0 : 1
            } catch {
                reportError(error, emitError: emitError)
                return 1
            }

        case "undo":
            let all: Bool
            if arguments.count == 2 {
                all = false
            } else if arguments.count == 3, arguments[2] == "--all" {
                all = true
            } else {
                emitError(usage)
                return 2
            }

            let folder = URL(fileURLWithPath: arguments[1]).standardizedFileURL
            do {
                let result = try mover.undo(in: folder, all: all) { _ in
                    throw FinderViewRestoreUnavailable()
                }
                if result.runs == 0 {
                    output("Nothing to undo.")
                } else {
                    report(result, verb: "Restored", output: output, emitError: emitError)
                }
                return result.failed.isEmpty ? 0 : 1
            } catch {
                reportError(error, emitError: emitError)
                return 1
            }

        default:
            emitError(usage)
            return 2
        }
    }

    private static let usage = """
    Usage:
      tidy plan <folder>
      tidy apply <folder>
      tidy undo <folder> [--all]
    """

    private static func report(
        _ result: Mover.Result,
        verb: String,
        output: (String) -> Void,
        emitError: (String) -> Void
    ) {
        output("\(verb) \(result.moved) item\(result.moved == 1 ? "" : "s") across \(result.runs) run\(result.runs == 1 ? "" : "s").")
        for name in result.failed {
            emitError("Could not process \(name).")
        }
    }

    private static func reportError(_ underlying: any Error, emitError: (String) -> Void) {
        if let refusal = underlying as? Refusal {
            emitError("tidy: \(refusal.reason)")
            return
        }
        emitError("tidy: \(underlying.localizedDescription)")
    }
}

private struct FinderViewRestoreUnavailable: LocalizedError {
    var errorDescription: String? {
        "This history includes a Finder view change; undo it in the Tidy app."
    }
}
