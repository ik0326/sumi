import SwiftUI
import UniformTypeIdentifiers

/// Routes files and folders opened from Finder, the Dock, File › Open and the `sumi` command to a window.
@MainActor
final class FileOpener {
    static let shared = FileOpener()

    struct Request {
        let target: WindowTarget
        let isFolder: Bool
    }

    private var pending: [Request] = []
    /// Set once the first window exists; opens one file or folder window.
    var handler: ((Request) -> Void)? {
        didSet {
            guard let handler else { return }
            let requests = pending
            pending = []
            requests.forEach(handler)
        }
    }

    /// Accepts file URLs and `sumi://open` URLs.
    /// Paths are canonicalized like the `sumi` command does, so one file always gets the same window.
    func open(_ urls: [URL]) {
        for url in urls {
            if url.isFileURL {
                guard let path = PathResolver.canonicalPath(url.path) else { continue }
                open(WindowTarget(path: path))
            } else if let request = CLIProtocol.parseOpen(url) {
                guard let path = PathResolver.canonicalPath(request.path) else { continue }
                open(WindowTarget(path: path, instance: request.instance, waitToken: request.wait))
            }
        }
    }

    private func open(_ target: WindowTarget) {
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: target.path, isDirectory: &isFolder) else { return }
        RecentItems.shared.add(target.url, isFolder: isFolder.boolValue)
        let request = Request(target: target, isFolder: isFolder.boolValue)
        if let handler { handler(request) } else { pending.append(request) }
    }

    func choose() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = ["md", "markdown", "mdown", "txt"].compactMap { UTType(filenameExtension: $0) }
        if panel.runModal() == .OK { open(panel.urls) }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated { CommandLineBridge.start() }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        MainActor.assumeIsolated { FileOpener.shared.open(urls) }
    }
}

/// The stores of files being edited, one per file, so two windows on one file never overwrite each other's edits.
@MainActor
enum FileStores {
    private final class WeakStore {
        weak var store: LibraryStore?
        init(_ store: LibraryStore) { self.store = store }
    }

    /// Keyed by canonical path, so a link and its target share a store too.
    private static var stores: [String: WeakStore] = [:]

    /// The live store for the file, or a new one. A link is edited through its target, so saving never
    /// replaces the link with a plain file. nil when the file cannot be opened.
    static func store(for url: URL) -> LibraryStore? {
        stores = stores.filter { $0.value.store != nil }
        guard let path = PathResolver.canonicalPath(url.path) else { return nil }
        if let live = stores[path]?.store {
            live.reloadFile()
            return live
        }
        guard let store = LibraryStore(file: URL(fileURLWithPath: path)) else { return nil }
        stores[path] = WeakStore(store)
        return store
    }
}

/// A window (or a folder window's editor) that edits one Markdown file in place. The file is not added to the library.
struct FileNoteView: View {
    let url: URL
    /// False inside a folder window, which shows the folder's name instead.
    var showsTitle = true
    @State private var store: LibraryStore?
    @State private var app: AppState?
    @State private var failed = false

    var body: some View {
        Group {
            if let store, let app {
                EditorPane()
                    .modifier(ThemedPane(part: .editor))
                    .modifier(NoteWindowChrome(app: app))
                    .environment(store)
                    .environment(app)
            } else if failed {
                ContentUnavailableView("This file could not be opened", systemImage: "doc.questionmark",
                                       description: Text("Sumi opens text files saved as UTF-8."))
            } else {
                Color.clear
            }
        }
        .modifier(DocumentTitle(url: url, enabled: showsTitle))
        .onAppear {
            guard store == nil, !failed else { return }
            guard let opened = FileStores.store(for: url) else {
                failed = true
                return
            }
            let state = AppState(store: opened)
            state.selectedNoteID = LibraryStore.fileNoteID
            store = opened
            app = state
        }
        .onDisappear { store?.flush() }
    }
}

private struct DocumentTitle: ViewModifier {
    let url: URL
    let enabled: Bool

    func body(content: Content) -> some View {
        if enabled {
            content.navigationTitle(url.lastPathComponent).navigationDocument(url)
        } else {
            content
        }
    }
}
