import Foundation

enum PathTarget: Equatable {
    case file(URL)
    case folder(URL)
    /// Does not exist yet, but is a text file in an existing folder: `sumi` creates it.
    case create(URL)
    /// Neither exists nor can be created; carries the argument as typed.
    case missing(String)
}

enum PathResolver {
    /// Resolves a command-line argument against the working folder.
    static func resolve(_ argument: String, cwd: String, home: String = NSHomeDirectory()) -> PathTarget {
        var path = argument
        if path == "~" {
            path = home
        } else if path.hasPrefix("~/") {
            path = home + path.dropFirst(1)
        }
        let base = path.hasPrefix("/") ? URL(fileURLWithPath: path)
            : URL(fileURLWithPath: cwd, isDirectory: true).appendingPathComponent(path)
        let url = base.standardizedFileURL.resolvingSymlinksInPath()
        let fm = FileManager.default
        var isFolder: ObjCBool = false
        if fm.fileExists(atPath: url.path, isDirectory: &isFolder) {
            return isFolder.boolValue ? .folder(url) : .file(url)
        }
        var parentIsFolder: ObjCBool = false
        if CLIProtocol.creatableExtensions.contains(url.pathExtension.lowercased()),
           fm.fileExists(atPath: url.deletingLastPathComponent().path, isDirectory: &parentIsFolder),
           parentIsFolder.boolValue {
            return .create(url)
        }
        return .missing(argument)
    }
}
