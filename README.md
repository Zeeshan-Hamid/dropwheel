<p align="center"><img src="docs/banner.svg" alt="Dropwheel: drag, aim, drop" width="100%"></p>

<p align="center">
  <a href="https://github.com/Zeeshan-Hamid/dropwheel/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/Zeeshan-Hamid/dropwheel/ci.yml?style=for-the-badge&label=tests" alt="Tests"></a>
  <img src="https://img.shields.io/badge/macOS-26+-100e17?style=for-the-badge" alt="macOS 26+">
  <img src="https://img.shields.io/badge/Swift-6.2-7a4de8?style=for-the-badge" alt="Swift 6.2">
  <img src="https://img.shields.io/badge/undo-per_folder-e8457f?style=for-the-badge" alt="Per-folder undo">
  <img src="https://img.shields.io/badge/license-MIT-f58a4b?style=for-the-badge" alt="MIT license">
</p>

<h3 align="center">The safe folder cleaner for developers, with a drop wheel.</h3>

<p align="center">Clear the mess. Convert on the fly. Rewind when you want.<br>
A macOS menu-bar app, built as <b>Tidy.app</b>.</p>

<p align="center">
  <img src="docs/wheel.gif" alt="The drop wheel in action" height="480">
  <img src="docs/organizer.gif" alt="The organizer filing a folder into drawers" height="480">
</p>

## ◢ DRAG. AIM. DROP.

Pick up any file and the wheel lights up in the top-right corner.

```mermaid
%%{init: {'theme':'base','themeVariables':{'primaryColor':'#100e17','primaryTextColor':'#ffffff','primaryBorderColor':'#e8457f','lineColor':'#7a4de8','tertiaryColor':'#100e17','edgeLabelBackground':'#100e17','textColor':'#ffffff'}}}%%
flowchart LR
  A[Drag a file] --> B((Wheel))
  B -->|slice| C[New converted copy]
  B -->|center| D[Filed into a folder]
  D --> E[Undo from the menu bar]
```

- **Hit a slice** to convert. Your original is never modified.
- **Hit the center** to file it into a category folder, right next to where it was.
- **Drop on the menu-bar icon** to file it the same way.
- **Drag a batch** and the wheel shows only the formats every file can become, plus the PDF tools that fit.

The interface is inspired by open-world game weapon wheels.

## ◢ THE LOADOUT

| You drop | You can get |
|---|---|
| Images (PNG, JPEG, HEIC, TIFF, GIF, BMP) | PNG, JPEG, HEIC, TIFF, GIF, PDF |
| PDF (scans too, via on-device OCR) | DOCX, Markdown, TXT, PNG, JPEG |
| Documents (DOCX, DOC, RTF, ODT, HTML, TXT, Markdown) | PDF, DOCX, RTF, ODT, HTML, TXT |
| Mermaid (`.mmd`, `.mermaid`) | PDF |
| Video (MOV, MP4, M4V) | MP4, MOV, M4A |
| Audio (M4A, MP3, WAV, AIFF, CAF) | M4A, WAV, AIFF |

A file is never offered its own format. Markdown to PDF draws your `mermaid` blocks as diagrams and pulls in pictures from the document's own folder. Scripts and network loads from the document are blocked.

## ◢ PDF TOOLS

Extra slices that show up when they fit what you're dragging. Each one writes a new file and leaves the originals alone.

| Slice | You drop | You get |
|---|---|---|
| **MERGE** | Two or more PDFs and/or images, in any mix | One PDF, `<first name> combined.pdf`, pages in file-name order (`scan 2` before `scan 10`) |
| **SHRINK** | One or more PDFs | A smaller copy of each, `<name> compressed.pdf`, with images saved as screen-resolution JPEG |
| **ROTATE** | One or more PDFs | `<name> rotated.pdf`, with every page turned 90° clockwise |

If a compressed copy wouldn't be smaller, it is thrown away and you're told so. A locked PDF stops a merge and nothing is left behind.

## ◢ CLEAN SWEEP

Press **⌥⌘O** to open the organizer on the front Finder folder (Desktop if there is none). Choose your move:

- **Into folders:** see every file in its drawer, untick any you want left where they are, then file the rest: Projects, Images, Videos, Audio, Docs, Code, Archives, Installers, Misc.
- **Sort in place:** Finder lines the icons up by kind, then name, like right-click › Clean Up By › Kind. List and column views switch to icons. Undo puts every icon back. No file is renamed or moved.
- **Duplicates:** byte-identical files with the same extension are set aside in `_Duplicates`, never deleted. The organizer keeps one, preferring a name that doesn't look like a copy, then the oldest.

## ◢ NO-GO ZONES

Built for machines full of repos.

- **Code projects stay intact.** Nothing is reorganized inside a folder marked by `.git`, `package.json`, `Cargo.toml`, `go.mod`, `pyproject.toml`, `Package.swift`, an Xcode project and more. A project sitting loose in a messy folder moves whole into `Projects`.
- **Big targets are refused.** Your home folder itself, system and Library folders, whole drives, and the insides of app or document packages.
- **Left alone:** hidden files, symlinks, half-finished downloads and ordinary folders.
- **No overwrites.** A name clash becomes `name (1)`.

## ◢ REWIND

Every run is remembered per folder.

- **Undo last** reverses the latest run.
- **Restore original** reverses every recorded run in that folder, including Finder re-sorts.
- **Log** opens a plain-text trail. It lives with the undo journal in `~/Library/Application Support/Tidy/`.

## ◢ TIDY FROM THE COMMAND LINE

From a source checkout, use SwiftPM to preview or organize a folder:

```sh
swift run tidy plan ~/Downloads
swift run tidy apply ~/Downloads
swift run tidy apply ~/Downloads --yes
swift run tidy undo ~/Downloads
swift run tidy undo ~/Downloads --all
```

`apply` shows the planned moves and asks for confirmation (`y` to continue; anything else cancels without moving files). Pass `--yes` to skip the prompt. Moves use the same journal as the app, so either one can undo them. If an undo includes a Finder sort-in-place action, the CLI stops before changing files; undo that history from the Tidy app.

## ◢ DEPLOY

**You need:** an Apple Silicon Mac, **macOS 26**, **Xcode 26** and up-to-date Command Line Tools. The app is built on your own Mac and is currently named **Tidy.app**.

### Homebrew

```sh
brew tap zeeshan-hamid/tap
brew trust --formula zeeshan-hamid/tap/dropwheel
brew install dropwheel
dropwheel
```

To show it in your Applications folder:

```sh
mkdir -p ~/Applications && ln -sfn "$(brew --prefix dropwheel)/Tidy.app" ~/Applications/Tidy.app
```

Update with `brew update && brew upgrade dropwheel`, then quit and reopen the app. Remove with `brew uninstall dropwheel`, and delete the `~/Applications/Tidy.app` link if you made one.

### From source

```sh
git clone https://github.com/Zeeshan-Hamid/dropwheel && cd dropwheel
./build.sh && open ~/Applications/Tidy.app
```

After pulling changes, run `./build.sh` again, then quit and reopen Tidy. A running copy keeps the old code.

### Troubleshooting

- Allow Finder automation when asked.
- Finder access stopped working after a rebuild or upgrade: `tccutil reset AppleEvents com.local.tidy`
- Homebrew says your Command Line Tools are outdated: run `softwareupdate --list`, then `sudo softwareupdate --install "<Command Line Tools label>"`.

## ◢ STRAIGHT TALK

- PDF to DOCX or Markdown **keeps text only**. No tables, images or columns.
- PDF to PNG or JPEG exports **page 1 only**.
- **SHRINK is lossy**: images are recompressed as JPEG at screen resolution, so print quality may drop. Text-only PDFs rarely shrink.
- **MERGE** orders pages by file name, not the order you selected them in, and doesn't carry over bookmarks.
- **Scanned PDFs are read with OCR** (Apple's on-device Vision) for TXT, Markdown and DOCX; the wheel labels a dragged scan with "text read with OCR". The result is plain text: no headings or layout. OCR runs only when the PDF has no selectable text at all, so a half-scanned PDF gives just its selectable part.
- Markdown to DOCX, RTF, ODT, HTML or TXT handles inline formatting only. Use PDF for full layout.
- Image conversion takes the first frame of an animated GIF.
- You build it yourself. There is no notarized download.
- Real mouse dragging and the hotkey **have not been tested automatically**.

## ◢ NEXT UP

Planned, **not built yet**: custom rules and ignore lists, side-by-side duplicate review, folder watching and a searchable-PDF slice that adds a hidden text layer to scans.

## ◢ JOIN THE CREW

Issues and pull requests welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md), then pick a [good first issue](https://github.com/Zeeshan-Hamid/dropwheel/labels/good%20first%20issue). Questions go in [Discussions](https://github.com/Zeeshan-Hamid/dropwheel/discussions).

If Dropwheel saves you a cleanup, a ⭐ helps other Mac users find it.

---

[MIT licensed](LICENSE). [mermaid](https://github.com/mermaid-js/mermaid) and [marked](https://github.com/markedjs/marked) are bundled, details in [THIRD_PARTY.md](THIRD_PARTY.md).
