import SwiftUI

/// A window over a folder: its Markdown files on the left, the chosen one in the editor on the right.
/// Files are edited in place; nothing is added to the library.
struct FolderView: View {
    let target: WindowTarget
    /// Called once the window has closed and the shown file is saved.
    var onClosed: (() -> Void)?
    @State private var scan = FolderScan()
    @State private var loaded = false
    /// Bumped per scan; only the newest scan's result is used, as an older one can finish last.
    @State private var scanGeneration = 0
    @State private var selection: URL?
    /// The file in the editor; stays put when a folder row is selected.
    @State private var file: URL?
    /// The file most recently chosen; a switch still waiting for a save gives way to a later choice.
    @State private var wanted: URL?
    /// Saves the shown file's editor; nil when no file is shown or it could not be opened.
    @State private var saveShown: FileNoteView.Saver?

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                OutlineGroup(scan.nodes, children: \.children) { node in
                    Label(node.name, systemImage: node.isFolder ? "folder" : "doc.text")
                        .lineLimit(1)
                }
                if scan.truncated {
                    Text("Too many files to show them all.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 240, max: 420)
            .modifier(ThemedPane(part: .sidebar))
        } detail: {
            if let file {
                FileNoteView(url: file, showsTitle: false, onSaver: { saveShown = $0 }).id(file)
            } else if scan.failed {
                ContentUnavailableView("This folder could not be opened", systemImage: "folder.badge.questionmark",
                                       description: Text("It may have been moved or deleted, or Sumi may not be allowed to read it."))
            } else {
                ContentUnavailableView("Choose a File", systemImage: "doc.text",
                                       description: Text("Markdown files in this folder are listed on the left."))
            }
        }
        .navigationTitle(target.url.lastPathComponent)
        .navigationDocument(target.url)
        .background(WindowCloseObserver {
            // The shown file's editor leaves the close to this view, so the post comes after its save.
            let saving = saveShown?()
            Task {
                await saving?.value
                onClosed?()
            }
        })
        .onChange(of: selection) { _, new in
            guard let new, scan.files.contains(new) else { return }
            wanted = new
            guard new != file else { return }
            // The editor's last keystrokes are saved before it is replaced by the next file's.
            let saving = saveShown?()
            Task {
                await saving?.value
                guard wanted == new, scan.files.contains(new) else { return }
                saveShown = nil
                file = new
            }
        }
        .task { await reload() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await reload() }
        }
    }

    /// Reads the folder again (off the main thread). The first time, README.md is opened if there is one.
    private func reload() async {
        let root = target.url
        scanGeneration += 1
        let generation = scanGeneration
        let fresh = await Task.detached(priority: .userInitiated) { FolderScanner.scan(root) }.value
        guard generation == scanGeneration else { return }
        scan = fresh
        if let file, !fresh.files.contains(file) {
            self.file = nil
            saveShown = nil
            selection = nil
        }
        if !loaded {
            loaded = true
            if file == nil, let readme = fresh.readme {
                file = readme
                selection = readme
            }
        }
    }
}
