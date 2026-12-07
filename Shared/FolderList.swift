import Foundation

/// The folders opened in the sidebar, in the order they were added.
/// Paths are canonical (see `PathResolver.canonicalPath`); they are saved as an array of strings.
struct FolderList: Equatable {
    private(set) var paths: [String] = []

    init() {}

    /// Reads what `paths` saved. Anything that is not an absolute path, and repeats, are dropped.
    init(paths saved: [String]?) {
        for path in saved ?? [] { add(path) }
    }

    /// Adds `path` at the end unless it is listed already. Returns whether it was added.
    @discardableResult
    mutating func add(_ path: String) -> Bool {
        let path = Self.trimmed(path)
        guard path.hasPrefix("/"), !paths.contains(path) else { return false }
        paths.append(path)
        return true
    }

    mutating func remove(_ path: String) {
        let path = Self.trimmed(path)
        paths.removeAll { $0 == path }
    }

    func contains(_ path: String) -> Bool {
        paths.contains(Self.trimmed(path))
    }

    /// The listed folder that is `path` or holds it, the closest one when several do; nil when none does.
    func owner(of path: String) -> String? {
        let path = Self.trimmed(path)
        return paths
            .filter { path == $0 || path.hasPrefix($0 == "/" ? "/" : $0 + "/") }
            .max { $0.count < $1.count }
    }

    /// No trailing slash, except for the root folder itself.
    private static func trimmed(_ path: String) -> String {
        var path = path
        while path.count > 1, path.hasSuffix("/") { path.removeLast() }
        return path
    }
}
