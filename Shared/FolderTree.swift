import Foundation

/// A row of the sidebar's folder tree.
struct FolderRow: Hashable, Sendable {
    let path: String
    let depth: Int
    /// True when the folder has subfolders to show (a disclosure triangle).
    let hasChildren: Bool
    var name: String { (path as NSString).lastPathComponent }
}

extension FolderScanner {
    /// Only the folders of a scan, each of which holds Markdown files somewhere below; files are left out.
    /// A folder without subfolders keeps an empty `children` array.
    static func folders(of nodes: [FolderNode]) -> [FolderNode] {
        nodes.filter(\.isFolder).map { node in
            var folder = node
            folder.children = folders(of: node.children ?? [])
            return folder
        }
    }

    /// The rows for `nodes` (folders only, see `folders(of:)`): each folder, followed by its subfolders'
    /// rows when its path is in `expanded`.
    static func rows(_ nodes: [FolderNode], expanded: Set<String>, depth: Int = 0) -> [FolderRow] {
        nodes.flatMap { node -> [FolderRow] in
            let children = node.children ?? []
            let row = FolderRow(path: node.url.path, depth: depth, hasChildren: !children.isEmpty)
            guard !children.isEmpty, expanded.contains(row.path) else { return [row] }
            return [row] + rows(children, expanded: expanded, depth: depth + 1)
        }
    }
}
