import Foundation

struct RecentEntry: Codable, Hashable, Identifiable {
    let path: String
    let isFolder: Bool
    var id: String { path }
    var name: String { (path as NSString).lastPathComponent }
}

/// Files and folders opened from outside the library, newest first.
struct RecentList: Equatable {
    static let limit = 20
    private(set) var entries: [RecentEntry] = []

    init() {}

    /// Reads what `data` wrote; anything unreadable gives an empty list.
    init(data: Data?) {
        guard let data, let entries = try? JSONDecoder().decode([RecentEntry].self, from: data) else { return }
        self.entries = Array(entries.prefix(Self.limit))
    }

    var data: Data? { try? JSONEncoder().encode(entries) }

    mutating func add(path: String, isFolder: Bool) {
        entries.removeAll { $0.path == path }
        entries.insert(RecentEntry(path: path, isFolder: isFolder), at: 0)
        if entries.count > Self.limit { entries.removeLast(entries.count - Self.limit) }
    }

    mutating func clear() { entries = [] }

    /// The entries whose path still exists.
    func existing(_ exists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }) -> [RecentEntry] {
        entries.filter { exists($0.path) }
    }
}
