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
    /// True when the folder held more than was looked at or listed.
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

    /// - Parameters:
    ///   - limit: the most Markdown files listed.
    ///   - entryLimit: the most folder entries looked at, so a scan of a big folder such as ~ stays short.
    ///   - home: its `Library` folder is skipped (other apps' data, and privacy prompts).
    static func scan(_ root: URL, limit: Int = 5000, entryLimit: Int = 50_000,
                     home: URL = FileManager.default.homeDirectoryForCurrentUser) -> FolderScan {
        var walk = Walk(limit: limit, entryLimit: entryLimit, home: PathResolver.canonicalPath(home.path))
        guard let nodes = walk.children(of: root) else { return FolderScan(failed: true) }
        walk.scan.nodes = nodes
        return walk.scan
    }

    private struct Walk {
        let limit: Int
        let entryLimit: Int
        let home: String?
        var scan = FolderScan()
        var examined = 0

        static let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey, .isRegularFileKey]

        /// Folders first (only those that contain Markdown files), then files; each in Finder's order.
        /// A folder's own files are listed before its subfolders are read, so they survive truncation.
        /// Hidden items and packages are skipped, and links to folders are not followed so a loop cannot occur.
        mutating func children(of folder: URL) -> [FolderNode]? {
            guard let items = try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: Self.keys, options: [.skipsHiddenFiles]) else { return nil }
            var sorted = items.sorted {
                $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
            }
            let budget = max(entryLimit - examined, 0)
            if sorted.count > budget {
                sorted = Array(sorted.prefix(budget))
                scan.truncated = true
            }
            examined += sorted.count

            var files: [FolderNode] = [], subfolders: [URL] = []
            for item in sorted {
                let values = try? item.resourceValues(forKeys: Set(Self.keys))
                if values?.isSymbolicLink == true {
                    // The target decides, not the link's name: listed only when it leads to a Markdown file.
                    guard Self.isRegularFile(following: item), CLIProtocol.isMarkdown(path: item.path) else { continue }
                } else if values?.isDirectory == true {
                    if values?.isPackage != true, !skippedFolders.contains(item.lastPathComponent), !isHomeLibrary(item) {
                        subfolders.append(item)
                    }
                    continue
                } else {
                    guard values?.isRegularFile == true, CLIProtocol.hasMarkdownExtension(item.path) else { continue }
                }
                if scan.files.count >= limit {
                    scan.truncated = true
                    break
                }
                scan.files.insert(item)
                files.append(FolderNode(url: item, isFolder: false, children: nil))
            }

            var folders: [FolderNode] = []
            for subfolder in subfolders {
                if scan.truncated { break }
                guard let inner = children(of: subfolder), !inner.isEmpty else { continue }
                folders.append(FolderNode(url: subfolder, isFolder: true, children: inner))
            }
            return folders + files
        }

        private func isHomeLibrary(_ item: URL) -> Bool {
            guard item.lastPathComponent == "Library", let home else { return false }
            return PathResolver.canonicalPath(item.deletingLastPathComponent().path) == home
        }

        /// True when the link leads to an existing regular file.
        private static func isRegularFile(following link: URL) -> Bool {
            var info = stat()
            return stat(link.path, &info) == 0 && (info.st_mode & S_IFMT) == S_IFREG
        }
    }
}
