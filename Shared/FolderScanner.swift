import Foundation

struct FolderNode: Identifiable, Hashable, Sendable {
    let url: URL
    let isFolder: Bool
    /// nil for files, so OutlineGroup shows them without a disclosure triangle.
    var children: [FolderNode]?
    var id: URL { url }
    var name: String { url.lastPathComponent }
}

struct FolderScan: Equatable, Sendable {
    var nodes: [FolderNode] = []
    /// Every Markdown file listed, at any depth.
    var files: Set<URL> = []
    /// True when the folder held more files than were listed.
    var truncated = false
    /// True when the folder itself could not be read.
    var failed = false

    /// README.md at the top of the folder.
    var readme: URL? {
        nodes.first { !$0.isFolder && $0.name.lowercased() == "readme.md" }?.url
    }
}

/// Lists the Markdown files in a folder, as a tree.
enum FolderScanner {
    static let skippedFolders: Set<String> = ["node_modules"]

    static func scan(_ root: URL, limit: Int = 5000) -> FolderScan {
        var scan = FolderScan()
        guard let nodes = children(of: root, limit: limit, into: &scan) else {
            return FolderScan(failed: true)
        }
        scan.nodes = nodes
        return scan
    }

    /// Folders first (only those that contain Markdown files), then files; each in Finder's order.
    /// Hidden items are skipped, and links to folders are not followed so a loop cannot occur.
    private static func children(of folder: URL, limit: Int, into scan: inout FolderScan) -> [FolderNode]? {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey]
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else { return nil }
        var folders: [FolderNode] = [], files: [FolderNode] = []
        let sorted = items.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        for item in sorted {
            if scan.truncated { break }
            let values = try? item.resourceValues(forKeys: Set(keys))
            if values?.isDirectory == true, values?.isSymbolicLink != true {
                guard !skippedFolders.contains(item.lastPathComponent),
                      let inner = children(of: item, limit: limit, into: &scan), !inner.isEmpty else { continue }
                folders.append(FolderNode(url: item, isFolder: true, children: inner))
            } else if CLIProtocol.markdownExtensions.contains(item.pathExtension.lowercased()) {
                if scan.files.count >= limit {
                    scan.truncated = true
                    break
                }
                scan.files.insert(item)
                files.append(FolderNode(url: item, isFolder: false, children: nil))
            }
        }
        return folders + files
    }
}
