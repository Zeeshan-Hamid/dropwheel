<p align="center"><img src="docs/banner.svg" alt="Dropwheel: drag, aim, drop" width="100%"></p>

<p align="center"><img src="https://img.shields.io/badge/macOS-26+-100e17"> <img src="https://img.shields.io/badge/Swift-6.2-f58a4b"> <img src="https://img.shields.io/badge/license-MIT-e8457f"></p>

A macOS menu-bar app (built as **Tidy.app**) that converts files with a weapon-wheel style dial and cleans up messy folders, with undo.

## Features
- 🎯 **Drop wheel:** drag any file and the wheel appears top-right
- 🔁 **Convert:** images, documents, audio, video, Markdown and Mermaid → PDF, PDF → DOCX / Markdown
- 🗄️ **Organize:** into folders, or sort in place with nothing moved
- ⏪ **History:** per-folder undo and restore
- 🛡️ **Safe:** never overwrites, leaves code projects alone
- ⌨️ **⌥⌘O** opens the current Finder folder

<p align="center"><img src="docs/wheel-selected.png" width="320" alt="Conversion wheel"> <img src="docs/organizer.png" width="260" alt="Folder organizer"></p>

## Install
```sh
git clone https://github.com/Zeeshan-Hamid/dropwheel && cd dropwheel
./build.sh && open ~/Applications/Tidy.app
```
Needs macOS 26 and Xcode 26. Allow Finder automation when asked.

```mermaid
flowchart LR
  A[Drag a file] --> B((Wheel))
  B -->|slice| C[Converted copy]
  B -->|center| D[Filed away]
  D --> E[Undo any time]
```

## Limits
PDF → DOCX/Markdown keeps text only (no tables, images or columns). Real mouse dragging and the hotkey have not been tested automatically.

## Contributing
Issues and PRs welcome. Run `swift test` first.

MIT licensed. Bundled libraries: [THIRD_PARTY.md](THIRD_PARTY.md).
