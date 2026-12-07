import SwiftUI

/// The middle list while a folder is selected: the Markdown files directly in it, by name.
/// Keys work as in the note list.
struct FileListView: View {
    @Environment(AppState.self) private var app
    @FocusState private var focused: Bool

    private var folderName: String {
        app.sidebar?.folderPath.map { ($0 as NSString).lastPathComponent } ?? ""
    }

    var body: some View {
        let listing = app.folderListing
        let files = listing?.files ?? []

        List(selection: Binding(get: { app.selectedFile }, set: { app.select(file: $0) })) {
            ForEach(files) { file in
                FileRow(file: file, liveText: liveText(for: file.path))
                    .tag(file.path)
            }
            if listing?.truncated == true {
                Text("Too many files to show them all.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .contextMenu(forSelectionType: String.self) { paths in
            if !paths.isEmpty {
                Button("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting(paths.map { URL(fileURLWithPath: $0) })
                }
            }
        } primaryAction: { paths in
            // Double-click: the file in distraction-free mode, as for notes.
            guard let path = paths.first else { return }
            app.select(file: path)
            withAnimation { app.distractionFree = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { app.editing.editor.focus() }
        }
        .listStyle(.inset)
        .focused($focused)
        .onKeyPress(phases: [.down, .repeat]) { press in
            if press.modifiers == .control {
                switch press.key.character {
                case "h", "\u{8}": app.run("core:sidebar-focus"); return .handled
                case "l", "\u{c}": return focusEditor()
                default: return .ignored
                }
            }
            if press.modifiers.contains(.command) {
                switch press.key {
                case .leftArrow: app.run("core:navigate-back"); return .handled
                case .rightArrow: app.run("core:navigate-forward"); return .handled
                default: return .ignored
                }
            }
            guard press.modifiers.isEmpty || press.modifiers == .shift else { return .ignored }
            switch press.characters {
            case "j": app.run("core:open-next-note"); return .handled
            case "k": app.run("core:open-prev-note"); return .handled
            case "g": app.select(file: files.first?.path); return .handled
            case "G": app.select(file: files.last?.path); return .handled
            case "h": app.run("core:sidebar-focus"); return .handled
            case "\r", "l", "i": return focusEditor()
            default: return .ignored
            }
        }
        .overlay {
            if listing?.failed == true {
                ContentUnavailableView("This folder could not be opened", systemImage: "folder.badge.questionmark",
                                       description: Text("It may have been moved or deleted, or Sumi may not be allowed to read it."))
            } else if listing != nil, files.isEmpty {
                ContentUnavailableView("No Markdown Files", systemImage: "doc.text")
            }
        }
        .navigationTitle(folderName)
        .onChange(of: app.listFocusRequest) {
            NSApp.keyWindow?.makeFirstResponder(nil)
            if app.selectedFile == nil { app.select(file: files.first?.path) }
            focused = true
        }
    }

    /// Moves to the editor once it shows the selected file.
    private func focusEditor() -> KeyPress.Result {
        guard let selected = app.selectedFile, app.file?.path == selected else { return .ignored }
        app.editing.editor.focus()
        return .handled
    }

    /// The shown file's text as edited, so its row follows the typing.
    private func liveText(for path: String) -> String? {
        guard let file = app.file, file.path == path else { return nil }
        return file.store.notes[LibraryStore.fileNoteID]?.body
    }
}

/// A file in the list, shaped like a note's row: name, date, and the start of the text.
struct FileRow: View {
    let file: FolderFile
    var liveText: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(file.name)
                .font(.headline)
                .lineLimit(1)
                .rowForeground()
            if let modified = file.modified {
                Text(modified.formatted(.relative(presentation: .named)))
                    .font(.caption)
                    .rowForeground(.secondary)
                    .lineLimit(1)
            }
            let snippet = liveText.map(MarkdownSnippet.make) ?? file.snippet
            if !snippet.isEmpty {
                Text(snippet).font(.callout).rowForeground(.secondary).lineLimit(2)
            }
        }
        .padding(.vertical, 4)
    }
}

/// The editor's place while a folder is selected and no file is shown.
struct FilePlaceholder: View {
    @Environment(AppState.self) private var app

    var body: some View {
        if app.fileFailed != nil {
            ContentUnavailableView("This file could not be opened", systemImage: "doc.questionmark",
                                   description: Text("Sumi opens Markdown files saved as UTF-8."))
        } else if app.selectedFile != nil {
            // The chosen file opens once the previous one is saved.
            Color.clear
        } else {
            ContentUnavailableView("Choose a File", systemImage: "doc.text",
                                   description: Text("Choose a file from the list."))
        }
    }
}
