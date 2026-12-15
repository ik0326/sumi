import SwiftUI
import UniformTypeIdentifiers

/// Routes files and folders opened from Finder, the Dock, File › Open and the `sumi` command to the main window:
/// a folder goes into the sidebar's Folders section, a Markdown file opens in the editor under its folder.
@MainActor
final class FileOpener {
    static let shared = FileOpener()

    struct Request: Equatable {
        /// The folder to show (canonical path).
        let folder: String
        /// The file to edit (canonical path), when a file was opened.
        let file: String?
        /// Vim's `:e`: the opened file's editor takes the keyboard.
        var focusEditor = false
    }

    private var pending: [Request] = []
    /// Set when the main window appears; shows a request and brings that window forward.
    var handler: ((Request) -> Void)? {
        didSet {
            guard let handler else { return }
            let requests = pending
            pending = []
            requests.forEach(handler)
        }
    }

    /// Accepts file URLs and `sumi://open` URLs.
    /// Paths are canonicalized like the `sumi` command does, so a folder is always listed once.
    func open(_ urls: [URL], focusEditor: Bool = false) {
        for url in urls {
            let raw: String
            if url.isFileURL {
                raw = url.path
            } else if let request = CLIProtocol.parseOpen(url) {
                raw = request.path
            } else {
                continue
            }
            guard let path = PathResolver.canonicalPath(raw), var request = Self.request(for: path) else { continue }
            request.focusEditor = focusEditor
            if let handler { handler(request) } else { pending.append(request) }
        }
    }

    /// `path` is canonical. Only Markdown files and folders are opened: Sumi is Markdown-only, `sumi://` links
    /// can come from web pages, and reading a device or FIFO could block or never end. nil for anything else.
    static func request(for path: String) -> Request? {
        guard let kind = PathResolver.kind(ofCanonical: path) else { return nil }
        if kind.isFolder { return Request(folder: path, file: nil) }
        guard kind.isRegularFile, CLIProtocol.isMarkdown(path: path) else { return nil }
        return Request(folder: (path as NSString).deletingLastPathComponent, file: path)
    }

    func choose() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        // Folders go into the sidebar, like `sumi .`.
        panel.canChooseDirectories = true
        panel.allowedContentTypes = CLIProtocol.markdownExtensions.sorted().compactMap { UTType(filenameExtension: $0) } + [.folder]
        if panel.runModal() == .OK { open(panel.urls) }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated { CommandLineBridge.start() }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        MainActor.assumeIsolated {
            let names = FileStores.unsavedNames()
            guard !names.isEmpty else { return .terminateNow }
            let alert = NSAlert()
            alert.messageText = L("Some files could not be saved")
            alert.informativeText = names.joined(separator: "\n") + "\n\n" + L("Your edits to them are lost if you quit now.")
            alert.addButton(withTitle: L("Cancel"))
            alert.addButton(withTitle: L("Quit Anyway"))
            return alert.runModal() == .alertFirstButtonReturn ? .terminateCancel : .terminateNow
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        MainActor.assumeIsolated { FileOpener.shared.open(urls) }
    }
}

/// The stores of files being edited, one per file: a save still running for a file and the editor that
/// opens it again share one store, so neither overwrites the other's edits.
@MainActor
enum FileStores {
    private final class WeakStore {
        weak var store: LibraryStore?
        init(_ store: LibraryStore) { self.store = store }
    }

    /// Keyed by canonical path, so a link and its target share a store too.
    private static var stores: [String: WeakStore] = [:]
    /// Files whose edits could not be written, kept here when their editor goes away so nothing is lost.
    private static var unsaved: [LibraryStore] = []

    /// Holds on to the store while it has edits that could not be saved; it goes on trying.
    static func keepIfUnsaved(_ store: LibraryStore) {
        unsaved.removeAll { !$0.hasUnsavedEdits || $0 === store }
        if store.hasUnsavedEdits, !store.fileGone { unsaved.append(store) }
    }

    /// The names of the files that still have unsaved edits, after trying once more.
    static func unsavedNames() -> [String] {
        let live = stores.values.compactMap(\.store).filter { $0.hasUnsavedEdits && !$0.fileGone }
        live.forEach { $0.flush() }
        return live.filter { $0.saveError != nil }.compactMap { $0.fileURL?.lastPathComponent }.sorted()
    }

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
