import AppKit
import SwiftUI

/// The app's side of the `sumi` command.
@MainActor
enum CommandLineBridge {
    private static var observer: NSObjectProtocol?

    /// Picks up settings changed by `sumi config` while the app runs.
    static func start() {
        guard observer == nil else { return }
        observer = DistributedNotificationCenter.default().addObserver(
            forName: CLIProtocol.settingsChanged, object: nil, queue: .main) { note in
            guard let key = note.object as? String else { return }
            MainActor.assumeIsolated { reload(key) }
        }
    }

    /// Re-reads one setting from disk and sets it again, so `@AppStorage` views see the change.
    static func reload(_ key: String) {
        guard SettingsSchema.all.contains(where: { $0.key == key }) else { return }
        let app = kCFPreferencesCurrentApplication
        CFPreferencesAppSynchronize(app)
        if let value = CFPreferencesCopyAppValue(key as CFString, app) {
            UserDefaults.standard.set(value, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    /// Tells a waiting `sumi -w` that its window closed.
    static func windowClosed(_ target: WindowTarget) {
        guard let token = target.waitToken else { return }
        DistributedNotificationCenter.default().postNotificationName(
            CLIProtocol.windowClosed, object: token, userInfo: nil, deliverImmediately: true)
    }
}

/// Closes a window that was restored without its value (e.g. one saved by an older version).
struct DismissOnAppear: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View { Color.clear.onAppear { dismiss() } }
}
