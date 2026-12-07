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

    /// For each row, whether the tree line of each folder it is in goes on below it, outermost first:
    /// the last entry is the row's own parent (`true` draws ├─, `false` └─). One pass from the bottom.
    static func guides(for rows: [FolderRow]) -> [[Bool]] {
        var goesOn: [Bool] = []
        var result = [[Bool]](repeating: [], count: rows.count)
        for (index, row) in rows.enumerated().reversed() {
            if goesOn.count < row.depth { goesOn += Array(repeating: false, count: row.depth - goesOn.count) }
            result[index] = Array(goesOn.prefix(row.depth))
            // This row ends every deeper line, and continues its parent's.
            for level in row.depth..<goesOn.count { goesOn[level] = false }
            if row.depth > 0 { goesOn[row.depth - 1] = true }
        }
        return result
    }
}
