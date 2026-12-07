import SwiftUI

/// A window over a folder: its Markdown files on the left, the chosen one in the editor on the right.
/// Files are edited in place; nothing is added to the library.
struct FolderView: View {
    let target: WindowTarget
    @State private var scan = FolderScan()
    @State private var loaded = false
    @State private var selection: URL?
    /// The file in the editor; stays put when a folder row is selected.
    @State private var file: URL?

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
                FileNoteView(url: file, showsTitle: false).id(file)
            } else if scan.failed {
                ContentUnavailableView("This folder could not be opened", systemImage: "folder.badge.questionmark",
                                       description: Text("Check that Sumi is allowed to read it."))
            } else {
                ContentUnavailableView("Choose a File", systemImage: "doc.text",
                                       description: Text("Markdown files in this folder are listed on the left."))
            }
        }
        .navigationTitle(target.url.lastPathComponent)
        .navigationDocument(target.url)
        .onChange(of: selection) { _, new in
            if let new, scan.files.contains(new) { file = new }
        }
        .task { await reload() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await reload() }
        }
    }

    /// Reads the folder again (off the main thread). The first time, README.md is opened if there is one.
    private func reload() async {
        let root = target.url
        let fresh = await Task.detached(priority: .userInitiated) { FolderScanner.scan(root) }.value
        scan = fresh
        if let file, !fresh.files.contains(file) {
            self.file = nil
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
