import Foundation

/// What the `sumi` command and the app agree on. Built into both.
enum CLIProtocol {
    static let bundleID = "local.sumi.Sumi"
    static let scheme = "sumi"
    /// Posted by the app (object: the wait token) when a window opened with `sumi -w` closes.
    static let windowClosed = Notification.Name("local.sumi.Sumi.windowClosed")
    /// Posted by `sumi config` (object: the UserDefaults key) after it changes a setting.
    static let settingsChanged = Notification.Name("local.sumi.Sumi.settingsChanged")
    /// Sumi is Markdown-only: it opens, creates and lists only files with these extensions (any case).
    static let markdownExtensions: Set<String> = ["md", "markdown", "mdown"]

    /// Whether `path` is a Markdown file. The real file decides: an existing path is judged by its canonical
    /// path (every link resolved), so a link named `a.md` to `notes.txt` is not Markdown. A path that does
    /// not exist yet is judged by its own name.
    static func isMarkdown(path: String) -> Bool {
        hasMarkdownExtension(PathResolver.canonicalPath(path) ?? path)
    }

    /// Whether the name (the last part of `path`) has a Markdown extension. Looks only at the text.
    static func hasMarkdownExtension(_ path: String) -> Bool {
        markdownExtensions.contains((path as NSString).pathExtension.lowercased())
    }

    struct OpenRequest: Equatable {
        let path: String
        let instance: String
        let wait: String?
    }

    /// Characters left as they are in a query value. `&`, `=`, `+`, `?` and `#` are escaped so paths survive intact.
    private static let valueCharacters: CharacterSet = {
        var set = CharacterSet.urlQueryAllowed
        set.remove(charactersIn: "&=+?#%")
        return set
    }()

    /// `sumi://open?path=…&instance=…[&wait=…]`, or nil if no such URL can be built.
    /// Never a plain file URL: that would lose the instance and the wait token, and `sumi -w` would wait forever.
    static func openURL(path: String, instance: String, wait: String?) -> URL? {
        var items = [("path", path), ("instance", instance)]
        if let wait { items.append(("wait", wait)) }
        var components = URLComponents()
        components.scheme = scheme
        components.host = "open"
        components.percentEncodedQuery = items
            .map { "\($0.0)=\($0.1.addingPercentEncoding(withAllowedCharacters: valueCharacters) ?? "")" }
            .joined(separator: "&")
        return components.url
    }

    /// nil unless `url` is a `sumi://open` URL with an absolute path.
    static func parseOpen(_ url: URL) -> OpenRequest? {
        guard url.scheme == scheme, url.host == "open",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        guard let path = value("path"), path.hasPrefix("/") else { return nil }
        return OpenRequest(path: path, instance: value("instance") ?? WindowTarget.mainInstance, wait: value("wait"))
    }
}

/// The value a file or folder window is opened with.
/// Windows with equal values are the same window: `instance` is "main" unless a new window is wanted.
struct WindowTarget: Codable, Hashable {
    static let mainInstance = "main"
    var path: String
    var instance: String = WindowTarget.mainInstance
    /// Set when `sumi -w` waits for this window to close.
    var waitToken: String?

    var url: URL { URL(fileURLWithPath: path) }
}
