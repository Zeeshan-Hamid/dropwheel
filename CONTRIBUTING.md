# Contributing to Dropwheel

Thanks for helping. Small, focused pull requests are easiest to review.

## You need

An Apple Silicon Mac with **macOS 26** and **Xcode 26** (Swift 6.2). No other dependencies.

## Build and test

```sh
swift build                                  # debug build
swift test                                   # all tests (swift-testing)
swift test --filter planApplyUndoRoundTrip   # one test
./build.sh && open ~/Applications/Tidy.app   # release app
```

Try the UI without dragging:

```sh
~/Applications/Tidy.app/Contents/MacOS/Tidy --folder ~/Downloads   # organizer
~/Applications/Tidy.app/Contents/MacOS/Tidy --wheel a.png b.pdf    # wheel
```

If Finder automation breaks after a rebuild: `tccutil reset AppleEvents com.local.tidy`.

## Where things live

- `Sources/TidyCore`: all logic (conversion, planning, moving, undo). Tested.
- `Sources/Tidy`: the AppKit/SwiftUI shell. Not tested automatically, so describe how you checked it by hand.

In `TidyCore`:

- `Converter`: which formats each file can become, and the conversions (ImageIO, PDFKit, `NSAttributedString`, AVFoundation).
- `Renderer`: Markdown/Mermaid to PDF in an offscreen `WKWebView`. Input is untrusted: a strict CSP blocks scripts and network loads.
- `Planner`: decides where each file goes, and refuses home, system and Library folders, volumes, packages and code projects.
- `Mover`: applies plans and keeps the undo journal.
- `PDFTools`, `OCR`: merge, compress, and Vision text recognition for scans.
- `DropAction`, `Wheel`: wheel slices and hit-testing geometry.

In `Tidy`: `App.swift` (menu bar, hotkey), `DropController` (watches drags, shows the wheel), `AppModel` (organizer state), `FinderBridge` (AppleScript to Finder).

## The rules a change must keep

Safety is the product. A pull request that breaks one of these won't be merged:

- Conversion never modifies the original. It writes a new file and deletes partial output on failure.
- Organizing never deletes or overwrites anything.
- Everything that is moved is journaled so it can be undone.

The matching tests are in `Tests/TidyCoreTests/`.

## Checklists

**Adding a format:** update `Converter.kind`/`targets`, the `targetTable` test and the loadout table in `README.md`.

**Adding a PDF tool:** update `DropAction`, `Converter.actions`, the actions table test, `ItemArt` and the README "PDF TOOLS" table.

**Bumping vendored JS:** update `Sources/TidyCore/Web/` and the versions in `THIRD_PARTY.md`.

## Picking something to work on

- [Good first issues](https://github.com/Zeeshan-Hamid/dropwheel/labels/good%20first%20issue)
- [Help wanted](https://github.com/Zeeshan-Hamid/dropwheel/labels/help%20wanted)
- The README "NEXT UP" section for direction. Please open an issue before starting something large.

By contributing you agree your work is released under the [MIT license](LICENSE).
