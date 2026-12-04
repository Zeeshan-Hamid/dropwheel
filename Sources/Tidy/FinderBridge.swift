import Foundation
import TidyCore

enum FinderBridge {
    /// The folder in Finder's front window, or Desktop with the reason why.
    @MainActor static func frontFolder() -> (url: URL, hint: String?) {
        let desktop = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
        var error: NSDictionary?
        let script = NSAppleScript(source: #"tell application "Finder" to get POSIX path of (target of front Finder window as alias)"#)
        if let path = script?.executeAndReturnError(&error).stringValue {
            return (URL(fileURLWithPath: path).standardizedFileURL, nil)
        }
        let denied = (error?[NSAppleScript.errorNumber] as? Int) == -1743
        return (desktop, denied ? "Allow Finder access: Settings › Privacy › Automation" : "No Finder folder open, showing Desktop")
    }

    // MARK: sorting without folders. Only Finder's view settings change; no file is renamed or moved.
    // Codes: view 1 icon, 2 list, 3 column, 4 gallery. arrangement 0 none ... 6 kind. column 1 name ... 5 kind.

    private static let arrangements = ["not arranged", "snap to grid", "arranged by name", "arranged by modification date",
                                       "arranged by creation date", "arranged by size", "arranged by kind", "arranged by label"]
    private static let columns = ["name column", "modification date column", "creation date column", "size column",
                                  "kind column", "label column", "version column", "comment column"]
    private static let views = ["icon view", "list view", "column view", "flow view"]

    /// Runs `body` with `f` bound to the folder and `w` to its Finder window, opening one if needed.
    @MainActor private static func inWindow(of folder: URL, _ body: String) throws -> NSAppleEventDescriptor {
        let path = folder.path.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let source = """
        tell application "Finder"
            set f to (POSIX file "\(path)") as alias
            set w to missing value
            -- the window in front wins when the folder is open more than once
            try
                if ((target of front Finder window) as alias) is f then set w to Finder window id (id of front Finder window)
            end try
            repeat with x in (get Finder windows)
                if w is not missing value then exit repeat
                try
                    if ((target of x) as alias) is f then
                        set w to Finder window id (id of x)
                        exit repeat
                    end if
                end try
            end repeat
            if w is missing value then set w to make new Finder window to f
            set index of w to 1
        \(body)
        end tell
        """
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else { throw ViewError() }
        let value = script.executeAndReturnError(&error)
        if let error {
            NSLog("Tidy: Finder script failed: %@", error)
            throw ViewError()
        }
        return value
    }

    struct ViewError: Error {}

    @MainActor static func viewState(of folder: URL) throws -> ViewState {
        func match(_ names: [String], _ property: String, _ variable: String, _ base: Int) -> String {
            names.enumerated().map { i, name in
                let value = property.contains("column") ? "column id \(name) of l" : name
                // Parentheses matter: "is not arranged" would parse as the "is not" operator.
                return "if \(property) is (\(value)) then set \(variable) to \(i + base)"
            }.joined(separator: "\n")
        }
        let body = """
        set v to 2
        set a to 0
        set c to 1
        \(match(views, "current view of w", "v", 1))
        set out to ""
        try
            set o to icon view options of w
            \(match(arrangements, "arrangement of o", "a", 0))
        end try
        try
            set l to list view options of w
            \(match(columns, "sort column of l", "c", 1))
        end try
        if v is 1 then
            repeat with i in (get items of f)
                try
                    set p to position of i
                    set out to out & (name of i) & "/" & (item 1 of p) & "/" & (item 2 of p) & linefeed
                end try
            end repeat
        end if
        return (v as text) & "/" & a & "/" & c & linefeed & out
        """
        let lines = try inWindow(of: folder, body).stringValue?.split(separator: "\n") ?? []
        let head = lines.first?.split(separator: "/").compactMap { Int($0) } ?? []
        guard head.count == 3 else { throw ViewError() }
        var positions: [String: [Int]] = [:]
        for line in lines.dropFirst() {  // "/" cannot occur in a file name here
            let parts = line.split(separator: "/")
            if parts.count == 3, let x = Int(parts[1]), let y = Int(parts[2]) { positions[String(parts[0])] = [x, y] }
        }
        return ViewState(view: head[0], arrangement: head[1], column: head[2], positions: positions)
    }

    /// Kind, then name, like right-click › Clean Up By › Kind. Other views switch to icons; undo switches back.
    @MainActor static func sortByKind(_ folder: URL) throws {
        // An open window ignores scripted arrangement and sort-column changes (macOS 26), so move the icons instead.
        _ = try inWindow(of: folder, """
        set current view of w to icon view
        set arrangement of icon view options of w to not arranged
        clean up w by kind
        """)
    }

    @MainActor static func restore(_ state: ViewState, of folder: URL) throws {
        var body = ""
        if columns.indices.contains(state.column - 1) {
            body += "set current view of w to list view\ntry\nset l to list view options of w\nset sort column of l to column id \(columns[state.column - 1]) of l\nend try\n"
        }
        if views.indices.contains(state.view - 1) { body += "set current view of w to \(views[state.view - 1])\n" }
        // Every icon goes back where it was shown: moving icons redraws an open window, changing the arrangement doesn't.
        if state.view == 1 {
            body += "try\nset arrangement of icon view options of w to not arranged\nend try\n"
            for (name, p) in state.positions where p.count == 2 {
                let safe = name.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
                body += "try\nset position of item \"\(safe)\" of f to {\(p[0]), \(p[1])}\nend try\n"
            }
        }
        // Last, so a folder that was kept arranged stays arranged for files added later.
        if arrangements.indices.contains(state.arrangement) {
            body += "try\nset arrangement of icon view options of w to \(arrangements[state.arrangement])\nend try\n"
        }
        _ = try inWindow(of: folder, body)
    }
}
