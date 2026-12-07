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

    /// `target.path` is canonical. Only Markdown files and folders are opened: Sumi is Markdown-only,
    /// `sumi://` links can come from web pages, and reading a device or FIFO could block or never end.
    /// Anything else is skipped silently.
    private func open(_ target: WindowTarget) {
        guard let kind = PathResolver.kind(ofCanonical: target.path) else { return }
        guard kind.isFolder || (kind.isRegularFile && CLIProtocol.isMarkdown(path: target.path)) else { return }
        RecentItems.shared.add(target.url, isFolder: kind.isFolder)
        let request = Request(target: target, isFolder: kind.isFolder)
        if let handler { handler(request) } else { pending.append(request) }
    }

    func choose() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        // Folders open in folder windows, like `sumi .`.
        panel.canChooseDirectories = true
        panel.allowedContentTypes = ["md", "markdown", "mdown"].compactMap { UTType(filenameExtension: $0) } + [.folder]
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
        // A store whose file went away writes nothing any more; a file back in its place gets a new one.
        if let live = stores[path]?.store, !live.fileGone {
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
    /// Called once the window has closed and the file is saved, so a waiting `sumi -w` sees the final text.
    var onClosed: (() -> Void)?
    /// Inside a folder window: hands over this editor's save step, which the folder window runs before
    /// switching files and before reporting its own close. The folder window then handles the close.
    var onSaver: ((@escaping Saver) -> Void)?
    @State private var store: LibraryStore?
    @State private var app: AppState?
    @State private var failed = false

    /// Starts saving right away and returns the task that finishes it.
    typealias Saver = @MainActor () -> Task<Void, Never>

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
                                       description: Text("Sumi opens Markdown files saved as UTF-8."))
            } else {
                Color.clear
            }
        }
        .modifier(DocumentTitle(url: url, enabled: showsTitle))
        .background(WindowCloseObserver {
            guard onSaver == nil else { return }
            let saving = store.flatMap { store in app.map { Self.save(store: store, app: $0) } }
            Task {
                await saving?.value
                onClosed?()
            }
        })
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
            onSaver?({ Self.save(store: opened, app: state) })
        }
        // A fallback; the editor's last keystrokes are saved by the close and switch handling above.
        .onDisappear { store?.flush() }
    }

    /// Has the editor hand over the text it has not sent yet (typing is sent 200 ms after it stops),
    /// then writes the file. Messages the page posts before the eval result arrive first.
    /// The web view is held from the start: a closing window's views may be gone before the task runs.
    @MainActor
    static func save(store: LibraryStore, app: AppState) -> Task<Void, Never> {
        AppState.save(store: store, app: app)
    }
}

/// Calls `onClose` once, when the window holding this view is about to close.
/// Unlike onDisappear, it does not fire for a window tab that is only hidden.
struct WindowCloseObserver: NSViewRepresentable {
    let onClose: @MainActor () -> Void

    func makeNSView(context: Context) -> ObserverView { ObserverView() }

    func updateNSView(_ view: ObserverView, context: Context) { view.onClose = onClose }

    static func dismantleNSView(_ view: ObserverView, coordinator: ()) { view.stopObserving() }

    final class ObserverView: NSView {
        var onClose: (@MainActor () -> Void)?
        private var observer: NSObjectProtocol?
        private var fired = false

        /// The view is not in a window when it is made; it is attached later, and again when the
        /// window is opened again after a close.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopObserving()
            guard let window else { return }
            fired = false
            observer = NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.windowWillClose() }
            }
        }

        func stopObserving() {
            if let observer { NotificationCenter.default.removeObserver(observer) }
            observer = nil
        }

        private func windowWillClose() {
            guard !fired else { return }
            fired = true
            stopObserving()
            onClose?()
        }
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
