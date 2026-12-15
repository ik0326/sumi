# Sumi

A simple, native Markdown notes app for macOS — with Vim keybindings, on-device AI and iCloud sync.

[日本語の README はこちら](README.ja.md)

![Sumi showing a note in the editor and the preview side by side](docs/images/main.png)

## Features

- **Markdown editor with live preview** — side by side, preview only, or distraction free. Tables, task lists, code highlighting, math (KaTeX), Mermaid diagrams, alerts, footnotes and emoji.
- **Vim keybindings** (optional) — motions, text objects, registers, macros, search and `:` commands, plus your own mappings in a vimrc. A leader key (`Space`) shows about 120 ready-made keys as you type, modelled on LazyVim; all of them can be changed. The input source switches back to ASCII when you return to normal mode.
- **Organize** — nested notebooks, tags with colors, note status (Active, On Hold, Completed, Dropped), pinning, and multiple selection.
- **Find anything** — `⌘K` opens Telescope to jump to notes, notebooks, tags, headings and commands. Search supports qualifiers such as `tag:work`, `status:active` and `"exact phrase"`.
- **Note links and backlinks** — type `[[` to link to another note; linked notes show where they are referenced.
- **Code blocks** — syntax highlighting for about 190 languages (including HCL / Terraform) and completion of keywords, snippets and names used in the note.
- **Folders of Markdown files** — open a folder with `⌘O`, by dropping it on Sumi's Dock icon or with `sumi .`, and it stays under Folders in the sidebar. Its Markdown files are listed in the middle and edited in place, without being added to the library. Opening a `.md` file from Finder, `⌘O` or `sumi file.md` adds its folder and opens the file.
- **Table editing** — `Tab` moves between cells and formats the table; the menu or `Space t` (Vim) adds, moves and aligns rows and columns.
- **On-device AI** — summarize, improve, proofread, translate, suggest titles and tags, ask questions about a note, and optional suggestions while typing. Uses Apple Intelligence, so note text stays on your Mac.
- **iCloud sync** — keep notes in iCloud Drive and share them between your Macs.
- **Revision history** that marks what changed, as `git diff` does, **templates**, **Quick Note** window with a global shortcut, attachments, and export to Markdown, HTML and PDF.
- **Themes** — 11 themes, each with a light and a dark variant, applied to the whole window: Solarized, Nord, Gruvbox, Dracula, Tokyo Night, Catppuccin, One, Rosé Pine, GitHub, Sepia and the default.
- **Customizable** — your own CSS, key bindings (`keymap.json`), snippets (`snippets.json`, in VS Code's format) and JavaScript plugins.
- **Built-in updates** — Sumi tells you when a new version is available and updates itself. Updates are signed and verified (Sparkle).
- **English and Japanese** interface.

| Telescope | Dark appearance, Japanese interface |
| --- | --- |
| ![Telescope, the quick finder](docs/images/telescope.png) | ![Sumi in dark appearance with the Japanese interface](docs/images/dark.png) |

## Requirements

- macOS 14 or later
- AI features need macOS 26 or later on a Mac that supports Apple Intelligence. Everything else works without it.

## Download

Get `Sumi-x.y.z.zip` from the [latest release](https://github.com/ik0326/sumi/releases/latest), unzip it and move **Sumi** to your Applications folder. It runs on Apple silicon and Intel Macs.

The app is not notarized by Apple yet, so macOS blocks it the first time you open it. To allow it:

1. Open Sumi once and dismiss the warning.
2. Open **System Settings › Privacy & Security**, scroll down, and click **Open Anyway** next to the message about Sumi.

Or remove the download flag in Terminal:

```sh
xattr -dr com.apple.quarantine /Applications/Sumi.app
```

## Build from source

You need Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
brew install xcodegen
git clone https://github.com/ik0326/sumi.git
cd sumi
xcodegen generate
xcodebuild -project Sumi.xcodeproj -scheme Sumi -configuration Release -derivedDataPath build build
open build/Build/Products/Release/Sumi.app
```

The editor's web bundle is checked in under `Sumi/Resources/editor`, so Node.js is only needed if you change the code in `web/`:

```sh
cd web
npm install
npm run build      # rebuilds Sumi/Resources/editor
npm run notices    # regenerates THIRD_PARTY_NOTICES.md
```

## Getting started

The first launch creates a **Welcome to Sumi** note that walks through the features. A few keys to begin with:

| Key | Action |
| --- | --- |
| `⌘N` | New note |
| `⌘K` | Telescope: find notes, commands, notebooks and tags |
| `⌘E` / `⌘P` | Preview / side by side |
| `⌘⇧D` | Distraction free |
| `⌃⌘T` | Float on top (keep the window above other apps) |
| `⌘J` | Note actions |
| `⌘⇧A` | AI actions |
| `⌘,` | Settings (language, Vim, themes, sync, keys, plugins) |

## Command line

Choose **Sumi › Install 'sumi' Command in PATH…** (also in Telescope's `>` commands and Settings › General) to use `sumi` from Terminal. It creates a link at `/usr/local/bin/sumi`; **Uninstall 'sumi' Command from PATH** removes it.

```sh
sumi .                    # add the current folder to the sidebar and show its Markdown files
sumi notes/todo.md        # open a Markdown file under its folder (created if it does not exist)
sumi config               # list the settings
sumi config theme nord    # change a setting (a running Sumi picks it up at once)
sumi config vim --reset   # restore the default
```

## Where your notes are stored

Notes are plain JSON files containing Markdown.

- On this Mac only: `~/Library/Application Support/Sumi/`
- With iCloud sync turned on: `iCloud Drive/Sumi/`

Key bindings, custom CSS and plugins are kept per Mac in `~/Library/Application Support/Sumi/`.

## Project layout

| Path | Contents |
| --- | --- |
| `Sumi/` | The SwiftUI app |
| `web/` | The editor and preview (CodeMirror 6, markdown-it), bundled into `Sumi/Resources/editor` |
| `scripts/` | The app icon generator and the Japanese translation table |
| `project.yml` | XcodeGen project definition |

## License

Sumi is released under the [MIT License](LICENSE).

It includes open-source software such as CodeMirror, markdown-it, KaTeX, Mermaid, highlight.js and DOMPurify. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for the full list and license texts.
