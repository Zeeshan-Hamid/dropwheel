# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Dropwheel: a macOS 26 menu-bar app (built as `Tidy.app`, bundle id `com.local.tidy`, `LSUIElement`) that shows a radial "drop wheel" when you drag files, converting them to other formats, and organizes folders into category buckets with per-folder undo. Swift 6.2 toolchain, but `swiftLanguageModes: [.v5]`. No third-party Swift dependencies.

## Commands

```sh
swift build                                  # debug build
swift test                                   # all tests (swift-testing, not XCTest)
swift test --filter planApplyUndoRoundTrip   # one test by function name
swift test --filter Rendering                # one suite
./build.sh                                   # release build → ~/Applications/Tidy.app (ad-hoc signed)
DEST=/some/dir SWIFT_FLAGS=--disable-sandbox ./build.sh   # how packaging/dropwheel.rb (Homebrew) calls it
```

Try the UI without dragging: `Tidy.app/Contents/MacOS/Tidy --folder <path>` opens the organizer popover on a folder; `--wheel <file>…` shows the wheel for one or several files (see `preview()` in `Sources/Tidy/App.swift`).

If Finder automation breaks after a rebuild: `tccutil reset AppleEvents com.local.tidy`.

Real mouse dragging and the ⌥⌘O hotkey are not covered by tests; only `TidyCore` is tested.

## Architecture

Two targets: `TidyCore` (library, all logic, tested) and `Tidy` (AppKit/SwiftUI shell, untested).

**TidyCore**
- `Converter` — `targets(for:)` maps an extension's `Kind` to offered `Format`s (never its own format; a batch gets the intersection). `convert` always writes a *new* file next to the source via `URL.unused` (`name (1).ext`), deletes the partial output on failure, and never touches the source. Images via ImageIO, PDFs via PDFKit + `PDFText`, documents via `NSAttributedString`, media via AVFoundation.
- `Renderer` — Markdown/Mermaid → PDF in an offscreen `WKWebView` using the vendored `Web/marked.js` and `Web/mermaid.min.js`. Input is treated as untrusted: a strict CSP blocks the document's own scripts and network loads; images are inlined as data URIs only from the document's own folder. Resources are found in `Tidy.app/Contents/Resources/Tidy_TidyCore.bundle` first, falling back to `Bundle.module` (`build.sh` copies the bundle there).
- `Planner` — `plan(folder)` / `planDrop(urls)` produce `[PlannedMove]` into `Bucket` folders. `refusal(for:)` throws `Refusal` for the home folder itself, system/Library folders, volumes, packages, and code projects (`projectMarker`: `.git`, `package.json`, `Package.swift`, …); a loose project folder moves whole into `Projects`. Duplicates = byte-identical with same extension, go to `_Duplicates`, never deleted; evicted iCloud files are skipped so nothing triggers a download.
- `Mover` — applies plans and keeps the undo journal at `~/Library/Application Support/Tidy/journal.json` plus `history.log`. Runs are `Batch`es keyed per folder; undo reverses the last batch or all (`all:`), including Finder view re-sorts (`ViewState`). A damaged journal throws rather than being replaced; undo never overwrites.
- `DropAction` — a wheel slice: `.convert(Format)`, `.combine` or `.compress`. `Converter.actions(for:)` lists what a drop offers; `Converter.perform` runs one.
- `OCR` — Vision `RecognizeTextRequest` on each rendered page. `Converter.pdf` uses it for TXT/MD/DOCX only when the PDF has no text layer at all; output is plain text.
- `PDFTools` — combine (PDFs/images → one PDF, natural name order) and compress (PDFKit re-save, discarded if not smaller). Same never-modify, new-file (`URL.unused`), delete-partial-output rules as `Converter`.
- `Wheel` — pure hit-testing geometry (slice 0 at 12 o'clock, clockwise; hub = center).

**Tidy (app)**
- `App.swift` (`AppDelegate`, custom `main`) — status item, popover hosting `PopoverView`, ⌥⌘O Carbon hotkey, `IconDropView` on the menu-bar button (drop = organize).
- `DropController` — a global `.leftMouseDragged` monitor watches the drag pasteboard's `changeCount`; when files appear it shows a non-activating `NSPanel` at the top-right of the screen (deliberately not bottom-right, to avoid hot corners) hosting `WheelView`. Drop on a slice → `Converter.perform`, on the center → `Planner.planDrop` + `Mover`.
- `AppModel` — popover state machine (`Phase`), scans on a detached task, `skipped` files the user unticked (only `chosen` is applied; cleared on rescan), "sort in place" mode that only changes Finder's view (state recorded in the journal *before* sorting so it's reversible).
- `FinderBridge` — AppleScript to Finder: front window folder, read/restore view state, sort by kind with `clean up … by kind`. Open windows ignore scripted arrangement and sort-column changes (macOS 26) but redraw when icons move, so sorting and restoring move icons.

## Conventions

- Safety invariants are the product: originals are never modified by conversion, nothing is deleted or overwritten by organizing, and anything moved must be journaled so it can be undone. Keep these when changing `Converter`, `Planner` or `Mover`, and keep the matching tests in `Tests/TidyCoreTests/` passing.
- When adding a format, update `Converter.kind`/`targets`, the `targetTable` test, and the loadout table in `README.md`.
- When adding a PDF tool, update `DropAction`, `Converter.actions`, the actions table test, `ItemArt`, and the README "PDF TOOLS" table.
- Bumping vendored JS: update `Sources/TidyCore/Web/` and the versions in `THIRD_PARTY.md`.
