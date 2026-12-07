import AppKit
import SwiftUI

/// The main window, so a file or folder opened from outside brings only that window forward.
@MainActor
enum MainWindow {
    private static weak var window: NSWindow?
    /// Set while the window is being opened again; it comes forward once it is shown.
    private static var raiseWhenShown = false

    /// Brings the main window to the front and makes Sumi active, opening the window again with `reopen`
    /// when it was closed. Activating the app brings its key window forward, not every window: only Launch
    /// Services activation (which the `sumi` command does not ask for when it opens paths) raises them all.
    static func bringForward(reopen: () -> Void) {
        // A hidden app's windows are not visible; showing them again puts them back where they were.
        if NSApp.isHidden { NSApp.unhide(nil) }
        if let window, window.isVisible || window.isMiniaturized {
            raise(window)
            return
        }
        raiseWhenShown = true
        reopen()
        // When the window was only hidden, it may already be back without being attached again.
        DispatchQueue.main.async {
            guard raiseWhenShown, let window, window.isVisible else { return }
            raiseWhenShown = false
            raise(window)
        }
    }

    /// Called by `MainWindowReader` when the main view is put in a window.
    static func attach(_ window: NSWindow) {
        self.window = window
        guard raiseWhenShown else { return }
        raiseWhenShown = false
        DispatchQueue.main.async { raise(window) }
    }

    private static func raise(_ window: NSWindow) {
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

/// Tells `MainWindow` which window holds the main view.
struct MainWindowReader: NSViewRepresentable {
    func makeNSView(context: Context) -> ReaderView { ReaderView() }

    func updateNSView(_ view: ReaderView, context: Context) {}

    final class ReaderView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { MainWindow.attach(window) }
        }
    }
}
