import Foundation

/// What the `sumi` command and the app agree on. Built into both.
enum CLIProtocol {
    static let bundleID = "local.sumi.Sumi"
    static let scheme = "sumi"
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
    }

    /// Characters left as they are in a query value. `&`, `=`, `+`, `?` and `#` are escaped so paths survive intact.
    private static let valueCharacters: CharacterSet = {
        var set = CharacterSet.urlQueryAllowed
        set.remove(charactersIn: "&=+?#%")
        return set
    }()

    /// `sumi://open?path=…`, or nil if no such URL can be built.
    static func openURL(path: String) -> URL? {
        guard let value = path.addingPercentEncoding(withAllowedCharacters: valueCharacters) else { return nil }
        var components = URLComponents()
        components.scheme = scheme
        components.host = "open"
        components.percentEncodedQuery = "path=" + value
        return components.url
    }

    /// nil unless `url` is a `sumi://open` URL with an absolute path. Other parameters are ignored
    /// (Sumi 0.10's command also sent `instance` and `wait`).
    static func parseOpen(_ url: URL) -> OpenRequest? {
        guard url.scheme == scheme, url.host == "open",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let path = items.first(where: { $0.name == "path" })?.value, path.hasPrefix("/") else { return nil }
        return OpenRequest(path: path)
    }
}
