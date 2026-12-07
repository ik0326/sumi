import Foundation
import Observation

/// Files and folders opened from outside the library, for File › Open Recent and Telescope.
@MainActor @Observable
final class RecentItems {
    static let shared = RecentItems()
    private static let key = "recentItems"

    private var list: RecentList

    private init() {
        list = RecentList(data: UserDefaults.standard.data(forKey: Self.key))
    }

    /// Newest first, leaving out anything that no longer exists.
    var entries: [RecentEntry] { list.existing() }

    func add(_ url: URL, isFolder: Bool) {
        list.add(path: url.path, isFolder: isFolder)
        save()
    }

    func clear() {
        list.clear()
        save()
    }

    func open(_ entry: RecentEntry) {
        FileOpener.shared.open([URL(fileURLWithPath: entry.path)])
    }

    private func save() {
        UserDefaults.standard.set(list.data, forKey: Self.key)
    }
}
