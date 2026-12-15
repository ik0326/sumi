import Foundation

/// What Tab offers after Vim's `:e`: folders (ending in `/`) and Markdown files, spelled the way the path was begun.
enum PathCompletion {
    static func candidates(for typed: String, cwd: String, home: String = NSHomeDirectory(), limit: Int = 200) -> [String] {
        if typed == "~" { return ["~/"] }
        let slash = typed.lastIndex(of: "/").map { typed.index(after: $0) } ?? typed.startIndex
        let folder = String(typed[..<slash]), prefix = String(typed[slash...])
        let path = folder.hasPrefix("~/") ? home + folder.dropFirst(1)
            : folder.hasPrefix("/") ? folder : cwd + "/" + folder
        let fm = FileManager.default
        let names = ((try? fm.contentsOfDirectory(atPath: path)) ?? [])
            .filter { $0.hasPrefix(".") == prefix.hasPrefix(".") }
            .filter { prefix.isEmpty || $0.range(of: prefix, options: [.anchored, .caseInsensitive]) != nil }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        var out: [String] = []
        for name in names where out.count < limit {
            var isFolder: ObjCBool = false
            guard fm.fileExists(atPath: (path as NSString).appendingPathComponent(name), isDirectory: &isFolder) else { continue }
            if isFolder.boolValue { out.append(folder + name + "/") } else if CLIProtocol.hasMarkdownExtension(name) { out.append(folder + name) }
        }
        return out
    }
}
