import Foundation

/// A Markdown file directly inside a folder, as the middle list shows it.
struct FolderFile: Identifiable, Equatable, Sendable {
    /// The folder's path joined with the file's name. A link keeps its own path; it is edited through its target.
    let path: String
    var modified: Date?
    /// The start of the text, as the note list shows it (see `MarkdownSnippet`).
    var snippet: String
    var id: String { path }
    var name: String { (path as NSString).lastPathComponent }
}

/// The Markdown files directly inside one folder.
struct FolderListing: Equatable, Sendable {
    var files: [FolderFile] = []
    /// True when the folder held more Markdown files than were listed.
    var truncated = false
    /// True when the folder itself could not be read (moved, deleted, or not allowed).
    var failed = false
}

/// The one-line start of a text that list rows show, for notes and files alike.
enum MarkdownSnippet {
    /// The first 240 characters, with Markdown marks and spaces trimmed from each line's ends,
    /// blank lines dropped, and the lines joined by spaces.
    static func make(_ text: String) -> String {
        text.prefix(240)
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "#>*-`| \t")) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// The start of a file as text: at most `bytes` bytes, read as UTF-8 (a character cut at the end
    /// becomes U+FFFD). Empty when the file cannot be read.
    static func head(of path: String, bytes: Int = 4096) -> String {
        guard let handle = FileHandle(forReadingAtPath: path) else { return "" }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: bytes) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }
}

extension FolderScanner {
    /// The Markdown files directly inside `folder` (not in its subfolders), by name as Finder sorts them.
    /// The same rules as `scan`: hidden files are left out, and a link is listed only when it leads to a
    /// Markdown file (its target decides, not its own name).
    /// - Parameter limit: the most files listed; when there are more, `truncated` is set.
    static func listing(of folder: String, limit: Int = 2000) -> FolderListing {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder) else {
            return FolderListing(failed: true)
        }
        var listing = FolderListing()
        let sorted = names
            .filter { !$0.hasPrefix(".") }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        for name in sorted {
            let path = (folder as NSString).appendingPathComponent(name)
            guard isMarkdownFile(path) else { continue }
            if listing.files.count >= limit {
                listing.truncated = true
                break
            }
            listing.files.append(FolderFile(path: path, modified: modificationDate(path),
                                            snippet: MarkdownSnippet.make(MarkdownSnippet.head(of: path))))
        }
        return listing
    }

    /// A regular file with a Markdown extension, or a link that leads to one.
    static func isMarkdownFile(_ path: String) -> Bool {
        var info = stat()
        guard lstat(path, &info) == 0 else { return false }
        switch info.st_mode & S_IFMT {
        case S_IFREG:
            return CLIProtocol.hasMarkdownExtension(path)
        case S_IFLNK:
            guard stat(path, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { return false }
            return CLIProtocol.isMarkdown(path: path)
        default:
            return false
        }
    }

    /// When the file (a link's target) was last changed.
    private static func modificationDate(_ path: String) -> Date? {
        var info = stat()
        guard stat(path, &info) == 0 else { return nil }
        let time = info.st_mtimespec
        return Date(timeIntervalSince1970: TimeInterval(time.tv_sec) + TimeInterval(time.tv_nsec) / 1_000_000_000)
    }
}
