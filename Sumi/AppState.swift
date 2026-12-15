import AppKit
import Carbon
import SwiftUI
import UniformTypeIdentifiers
import WebKit

@MainActor
final class EditorController {
    weak var webView: WKWebView?
    /// Set by the editor once its page has loaded and shows the note.
    var isReady = false
    /// A focus request that came before the page was ready; carried out once it is.
    var focusWhenReady = false

    var hasFocus: Bool {
        guard let webView else { return false }
        return webView.window?.firstResponder === webView
    }

    func call(_ function: String, _ arg: Any? = nil) {
        guard let webView else { return }
        var js = "window.sumi.\(function)()"
        if let arg,
           let data = try? JSONSerialization.data(withJSONObject: [arg]),
           let json = String(data: data, encoding: .utf8) {
            js = "window.sumi.\(function).apply(null, \(json))"
        }
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    /// Evaluates JavaScript and returns its (JSON-like) result.
    func eval(_ js: String) async -> Any? {
        guard let webView else { return nil }
        let value: Any? = await withCheckedContinuation { cont in
            webView.evaluateJavaScript(js) { value, _ in cont.resume(returning: value) }
        }
        // Held until the result is in, so a page whose window has closed still finishes the script.
        withExtendedLifetime(webView) {}
        return value
    }

    func focus() {
        // A file's editor is new each time a file is opened: wait for its page.
        guard let webView, isReady else {
            focusWhenReady = true
            return
        }
        focusWhenReady = false
        webView.window?.makeFirstResponder(webView)
        call("focus")
    }
}

/// A Markdown file shown in the main window's editor, edited in place through its own store.
@MainActor
final class OpenFile {
    /// New for each opening, so a file opened again gets a new editor.
    let id = UUID()
    let path: String
    let store: LibraryStore
    /// The editor's state: the store's one note and the view mode. Window-wide commands go to its `host`.
    let app: AppState

    init(path: String, store: LibraryStore, app: AppState) {
        self.path = path
        self.store = store
        self.app = app
    }
}

enum TelescopeMode: Hashable {
    case all, commands, notebooks, tags, noteActions, templates, moveToBook, toc, ai
}

/// A Telescope page as it was left for another one.
struct TelescopePage {
    let mode: TelescopeMode
    let query: String
    let index: Int
}

struct AppCommand: Identifiable {
    let id: String
    /// The English name; `title` is what is shown.
    let name: String
    var keys: String = ""
    var title: String { L(name) }

    init(id: String, title: String, keys: String = "") {
        self.id = id
        self.name = title
        self.keys = keys
    }
}

@MainActor @Observable
final class AppState {
    @ObservationIgnored let store: LibraryStore
    /// The state of the window that has keyboard focus (main window or a Quick Note window).
    static weak var focused: AppState?

    var sidebar: SidebarItem? = .all {
        didSet {
            guard sidebar != oldValue else { return }
            tagFilter = []
            folderChanged(from: oldValue?.folderPath)
        }
    }
    /// Extra tags the note list is narrowed by (all must match).
    var tagFilter: [String] = []
    /// Notebook opened as a workspace: the sidebar and lists only show what is inside it.
    var workspace: String?
    var tagSettingsID: String?
    var tagFocusRequest = 0
    var selectedNoteID: String? {
        didSet {
            if let id = selectedNoteID {
                if !selection.contains(id) { selection = [id] }
                if let sidebar { lastViewed[sidebar] = id }
            } else if !selection.isEmpty {
                selection = []
            }
        }
    }
    /// All notes selected in the list; `selectedNoteID` is the one shown in the editor.
    var selection: Set<String> = []
    var ai: AIRequest?
    /// The note last viewed in each sidebar item (until the app quits).
    @ObservationIgnored var lastViewed: [SidebarItem: String] = [:]
    var search = ""
    /// Shared by the main window and the file shown in it: switching to preview stays when going back to notes.
    var viewMode: ViewMode = .edit {
        didSet {
            guard viewMode != oldValue else { return }
            host?.viewMode = viewMode
            file?.app.viewMode = viewMode
        }
    }
    /// The keyboard must not stay in a part of the window that goes away: it moves to the part next to it.
    var sidebarVisible = true {
        didSet { if oldValue, !sidebarVisible, sidebarHasFocus { listFocusRequest += 1 } }
    }
    var distractionFree = false {
        didSet { if distractionFree, !oldValue, !editing.editor.hasFocus { editing.editor.focus() } }
    }
    @ObservationIgnored var sidebarHasFocus = false
    /// Keeps this window above other apps' windows. Quick Note windows remember it for next time.
    var alwaysOnTop = false {
        didSet { if isQuickNote { UserDefaults.standard.set(alwaysOnTop, forKey: Self.quickNoteOnTopKey) } }
    }
    static let quickNoteOnTopKey = "quickNoteAlwaysOnTop"
    var telescope: TelescopeMode?
    /// The leader sequence being typed in this window.
    var leader: LeaderState?
    var editorReloadToken = 0
    var showRevisions = false

    var titleFocusRequest = 0
    var searchFocusRequest = 0
    var listFocusRequest = 0
    var sidebarFocusRequest = 0
    var newBookRequest = 0

    @ObservationIgnored let editor = EditorController()
    @ObservationIgnored var openQuickNoteWindow: ((String) -> Void)?
    /// True for the state of a Quick Note window.
    @ObservationIgnored var isQuickNote = false
    @ObservationIgnored private var back: [String] = []
    @ObservationIgnored private var forward: [String] = []
    @ObservationIgnored private var navigating = false
    @ObservationIgnored private var telescopeFromEditor = false
    /// The pages the open one was reached through; Esc goes back along them.
    @ObservationIgnored private var telescopePath: [TelescopePage] = []
    /// What to show again in the page Esc went back to.
    @ObservationIgnored private(set) var telescopeResume: TelescopePage?

    /// On the state of a file shown in the main window: the main window's state. Commands about the window
    /// (moving between panes, Telescope, new notes…) are handed to it.
    @ObservationIgnored weak var host: AppState?
    /// The file chosen in the folder's list (its path). The editor shows it once the previous file is saved.
    private(set) var selectedFile: String?
    /// The file in the editor, instead of a note.
    private(set) var file: OpenFile?
    /// The chosen file when it could not be opened (not UTF-8).
    private(set) var fileFailed: String?
    /// The Markdown files directly in the selected folder; nil while they are read.
    private(set) var folderListing: FolderListing?
    @ObservationIgnored private var listingGeneration = 0
    /// The last listing read of each folder, shown at once when it is selected again while it is read anew.
    @ObservationIgnored private var listingCache: [String: FolderListing] = [:]

    /// The state of what the editor shows: the open file's, or this one.
    var editing: AppState { file?.app ?? self }

    init(store: LibraryStore) { self.store = store }

    var selectedNote: Note? { selectedNoteID.flatMap { store.notes[$0] } }

    // MARK: Commands

    static let commands: [AppCommand] = [
        .init(id: "core:new-note", title: "New Note", keys: "⌘N"),
        .init(id: "application:quick-note", title: "Quick Note"),
        .init(id: "application:new-quick-note", title: "New Quick Note"),
        .init(id: "core:new-notebook", title: "New Notebook", keys: "⌘⇧N"),
        .init(id: "core:choose-template", title: "Choose a Template", keys: "⌘T"),
        .init(id: "view:toggle-preview", title: "Toggle Preview", keys: "⌘E"),
        .init(id: "view:toggle-side-by-side", title: "Toggle Side by Side", keys: "⌘P"),
        .init(id: "view:toggle-distraction-free", title: "Toggle Distraction Free", keys: "⌘⇧D"),
        .init(id: "view:toggle-sidebar", title: "Toggle Sidebar", keys: "⌘/"),
        .init(id: "view:toggle-line-wrap", title: "Toggle Line Wrap"),
        .init(id: "view:toggle-line-numbers", title: "Toggle Line Numbers"),
        .init(id: "view:toggle-readable-width", title: "Toggle Readable Line Length"),
        .init(id: "view:toggle-dark-mode", title: "Toggle Dark Mode"),
        .init(id: "application:settings", title: "Settings…", keys: "⌘,"),
        .init(id: "application:quit", title: "Quit Sumi", keys: "⌘Q"),
        .init(id: "core:focus-left", title: "Go to Left Pane"),
        .init(id: "core:open-file", title: "Open File or Folder…", keys: "⌘O"),
        .init(id: "core:show-telescope", title: "Find Notes and Files", keys: "⌘K"),
        .init(id: "core:telescope-commands", title: "Run a Command"),
        .init(id: "window:toggle-always-on-top", title: "Float on Top", keys: "⌃⌘T"),
        .init(id: "application:install-command-line", title: "Install 'sumi' Command in PATH"),
        .init(id: "application:uninstall-command-line", title: "Uninstall 'sumi' Command from PATH"),
        .init(id: "core:find", title: "Search Notes", keys: "⌘⇧F"),
        .init(id: "core:find-global", title: "Search All Notes", keys: "⌘⌥⇧F"),
        .init(id: "core:navigate-back", title: "Go Back", keys: "⌘←"),
        .init(id: "core:navigate-forward", title: "Go Forward", keys: "⌘→"),
        .init(id: "core:open-next-note", title: "Open Next Note"),
        .init(id: "core:open-prev-note", title: "Open Previous Note"),
        .init(id: "core:open-first-note", title: "Open First Note"),
        .init(id: "core:sidebar-focus", title: "Focus Sidebar"),
        .init(id: "core:focus-note-list-bar", title: "Focus Note List", keys: "⌘1"),
        .init(id: "editor:focus-mde", title: "Focus Editor", keys: "⌘2"),
        .init(id: "editor:focus-title", title: "Focus Title"),
        .init(id: "core:show-editor-action-menu", title: "Note Actions…", keys: "⌘J"),
        .init(id: "core:telescope-toc", title: "Table of Contents"),
        .init(id: "ai:menu", title: "AI Actions…", keys: "⌘⇧A"),
        .init(id: "editor:focus-tags", title: "Add Tags", keys: "⌘⇧T"),
        .init(id: "core:telescope-tags", title: "Search Tags…"),
        .init(id: "core:telescope-notebooks", title: "Search Notebooks…"),
        .init(id: "core:clear-tag-filter", title: "Clear Tag Filter"),
        .init(id: "editor:copy-link", title: "Copy Note Link"),
        .init(id: "core:show-revisions", title: "Revision History…"),
        .init(id: "export-as-html:export", title: "Export as HTML…"),
        .init(id: "export-print:print", title: "Print / Save as PDF…"),
        .init(id: "core:toggle-inline-mark-tag", title: "Highlight"),
        .init(id: "core:move-note", title: "Move to Notebook…"),
        .init(id: "core:duplicate-note", title: "Duplicate Note", keys: "⌘D"),
        .init(id: "core:pin-note-to-top", title: "Pin / Unpin Note"),
        .init(id: "core:delete-note", title: "Move Note to Trash", keys: "⌘⌫"),
        .init(id: "editor:change-note-status-none", title: "Status: None", keys: "⌘⌃1"),
        .init(id: "editor:change-note-status-active", title: "Status: Active", keys: "⌘⌃2"),
        .init(id: "editor:change-note-status-onhold", title: "Status: On Hold", keys: "⌘⌃3"),
        .init(id: "editor:change-note-status-completed", title: "Status: Completed", keys: "⌘⌃4"),
        .init(id: "editor:change-note-status-dropped", title: "Status: Dropped", keys: "⌘⌃5"),
        .init(id: "core:strong", title: "Bold", keys: "⌘B"),
        .init(id: "core:emphasize", title: "Italic", keys: "⌘I"),
        .init(id: "core:strikethrough", title: "Strikethrough"),
        .init(id: "core:toggle-inline-code", title: "Inline Code"),
        .init(id: "core:insert-link", title: "Insert Link", keys: "⌘⌥K"),
        .init(id: "core:toggle-blockquote", title: "Toggle Blockquote", keys: "⌘'"),
        .init(id: "core:toggle-bulleted-list", title: "Toggle Bulleted List", keys: "⇧⌘L"),
        .init(id: "core:toggle-numbered-list", title: "Toggle Numbered List"),
        .init(id: "core:toggle-task-list", title: "Toggle Task List"),
        .init(id: "core:toggle-heading-1", title: "Heading 1"),
        .init(id: "core:toggle-heading-2", title: "Heading 2"),
        .init(id: "core:toggle-heading-3", title: "Heading 3"),
        .init(id: "core:insert-code-block", title: "Insert Code Block"),
        .init(id: "core:insert-horizontal-rule", title: "Insert Horizontal Rule"),
        .init(id: "core:insert-table", title: "Insert Table"),
        .init(id: "core:insert-alert-note", title: "Insert Alert: Note"),
        .init(id: "core:insert-alert-tip", title: "Insert Alert: Tip"),
        .init(id: "core:insert-alert-important", title: "Insert Alert: Important"),
        .init(id: "core:insert-alert-warning", title: "Insert Alert: Warning"),
        .init(id: "core:insert-alert-caution", title: "Insert Alert: Caution"),
        .init(id: "table-editor:format", title: "Table: Format"),
        .init(id: "table-editor:format-all", title: "Table: Format All Tables"),
        .init(id: "table-editor:insert-row", title: "Table: Insert Row"),
        .init(id: "table-editor:insert-column", title: "Table: Insert Column"),
        .init(id: "table-editor:delete-row", title: "Table: Delete Row"),
        .init(id: "table-editor:delete-column", title: "Table: Delete Column"),
        .init(id: "table-editor:move-row-up", title: "Table: Move Row Up"),
        .init(id: "table-editor:move-row-down", title: "Table: Move Row Down"),
        .init(id: "table-editor:move-column-left", title: "Table: Move Column Left"),
        .init(id: "table-editor:move-column-right", title: "Table: Move Column Right"),
        .init(id: "table-editor:align-left", title: "Table: Align Column Left"),
        .init(id: "table-editor:align-center", title: "Table: Align Column Center"),
        .init(id: "table-editor:align-right", title: "Table: Align Column Right"),
        .init(id: "table-editor:align-none", title: "Table: Clear Column Alignment"),
        .init(id: "core:save-note", title: "Save", keys: "⌘S"),
    ]

    /// Handled by the main window's state even while a file is shown; a file's state hands them over.
    /// Everything else is about the text and goes to the file's state. The two never overlap, so a command
    /// is never handed back and forth.
    private static let windowCommands: Set<String> = [
        "core:new-note", "application:quick-note", "application:new-quick-note", "core:new-notebook",
        "core:choose-template", "core:open-file", "application:settings", "application:quit", "core:focus-left", "view:toggle-distraction-free", "view:toggle-sidebar", "window:toggle-always-on-top",
        "application:install-command-line", "application:uninstall-command-line",
        "core:find", "core:find-global", "core:find-clear", "core:clear-tag-filter",
        "core:toggle-telescope", "core:show-telescope", "core:telescope-commands", "core:telescope-notebooks",
        "core:telescope-tags", "core:telescope-toc", "ai:menu",
        "core:navigate-back", "core:navigate-forward", "core:open-next-note", "core:open-prev-note",
        "core:open-first-note", "core:sidebar-focus", "core:focus-note-list-bar",
    ]

    nonisolated private static let noteOnly: Set<String> = [
        "core:delete-note", "core:duplicate-note", "core:move-note", "core:pin-note-to-top", "editor:focus-tags", "editor:focus-title",
        "core:show-editor-action-menu", "core:show-revisions", "editor:copy-link", "ai:title", "ai:tags",
    ]

    /// About a library note's title, place and metadata; a file has none of these.
    nonisolated static func isNoteOnly(_ id: String) -> Bool {
        noteOnly.contains(id) || id.hasPrefix("editor:change-note-status-")
    }

    func run(_ id: String) {
        if let host {
            // A file shown in the main window: moving around and window-wide commands are the window's.
            if Self.windowCommands.contains(id) {
                host.run(id)
                return
            }
            if Self.isNoteOnly(id) {
                NSSound.beep()
                return
            }
        } else if let file, !Self.windowCommands.contains(id) {
            // Everything about the text goes to the file's editor.
            file.app.run(id)
            return
        }
        if id.hasPrefix("ai:"), let action = AIAction(rawValue: String(id.dropFirst(3))) {
            startAI(action)
            return
        }
        switch id {
        case "ai:menu": if editing.selectedNote != nil { showTelescope(.ai) }
        case "core:new-note": if isQuickNote { quickNote(new: true) } else { newNote() }
        case "application:quick-note": quickNote()
        case "application:new-quick-note": quickNote(new: true)
        case "core:new-notebook": newBookRequest += 1
        case "core:choose-template": chooseTemplate()
        case "view:toggle-preview": viewMode = viewMode == .preview ? .edit : .preview
        case "view:toggle-side-by-side": viewMode = viewMode == .split ? .edit : .split
        case "view:show-editor": setMode(.edit)
        case "view:show-preview": setMode(.preview)
        case "view:show-side-by-side": setMode(.split)
        case "view:toggle-distraction-free": withAnimation { distractionFree.toggle() }
        case "view:toggle-sidebar":
            withAnimation {
                if distractionFree { distractionFree = false; sidebarVisible = true } else { sidebarVisible.toggle() }
            }
        case "view:toggle-line-wrap": Self.toggleSetting("lineWrap", default: true)
        case "view:toggle-line-numbers": Self.toggleSetting("lineNumbers", default: false)
        case "view:toggle-readable-width": Self.toggleSetting("readableWidth", default: false)
        case "view:toggle-dark-mode":
            let dark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            UserDefaults.standard.set(dark ? "light" : "dark", forKey: "appTheme")
        case "core:open-file": FileOpener.shared.choose()
        case "application:quit": NSApp.terminate(nil)
        case "application:settings":
            // SwiftUI opens the Settings scene only from a view or its own menu item.
            if let menu = NSApp.mainMenu?.items.first?.submenu,
               let index = menu.items.firstIndex(where: { $0.keyEquivalent == "," }) { menu.performActionForItem(at: index) }
        case "core:focus-left": run(editing.editor.hasFocus ? "core:focus-note-list-bar" : "core:sidebar-focus")
        case "core:move-note": if selectedNote != nil { showTelescope(.moveToBook) }
        case "window:toggle-always-on-top": alwaysOnTop.toggle()
        case "application:install-command-line": CommandLineInstaller.install()
        case "application:uninstall-command-line": CommandLineInstaller.uninstall()
        case "core:find": focusSearch()
        case "core:find-global":
            // From a folder, focusSearch goes to All Notes itself.
            if sidebar?.folderPath == nil { sidebar = .all }
            focusSearch()
        case "core:find-clear": search = ""
        case "core:toggle-telescope": toggleTelescope(.all)
        case "core:show-telescope": showTelescope(.all)
        case "core:telescope-commands": showTelescope(.commands)
        case "core:telescope-notebooks": showTelescope(.notebooks)
        case "core:telescope-tags": showTelescope(.tags)
        case "core:show-editor-action-menu": if selectedNote != nil { showTelescope(.noteActions) }
        case "core:telescope-toc": if editing.selectedNote != nil { showTelescope(.toc) }
        case "editor:focus-tags": if selectedNote != nil { tagFocusRequest += 1 }
        case "core:clear-tag-filter": tagFilter = []
        case "editor:copy-link": copyLink()
        case "core:show-revisions":
            if selectedNote != nil {
                editor.call("flush")
                showRevisions = true
            }
        case "export-as-html:export": exportHTML()
        case "export-print:print": printNote()
        case "core:navigate-back": navigate(back: true)
        case "core:navigate-forward": navigate(back: false)
        case "core:open-next-note": step(1)
        case "core:open-prev-note": step(-1)
        case "core:open-first-note":
            if sidebar?.folderPath != nil {
                select(file: folderListing?.files.first?.path)
            } else {
                selectedNoteID = currentList().first?.id
            }
        case "core:sidebar-focus":
            exitDistractionFree()
            sidebarVisible = true
            sidebarFocusRequest += 1
        case "core:focus-note-list-bar": focusList()
        case "editor:focus-mde", "editor:focus": editor.focus()
        case "editor:focus-title": titleFocusRequest += 1
        case "core:duplicate-note":
            if let id = selectedNoteID, let copy = store.duplicate(id) { selectedNoteID = copy }
        case "core:pin-note-to-top":
            if let id = selectedNoteID { store.update(id, touch: false) { $0.pinned.toggle() } }
        case "core:delete-note": trashSelected()
        case "editor:change-note-status-none": setStatus(.none)
        case "editor:change-note-status-active": setStatus(.active)
        case "editor:change-note-status-onhold": setStatus(.onHold)
        case "editor:change-note-status-completed": setStatus(.completed)
        case "editor:change-note-status-dropped": setStatus(.dropped)
        case "core:save-note": saveNow()
        default:
            // Formatting / table commands live in the editor.
            guard selectedNote != nil else { return }
            if viewMode == .preview { viewMode = .edit }
            editor.call("command", ["id": id])
            editor.focus()
        }
    }

    private static func toggleSetting(_ key: String, default value: Bool) {
        UserDefaults.standard.set(!(UserDefaults.standard.object(forKey: key) as? Bool ?? value), forKey: key)
    }

    private func setMode(_ mode: ViewMode) {
        viewMode = mode
        DispatchQueue.main.async { self.editor.focus() }
    }

    private func setStatus(_ status: NoteStatus) {
        if let id = selectedNoteID { store.update(id, touch: false) { $0.status = status } }
    }

    private func exitDistractionFree() {
        if distractionFree { distractionFree = false }
    }

    // MARK: Notes

    func newNote() {
        var bookId: String?
        var status = NoteStatus.none
        var tagIds: [String] = []
        let fromFolder = sidebar?.folderPath != nil
        switch sidebar ?? .all {
        case .book(let id): bookId = id
        case .status(let s): status = s
        case .tag(let t): tagIds = [t]
        case .trash, .folder: sidebar = .all
        case .all: break
        }
        if bookId == nil { bookId = workspace }
        for t in tagFilter where !tagIds.contains(t) { tagIds.append(t) }
        search = ""
        if viewMode == .preview { viewMode = .edit }
        selectedNoteID = store.createNote(bookId: bookId, status: status, tagIds: tagIds)
        if fromFolder {
            // The note editor replaces the folder's views first; a request made now would not reach it.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self.titleFocusRequest += 1 }
        } else {
            titleFocusRequest += 1
        }
    }

    /// Shows the quick note in its own window: the one used last time, or a new one when there is none.
    func quickNote(new: Bool = false) {
        let key = "quickNoteID"
        var id = UserDefaults.standard.string(forKey: key)
        if new || id.flatMap({ store.notes[$0] }).map({ $0.trashed }) ?? true {
            let inbox = store.books.first { $0.parentId == nil && $0.name == "Inbox" }?.id
            id = store.createNote(bookId: inbox)
            UserDefaults.standard.set(id, forKey: key)
        }
        NSApp.activate(ignoringOtherApps: true)
        if let id { openQuickNoteWindow?(id) }
    }

    func select(_ id: String?) {
        selection = id.map { [$0] } ?? []
        selectedNoteID = id
    }

    /// Moves every selected note to the Trash (or deletes it for good when already there).
    func trashSelected() {
        var ids = selection
        if let id = selectedNoteID { ids.insert(id) }
        guard !ids.isEmpty else { return }
        let list = currentList()
        let index = list.firstIndex { ids.contains($0.id) }
        for id in ids {
            guard let note = store.notes[id] else { continue }
            if note.trashed { store.deletePermanently(id) } else { store.trash(id) }
        }
        let rest = list.filter { !ids.contains($0.id) }
        select(index.flatMap { i in rest.isEmpty ? nil : rest[min(i, rest.count - 1)].id })
    }

    /// Note ids found in dragged text: Markdown links to notes, or bare ids.
    static func noteIDs(in items: [String]) -> [String] {
        let re = try! NSRegularExpression(pattern: #"sumi://note/([0-9A-Za-z-]+)"#)
        var out: [String] = []
        for item in items {
            let ns = item as NSString
            let found = re.matches(in: item, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range(at: 1)) }
            out += found.isEmpty ? item.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) } : found
        }
        return out
    }

    // MARK: AI

    func startAI(_ action: AIAction) {
        guard let note = selectedNote else { return }
        Task {
            let ctx = await editor.eval("window.sumi.getContext()") as? [String: Any]
            let selected = (ctx?["selection"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            // Titles, tags and questions are about the whole note.
            let useSelection = !selected.isEmpty && ![.title, .tags, .ask].contains(action)
            var text = useSelection ? selected : (ctx?["text"] as? String ?? note.body)
            if action == .title || action == .tags, !note.title.isEmpty { text = "# \(note.title)\n\n" + text }
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                NSSound.beep()
                return
            }
            let truncated = text.count > AIRunner.maxCharacters
            if truncated {
                // "Continue writing" needs the end of the text, everything else the beginning.
                text = action == .continueWriting ? String(text.suffix(AIRunner.maxCharacters)) : String(text.prefix(AIRunner.maxCharacters))
            }
            ai = AIRequest(action: action, text: text, fromSelection: useSelection, truncated: truncated,
                           noteID: note.id, readOnly: note.trashed)
        }
    }

    func currentList() -> [Note] {
        let d = UserDefaults.standard
        let sort = SortKey(rawValue: d.string(forKey: "sortKey") ?? "") ?? .updated
        return store.filtered(sidebar, search: search, sort: sort, showFinished: d.bool(forKey: "showFinished"),
                              tags: tagFilter, workspace: workspace)
    }

    // MARK: Tags and workspace

    func addTagFilter(_ id: String) {
        if case .tag(let t) = sidebar, t == id { return }
        if !tagFilter.contains(id) { tagFilter.append(id) }
    }

    /// Clicking a tag narrows the current list by it; with Option held it becomes the only tag filter.
    func filter(byTag id: String) {
        if NSEvent.modifierFlags.contains(.option) {
            if case .tag = sidebar { sidebar = .tag(id) } else { tagFilter = [id] }
        } else {
            addTagFilter(id)
        }
    }

    func deleteTag(_ id: String) {
        if sidebar == .tag(id) { sidebar = .all }
        tagFilter.removeAll { $0 == id }
        store.deleteTag(id)
    }

    func enterWorkspace(_ bookID: String) {
        workspace = bookID
        sidebar = .all
    }

    func exitWorkspace() {
        let book = workspace
        workspace = nil
        sidebar = book.map { .book($0) } ?? .all
    }

    private func step(_ delta: Int) {
        if sidebar?.folderPath != nil {
            let paths = folderListing?.files.map(\.path) ?? []
            guard !paths.isEmpty else { return }
            let i = paths.firstIndex { $0 == selectedFile }
            // From the editor (Vim's :n / :N): each file has its own editor, so focus follows to the next one.
            let fromEditor = file?.app.editor.hasFocus == true
            let next = i.map { paths[min(max($0 + delta, 0), paths.count - 1)] } ?? paths.first
            select(file: next)
            if fromEditor, next != file?.path { _ = focusFileEditor() }
            return
        }
        let list = currentList()
        guard !list.isEmpty else { return }
        guard let i = list.firstIndex(where: { $0.id == selectedNoteID }) else {
            selectedNoteID = list.first?.id
            return
        }
        selectedNoteID = list[min(max(i + delta, 0), list.count - 1)].id
    }

    // MARK: Links

    static func markdownLink(title: String, id: String) -> String {
        let safe = title.replacingOccurrences(of: "[", with: "\\[").replacingOccurrences(of: "]", with: "\\]")
        return "[\(safe)](sumi://note/\(id))"
    }

    func copyLink() {
        guard let note = selectedNote else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(Self.markdownLink(title: note.displayTitle, id: note.id), forType: .string)
    }

    /// Opens a note, switching the list to a place where it is visible.
    func open(noteID id: String) {
        // A link in a file opens the library's note in the main window.
        if let host {
            host.open(noteID: id)
            return
        }
        guard let note = store.notes[id] else {
            NSSound.beep()
            return
        }
        if !currentList().contains(where: { $0.id == id }) {
            search = ""
            tagFilter = []
            workspace = nil
            sidebar = note.trashed ? .trash : .all
            if !currentList().contains(where: { $0.id == id }), let book = note.bookId { sidebar = .book(book) }
        }
        selectedNoteID = id
    }

    // MARK: Files

    /// Starts saving what an editor shows and returns the task that finishes it: the editor first hands over
    /// the text it has not sent yet (typing is sent 200 ms after it stops), then the store is written.
    /// The web view and the store are held until then, so the editor may be taken away at once.
    @discardableResult
    static func save(store: LibraryStore, app: AppState) -> Task<Void, Never> {
        let webView = app.editor.webView
        return Task {
            _ = await app.editor.eval("window.sumi.flush(); true")
            withExtendedLifetime(webView) {}
            store.flush()
            if store.fileURL != nil { FileStores.keepIfUnsaved(store) }
        }
    }

    /// `:w` and ⌘S: typing is saved by itself, so this says how it went and marks the note in its history.
    private func saveNow() {
        let saving = Self.save(store: store, app: self)
        Task {
            await saving.value
            if store.fileGone {
                editor.call("message", ["text": L("The file was moved or deleted"), "error": true])
            } else if store.saveError == nil {
                if let id = selectedNoteID { store.checkpoint(id) }
                editor.call("message", ["text": L("Saved")])
            } else {
                NSSound.beep() // the reason is shown above the editor
            }
        }
    }

    /// Saves what the editor shows now: the open file, or the selected note.
    @discardableResult
    func saveEditor() -> Task<Void, Never> {
        Self.save(store: editing.store, app: editing)
    }

    /// Shows a file of the selected folder in the editor once the file shown now is saved.
    /// While that save runs, a later choice wins. nil takes the file away.
    /// Set when the editor was asked for before the selected file was open.
    private var focusFileWhenOpen = false

    func select(file path: String?) {
        if path != selectedFile { focusFileWhenOpen = false }
        selectedFile = path
        fileFailed = nil
        guard path != file?.path else { return }
        let saving = file.map { Self.save(store: $0.store, app: $0.app) }
        Task {
            await saving?.value
            guard selectedFile == path else { return }
            openEditor(path)
        }
    }

    private func openEditor(_ path: String?) {
        // Edits that reached the store while it was being saved are written too.
        file.map { $0.store.flush(); FileStores.keepIfUnsaved($0.store) }
        guard let path else {
            file = nil
            return
        }
        guard let store = FileStores.store(for: URL(fileURLWithPath: path)) else {
            file = nil
            if FileManager.default.fileExists(atPath: path) {
                fileFailed = path
            } else {
                // Deleted or moved since the list was read: drop it from the list instead of calling it unreadable.
                selectedFile = nil
                reloadFolder()
            }
            return
        }
        let state = AppState(store: store)
        state.selectedNoteID = LibraryStore.fileNoteID
        state.viewMode = viewMode
        state.host = self
        file = OpenFile(path: path, store: store, app: state)
        if focusFileWhenOpen {
            focusFileWhenOpen = false
            state.editor.focus()
        }
    }

    /// Asks for the editor of the selected file. When that file is still being opened (the previous one
    /// is saving), the editor is focused as soon as it is shown.
    func focusFileEditor() -> Bool {
        guard let selected = selectedFile else { return false }
        if let file, file.path == selected {
            file.app.editor.focus()
        } else {
            focusFileWhenOpen = true
        }
        return true
    }

    /// Saves the file in the editor and takes it away (its folder was left or removed).
    func closeFile() {
        selectedFile = nil
        fileFailed = nil
        guard let shown = file else { return }
        Self.save(store: shown.store, app: shown.app)
        file = nil
    }

    /// Reads the selected folder's files again, off the main thread. Only the newest read is used.
    func reloadFolder() {
        guard let path = sidebar?.folderPath else { return }
        listingGeneration += 1
        let generation = listingGeneration
        Task {
            let listing = await Task.detached(priority: .userInitiated) { FolderScanner.listing(of: path) }.value
            listingCache[path] = listing
            guard generation == listingGeneration, sidebar?.folderPath == path else { return }
            if listing != folderListing { folderListing = listing }
            // The shown file was deleted or moved meanwhile: close it without saving, which would bring it back.
            if let shown = file, PathResolver.canonicalPath(shown.path) == nil {
                shown.store.forgetFile()
                file = nil
            }
            if let selected = selectedFile, PathResolver.canonicalPath(selected) == nil {
                selectedFile = nil
            }
        }
    }

    /// Entering, leaving or switching folders: what the editor shows is saved before it is replaced.
    private func folderChanged(from old: String?) {
        let new = sidebar?.folderPath
        guard old != nil || new != nil else { return }
        if old == nil {
            // The note editor gives way to the folder's files.
            saveEditor()
            selectedNoteID = nil
        } else {
            closeFile()
        }
        folderListing = new.flatMap { listingCache[$0] }
        reloadFolder()
    }

    /// Shows an opened folder in the middle list and, when given, one of its files in the editor.
    func show(folder: String, file path: String?) {
        // Folders are not shown inside a workspace or in distraction-free mode.
        workspace = nil
        search = ""
        exitDistractionFree()
        sidebarVisible = true
        if sidebar == .folder(folder) {
            reloadFolder()
        } else {
            sidebar = .folder(folder)
        }
        if let path { select(file: path) }
    }

    // MARK: Print / HTML

    func printNote() {
        guard selectedNote != nil, let web = editor.webView, let window = web.window else { return }
        editor.call("preparePrint")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            let info = NSPrintInfo.shared.copy() as! NSPrintInfo
            info.horizontalPagination = .fit
            info.verticalPagination = .automatic
            info.topMargin = 40
            info.bottomMargin = 40
            info.leftMargin = 40
            info.rightMargin = 40
            let op = web.printOperation(with: info)
            op.view?.frame = web.bounds
            op.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        }
    }

    func exportHTML() {
        guard let note = selectedNote, let web = editor.webView else { return }
        let attachments = store.attachmentsDir
        web.evaluateJavaScript("window.sumi.exportHTML()") { result, _ in
            guard var html = result as? String else { return }
            // Inline attachments so the file is self-contained.
            let re = try! NSRegularExpression(pattern: "sumi://attachment/([A-Za-z0-9._-]+)")
            for m in re.matches(in: html, range: NSRange(html.startIndex..., in: html)).reversed() {
                guard let whole = Range(m.range, in: html), let nameRange = Range(m.range(at: 1), in: html) else { continue }
                let file = attachments.appendingPathComponent(String(html[nameRange]))
                guard let data = try? Data(contentsOf: file) else { continue }
                let mime = UTType(filenameExtension: file.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
                html.replaceSubrange(whole, with: "data:\(mime);base64,\(data.base64EncodedString())")
            }
            let css = Bundle.main.resourceURL
                .flatMap { try? String(contentsOf: $0.appendingPathComponent("editor/editor.css"), encoding: .utf8) } ?? ""
            let title = note.displayTitle
                .replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            let page = """
            <!doctype html>
            <html><head><meta charset="utf-8"><title>\(title)</title>
            <style>\(css)
            html, body { height: auto; overflow: auto; } body { display: block; }
            .markdown-body { max-width: 820px; margin: 0 auto; padding: 40px 28px; } .copy-btn { display: none; }
            </style></head>
            <body><div class="markdown-body"><h1>\(title)</h1>\(html)</div></body></html>
            """
            let panel = NSSavePanel()
            panel.nameFieldStringValue = note.displayTitle.replacingOccurrences(of: "/", with: "-") + ".html"
            guard panel.runModal() == .OK, let url = panel.url else { return }
            try? page.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    // MARK: History

    func recordHistory(from old: String?, to new: String?) {
        if navigating {
            navigating = false
            return
        }
        guard let old, old != new, store.notes[old] != nil else { return }
        back.append(old)
        if back.count > 100 { back.removeFirst() }
        forward.removeAll()
    }

    private func navigate(back goBack: Bool) {
        while let id = goBack ? back.popLast() : forward.popLast() {
            guard store.notes[id] != nil, id != selectedNoteID else { continue }
            if let cur = selectedNoteID {
                if goBack { forward.append(cur) } else { back.append(cur) }
            }
            navigating = true
            if !currentList().contains(where: { $0.id == id }) {
                search = ""
                sidebar = store.notes[id]?.trashed == true ? .trash : .all
            }
            selectedNoteID = id
            return
        }
    }

    // MARK: Focus

    func focusSearch() {
        exitDistractionFree()
        // Notes are searched; a folder's list has no search field. The note list appears first.
        if sidebar?.folderPath != nil {
            sidebar = .all
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self.searchFocusRequest += 1 }
        } else {
            searchFocusRequest += 1
        }
    }

    func focusList() {
        exitDistractionFree()
        listFocusRequest += 1
    }

    // MARK: Telescope

    func showTelescope(_ mode: TelescopeMode) {
        if telescope == nil { telescopeFromEditor = editing.editor.hasFocus }
        telescopePath = []
        telescopeResume = nil
        telescope = mode
    }

    /// Closes Telescope and runs what was chosen on `page`, which may open another page.
    func leaveTelescope(_ page: TelescopePage, for action: () -> Void) {
        let path = telescopePath, fromEditor = telescopeFromEditor
        closeTelescope()
        action()
        if telescope == page.mode {
            telescope = nil
        } else if telescope != nil {
            telescopePath = path + [page]
            telescopeFromEditor = fromEditor
        }
    }

    /// Esc: back to the page this one was opened from, or closed when there is none.
    func telescopeBack() {
        guard let page = telescopePath.popLast() else { return closeTelescope() }
        telescopeResume = page
        telescope = page.mode
    }

    func toggleTelescope(_ mode: TelescopeMode) {
        if telescope != nil { closeTelescope() } else { showTelescope(mode) }
    }

    func closeTelescope(restoreFocus: Bool = true) {
        telescope = nil
        telescopePath = []
        telescopeResume = nil
        if restoreFocus, telescopeFromEditor {
            DispatchQueue.main.async {
                // The chosen item may have opened another page, which needs the keyboard itself.
                if self.telescope == nil { self.editing.editor.focus() }
            }
        }
    }

    // MARK: Templates

    func chooseTemplate() {
        guard !store.templates.isEmpty else {
            NSSound.beep()
            return
        }
        showTelescope(.templates)
    }

    func applyTemplate(_ templateID: String) {
        // An empty note is filled in place; otherwise the template makes a new note.
        var target = selectedNote
        if let n = target, n.trashed || n.bookId == store.templatesBookID
            || !n.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            target = nil
        }
        if target == nil {
            newNote()
            if let id = selectedNoteID, store.notes[id]?.bookId == store.templatesBookID {
                store.update(id, touch: false) { $0.bookId = nil }
            }
        }
        guard let id = selectedNoteID else { return }
        editor.call("flush")
        store.applyTemplate(templateID, to: id)
        if !currentList().contains(where: { $0.id == id }) { open(noteID: id) }
        editorReloadToken += 1
        DispatchQueue.main.async { self.editor.focus() }
    }

    // MARK: Import / export

    func importMarkdown() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        // Sumi is a Markdown editor: only .md, .markdown and .mdown files are imported.
        panel.allowedContentTypes = CLIProtocol.markdownExtensions.sorted().compactMap { UTType(filenameExtension: $0) }
        guard panel.runModal() == .OK else { return }
        var bookId: String?
        if case .book(let id) = sidebar { bookId = id }
        var last: String?
        for url in panel.urls where CLIProtocol.markdownExtensions.contains(url.pathExtension.lowercased()) {
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
            last = store.createNote(title: url.deletingPathExtension().lastPathComponent, body: text, bookId: bookId)
        }
        if let last { open(noteID: last) }
    }

    func exportSelected() {
        editor.call("flush")
        guard let id = selectedNoteID, let note = store.notes[id] else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = note.displayTitle.replacingOccurrences(of: "/", with: "-") + ".md"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let body = store.notes[id]?.body ?? note.body
        try? body.write(to: url, atomically: true, encoding: .utf8)
    }
}

/// Switches the keyboard input source to an ASCII one (used when Vim returns to normal mode).
enum InputSource {
    static func selectASCII() {
        if let current = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
           let ptr = TISGetInputSourceProperty(current, kTISPropertyInputSourceIsASCIICapable) {
            let capable = Unmanaged<CFBoolean>.fromOpaque(ptr).takeUnretainedValue()
            if CFBooleanGetValue(capable) { return }
        }
        if let ascii = TISCopyCurrentASCIICapableKeyboardInputSource()?.takeRetainedValue(),
           TISSelectInputSource(ascii) == noErr {
            return
        }
        if let layout = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue() {
            TISSelectInputSource(layout)
        }
    }
}

/// System-wide ⌘⇧C for Quick Note (opt-in).
@MainActor
final class GlobalHotKey {
    static let shared = GlobalHotKey()
    private var ref: EventHotKeyRef?
    private var handler: (() -> Void)?
    private var installed = false

    func set(enabled: Bool, combo: KeyCombo, handler: @escaping () -> Void) {
        if let ref {
            UnregisterEventHotKey(ref)
            self.ref = nil
        }
        guard enabled else { return }
        self.handler = handler
        if !installed {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                DispatchQueue.main.async { GlobalHotKey.shared.handler?() }
                return noErr
            }, 1, &spec, nil, nil)
            installed = true
        }
        let id = EventHotKeyID(signature: OSType(0x53554D49), id: 1)
        guard let code = combo.keyCode else { return }
        var mods = 0
        if combo.mods & 1 != 0 { mods |= cmdKey }
        if combo.mods & 2 != 0 { mods |= controlKey }
        if combo.mods & 4 != 0 { mods |= optionKey }
        if combo.mods & 8 != 0 { mods |= shiftKey }
        RegisterEventHotKey(UInt32(code), UInt32(mods), id, GetApplicationEventTarget(), 0, &ref)
    }
}
