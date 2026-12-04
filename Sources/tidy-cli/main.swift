import Foundation
import TidyCore

@main
enum TidyCommand {
    static func main() {
        exit(run(Array(CommandLine.arguments.dropFirst())))
    }

    static func run(_ arguments: [String]) -> Int32 {
        guard let command = arguments.first else {
            return usage()
        }

        switch command {
        case "plan":
            guard arguments.count == 2 else { return usage() }
            return plan(URL(fileURLWithPath: arguments[1]).standardizedFileURL)
        case "apply":
            guard arguments.count == 2 || (arguments.count == 3 && arguments[2] == "--yes") else {
                return usage()
            }
            return apply(
                URL(fileURLWithPath: arguments[1]).standardizedFileURL,
                confirmed: arguments.count == 3
            )
        case "undo":
            let all: Bool
            if arguments.count == 2 {
                all = false
            } else if arguments.count == 3, arguments[2] == "--all" {
                all = true
            } else {
                return usage()
            }
            return undo(URL(fileURLWithPath: arguments[1]).standardizedFileURL, all: all)
        default:
            return usage()
        }
    }

    private static func plan(_ folder: URL) -> Int32 {
        do {
            let moves = try Planner.plan(folder)
            printMoves(moves)
            return 0
        } catch {
            return report(error)
        }
    }

    private static func apply(_ folder: URL, confirmed: Bool) -> Int32 {
        do {
            let moves = try Planner.plan(folder)
            printMoves(moves)
            guard !moves.isEmpty else { return 0 }

            if !confirmed {
                print("\nApply these changes? [y/N] ", terminator: "")
                guard readLine()?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "y" else {
                    print("\nCancelled; no files were moved.")
                    return 0
                }
            }

            let result = try Mover().apply(moves)
            print("Moved \(result.moved) item\(result.moved == 1 ? "" : "s") across \(result.runs) run\(result.runs == 1 ? "" : "s").")
            for name in result.failed {
                fputs("Could not move \(name).\n", stderr)
            }
            return result.failed.isEmpty ? 0 : 1
        } catch {
            return report(error)
        }
    }

    private static func undo(_ folder: URL, all: Bool) -> Int32 {
        do {
            let result = try Mover().undo(in: folder, all: all)
            if result.runs == 0 {
                print("Nothing to undo.")
            } else {
                print("Restored \(result.moved) item\(result.moved == 1 ? "" : "s") across \(result.runs) run\(result.runs == 1 ? "" : "s").")
                for name in result.failed {
                    fputs("Could not restore \(name).\n", stderr)
                }
            }
            return result.failed.isEmpty ? 0 : 1
        } catch {
            return report(error)
        }
    }

    private static func printMoves(_ moves: [PlannedMove]) {
        guard !moves.isEmpty else {
            print("No moves planned.")
            return
        }

        print("Planned moves:\n")
        for move in moves {
            let source = move.source.lastPathComponent
            let target = move.destination.unused
            let destination = "\(move.category.rawValue)/\(target.lastPathComponent)"
            print("\(source.padding(toLength: max(16, source.count + 1), withPad: " ", startingAt: 0))→ \(destination)")
        }
        print("\n\(moves.count) item\(moves.count == 1 ? "" : "s") will be moved.")
    }

    private static func report(_ error: any Error) -> Int32 {
        let message = (error as? Refusal)?.reason ?? error.localizedDescription
        fputs("tidy: \(message)\n", stderr)
        return 1
    }

    private static func usage() -> Int32 {
        fputs("""
        Usage:
          tidy plan <folder>
          tidy apply <folder> [--yes]
          tidy undo <folder> [--all]

        """, stderr)
        return 2
    }
}
