import AppKit
import Observation

/// The folders in the sidebar's Folders section. One list for the whole app, kept across launches.
@MainActor @Observable
final class OpenedFolders {
    static let shared = OpenedFolders()
    private static let key = "openedFolders"

    private(set) var list: FolderList { didSet { updateRows() } }
    /// Each opened folder's subfolders that hold Markdown files somewhere below, from its last scan.
    private(set) var trees: [String: [FolderNode]] = [:] { didSet { updateRows() } }
    /// The Markdown files in each opened folder's tree, for Telescope.
    private(set) var files: [String: Set<URL>] = [:]
    /// Opened folders that could not be read at their last scan: moved, deleted or not allowed.
    private(set) var unavailable: Set<String> = []
    /// Folders whose subfolders are shown (until the app quits).
    var expanded: Set<String> = [] { didSet { updateRows() } }
    /// Bumped per scan of a folder; only the newest scan's result is used, as an older one can finish last.
    @ObservationIgnored private var generations: [String: Int] = [:]
    /// When the last full rescan started, to skip the one on activation when it is this recent.
    @ObservationIgnored private var lastRescanAll: Date?
    /// Switching apps often should not read every opened folder's tree each time.
    static let activationRescanInterval: TimeInterval = 30

    private init() {
        list = FolderList(paths: UserDefaults.standard.stringArray(forKey: Self.key))
        updateRows()
        // Open Recent was replaced by this list in 0.11.
        UserDefaults.standard.removeObject(forKey: "recentItems")
        rescanAll()
    }

    var paths: [String] { list.paths }

    /// Every Markdown file in the opened folders' trees, once each: a folder opened inside another
    /// opened folder lists its files twice.
    var allFiles: [URL] {
        var byPath: [String: URL] = [:]
        for url in files.values.joined() { byPath[url.path] = url }
        return Array(byPath.values)
    }

    /// The rows of the Folders section: each opened folder, and its subfolders when it is expanded.
    /// Kept up to date when the list, a tree or `expanded` changes, so drawing and j / k don't rebuild them.
    private(set) var rows: [FolderRow] = []
    /// The tree lines of each row of `rows` (see `FolderScanner.guides(for:)`), at the same index.
    private(set) var guides: [[Bool]] = []

    private func updateRows() {
        let rows = list.paths.flatMap { root -> [FolderRow] in
            let tree = trees[root] ?? []
            let row = FolderRow(path: root, depth: 0, hasChildren: !tree.isEmpty)
            guard expanded.contains(root) else { return [row] }
            return [row] + FolderScanner.rows(tree, expanded: expanded, depth: 1)
        }
        guard rows != self.rows else { return }
        self.rows = rows
        guides = FolderScanner.guides(for: rows)
    }

    /// Makes the folder at `path` (canonical) selectable: inside an opened folder, the folders above it are
    /// expanded; otherwise it is added. The folder that holds it is read again either way.
    func open(_ path: String) {
        if let owner = list.owner(of: path) {
            expand(towards: path, from: owner)
            rescan(owner)
            return
        }
        list.add(path)
        save()
        rescan(path)
    }

    /// Takes a folder out of the sidebar. The folder and its files are not touched.
    func remove(_ path: String) {
        list.remove(path)
        save()
        trees[path] = nil
        files[path] = nil
        unavailable.remove(path)
        generations[path] = nil
        expanded = expanded.filter { $0 != path && !$0.hasPrefix(path + "/") }
    }

    func rescanAll() {
        lastRescanAll = Date()
        list.paths.forEach(rescan)
    }

    /// The rescan when the app becomes active: skipped if a full rescan started less than
    /// `activationRescanInterval` ago. Opening a folder still reads it at once.
    func rescanAllOnActivation() {
        if let last = lastRescanAll, Date().timeIntervalSince(last) < Self.activationRescanInterval { return }
        rescanAll()
    }

    /// Reads one opened folder again, off the main thread.
    func rescan(_ root: String) {
        let generation = (generations[root] ?? 0) + 1
        generations[root] = generation
        Task {
            let scan = await Task.detached(priority: .utility) {
                FolderScanner.scan(URL(fileURLWithPath: root, isDirectory: true))
            }.value
            guard generations[root] == generation, list.contains(root) else { return }
            trees[root] = FolderScanner.folders(of: scan.nodes)
            files[root] = scan.files
            if scan.failed { unavailable.insert(root) } else { unavailable.remove(root) }
        }
    }

    /// Expands the folders from `owner` down to the one holding `path`, so `path`'s row shows.
    private func expand(towards path: String, from owner: String) {
        var folder = (path as NSString).deletingLastPathComponent
        var opened = expanded
        while folder.count >= owner.count, folder.hasPrefix(owner) {
            opened.insert(folder)
            if folder == owner { break }
            folder = (folder as NSString).deletingLastPathComponent
        }
        expanded = opened
    }

    private func save() {
        UserDefaults.standard.set(list.paths, forKey: Self.key)
    }
}
