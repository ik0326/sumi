import Foundation

enum PathTarget: Equatable {
    case file(URL)
    case folder(URL)
    /// Does not exist yet, but is a Markdown file in an existing folder: `sumi` creates it.
    case create(URL)
    /// Neither exists nor can be created; carries the argument as typed.
    case missing(String)
    /// A file that is not Markdown (judged by its real file, or by its name when it does not exist yet),
    /// which Sumi neither opens nor creates; carries the argument as typed.
    case notMarkdown(String)
    /// Exists but is neither a regular file nor a folder (a device, FIFO or socket); carries the argument as typed.
    case unsupported(String)
}

enum PathResolver {
    /// The one spelling of an existing path that the app and `sumi` compare: every link resolved,
    /// `/private` kept (as Finder and the Open panel give it), no trailing slash. nil when it does not exist.
    static func canonicalPath(_ path: String) -> String? {
        guard let buffer = realpath(path, nil) else { return nil }
        defer { free(buffer) }
        return String(cString: buffer)
    }

    /// Whether the item at a canonical path (no links left) is a regular file or a folder. nil when it does not exist.
    /// Devices, FIFOs and sockets are neither: reading a FIFO would block.
    static func kind(ofCanonical path: String) -> (isRegularFile: Bool, isFolder: Bool)? {
        var info = stat()
        guard lstat(path, &info) == 0 else { return nil }
        let type = info.st_mode & S_IFMT
        return (type == S_IFREG, type == S_IFDIR)
    }

    /// Resolves a command-line argument against the working folder.
    /// `..` is applied to the text first (like `cd`), then links are resolved with realpath.
    static func resolve(_ argument: String, cwd: String, home: String = NSHomeDirectory()) -> PathTarget {
        var path = argument
        if path == "~" {
            path = home
        } else if path.hasPrefix("~/") {
            path = home + path.dropFirst(1)
        }
        // `a.md/` names a folder; for a file the shell says "Not a directory".
        let namesFolder = path.hasSuffix("/") || path.hasSuffix("/.")
        let base = path.hasPrefix("/") ? URL(fileURLWithPath: path)
            : URL(fileURLWithPath: cwd, isDirectory: true).appendingPathComponent(path)
        let typed = base.standardizedFileURL.path
        let fm = FileManager.default
        var isFolder: ObjCBool = false

        var info = stat()
        if lstat(typed, &info) == 0 {
            // Exists, at least as a link. A dangling link is missing, never created over.
            guard let real = canonicalPath(typed), let item = kind(ofCanonical: real) else {
                return .missing(argument)
            }
            if item.isFolder { return .folder(URL(fileURLWithPath: real, isDirectory: true)) }
            guard item.isRegularFile else { return .unsupported(argument) }
            if namesFolder { return .missing(argument) }
            guard CLIProtocol.hasMarkdownExtension(real) else { return .notMarkdown(argument) }
            return .file(URL(fileURLWithPath: real, isDirectory: false))
        }

        if namesFolder { return .missing(argument) }
        let name = (typed as NSString).lastPathComponent
        // A name with no extension is just missing; any other extension than Markdown is refused.
        if (name as NSString).pathExtension.isEmpty { return .missing(argument) }
        guard CLIProtocol.hasMarkdownExtension(name) else { return .notMarkdown(argument) }
        guard let parent = canonicalPath((typed as NSString).deletingLastPathComponent),
              fm.fileExists(atPath: parent, isDirectory: &isFolder), isFolder.boolValue else {
            return .missing(argument)
        }
        return .create(URL(fileURLWithPath: (parent as NSString).appendingPathComponent(name), isDirectory: false))
    }
}
