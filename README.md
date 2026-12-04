<p align="center"><img src="docs/banner.svg" alt="Dropwheel: drag, aim, drop" width="100%"></p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-26+-100e17?style=for-the-badge" alt="macOS 26+">
  <img src="https://img.shields.io/badge/Swift-6.2-7a4de8?style=for-the-badge" alt="Swift 6.2">
  <img src="https://img.shields.io/badge/undo-per_folder-e8457f?style=for-the-badge" alt="Per-folder undo">
  <img src="https://img.shields.io/badge/license-MIT-f58a4b?style=for-the-badge" alt="MIT license">
</p>

<h3 align="center">The safe folder cleaner for developers, with a drop wheel.</h3>

<p align="center">Clear the mess. Convert on the fly. Rewind when you want.<br>
A macOS menu-bar app, built as <b>Tidy.app</b>.</p>

<p align="center"><img src="docs/wheel.gif" alt="The drop wheel in action" width="420"></p>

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
- **Drag a batch** and the wheel shows only the formats every file can become.

The interface is inspired by open-world game weapon wheels.

## ◢ THE LOADOUT

| You drop | You can get |
|---|---|
| Images (PNG, JPEG, HEIC, TIFF, GIF, BMP) | PNG, JPEG, HEIC, TIFF, GIF, PDF |
| PDF | DOCX, Markdown, TXT, PNG, JPEG |
| Documents (DOCX, DOC, RTF, ODT, HTML, TXT, Markdown) | PDF, DOCX, RTF, ODT, HTML, TXT |
| Mermaid (`.mmd`, `.mermaid`) | PDF |
| Video (MOV, MP4, M4V) | MP4, MOV, M4A |
| Audio (M4A, MP3, WAV, AIFF, CAF) | M4A, WAV, AIFF |

A file is never offered its own format. Markdown to PDF draws your `mermaid` blocks as diagrams and pulls in pictures from the document's own folder. Scripts and network loads from the document are blocked.

## ◢ CLEAN SWEEP

<p align="center"><img src="docs/organizer.gif" alt="The organizer drawers" width="360"></p>

Press **⌥⌘O** to open the organizer on the front Finder folder (Desktop if there is none). Choose your move:

- **Into folders:** see what goes where, then file it: Projects, Images, Videos, Audio, Docs, Code, Archives, Installers, Misc.
- **Sort in place:** Finder groups by kind. No file is renamed or moved.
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

## ◢ DEPLOY

You need **macOS 26** and **Xcode 26**.

```sh
git clone https://github.com/Zeeshan-Hamid/dropwheel && cd dropwheel
./build.sh && open ~/Applications/Tidy.app
```

Allow Finder automation when asked. If Finder access stops working after a rebuild:

```sh
tccutil reset AppleEvents com.local.tidy
```

## ◢ STRAIGHT TALK

- PDF to DOCX or Markdown **keeps text only**. No tables, images or columns.
- PDF to PNG or JPEG exports **page 1 only**.
- No OCR: a scanned PDF with no selectable text won't convert to text formats.
- Markdown to DOCX, RTF, ODT, HTML or TXT handles inline formatting only. Use PDF for full layout.
- Image conversion takes the first frame of an animated GIF. Several images become several PDFs.
- You build it yourself. There is no notarized download.
- Real mouse dragging and the hotkey **have not been tested automatically**.

## ◢ NEXT UP

Planned, **not built yet**: previewing and skipping files, custom rules and ignore lists, side-by-side duplicate review, folder watching, a command line, and more PDF tools such as merge, compress and OCR. See the [roadmap](ROADMAP.md).

## ◢ JOIN THE CREW

Issues and pull requests welcome. Run `swift test` first.

---

[MIT licensed](LICENSE). [mermaid](https://github.com/mermaid-js/mermaid) and [marked](https://github.com/markedjs/marked) are bundled, details in [THIRD_PARTY.md](THIRD_PARTY.md).
