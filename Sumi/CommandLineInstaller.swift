import AppKit

/// Links /usr/local/bin/sumi to the command inside this copy of Sumi, or removes that link.
@MainActor
enum CommandLineInstaller {
    static let linkPath = "/usr/local/bin/sumi"
    static var helperPath: String { Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/sumi").path }

    private enum Outcome { case done, cancelled, failed }

    /// Where /usr/local/bin/sumi points, if it is a link.
    private static var linkTarget: String? { try? FileManager.default.destinationOfSymbolicLink(atPath: linkPath) }

    /// True when /usr/local/bin/sumi points to this copy of Sumi.
    static var isInstalled: Bool { linkTarget == helperPath }

    /// True when /usr/local/bin/sumi points to the command inside some copy of Sumi.
    private static var linksToSumi: Bool { linkTarget?.hasSuffix(".app/Contents/Helpers/sumi") == true }

    static func install() {
        let fm = FileManager.default
        let helper = helperPath
        guard fm.isExecutableFile(atPath: helper) else {
            return inform(L("The sumi command could not be installed."), L("The sumi command is missing from this copy of Sumi."))
        }
        // A quarantined app is run from a random, temporary path; a link to it would soon break.
        if Bundle.main.bundlePath.contains("/AppTranslocation/") {
            return inform(L("Move Sumi to the Applications folder first."),
                          L("macOS is running this copy of Sumi from a temporary location, so the command would stop working."))
        }
        if isInstalled {
            return inform(L("The sumi command is installed."), L("Open a new Terminal window and try sumi --help."))
        }
        if !linksToSumi, linkTarget != nil || fm.fileExists(atPath: linkPath) {
            guard confirmReplace(linkTarget ?? linkPath) else { return }
        }
        let outcome = link(helper) ? .done
            : asAdministrator("mkdir -p /usr/local/bin && ln -sfn \" & quoted form of \"\(escaped(helper))\" & \" \(linkPath)")
        switch outcome {
        case .done: inform(L("The sumi command is installed."), L("Open a new Terminal window and try sumi --help."))
        case .cancelled: break
        case .failed: inform(L("The sumi command could not be installed."), "")
        }
    }

    /// Removes /usr/local/bin/sumi, but only when it is Sumi's link: another program's `sumi` is left alone.
    static func uninstall() {
        guard linksToSumi else {
            return inform(L("The sumi command is not installed."), "")
        }
        let outcome = (try? FileManager.default.removeItem(atPath: linkPath)) != nil ? .done
            : asAdministrator("rm -f \(linkPath)")
        switch outcome {
        case .done: inform(L("The sumi command is uninstalled."), "")
        case .cancelled: break
        case .failed: inform(L("The sumi command could not be uninstalled."), "")
        }
    }

    private static func link(_ helper: String) -> Bool {
        let fm = FileManager.default
        do {
            try fm.createDirectory(atPath: "/usr/local/bin", withIntermediateDirectories: true)
            if linkTarget != nil || fm.fileExists(atPath: linkPath) {
                try fm.removeItem(atPath: linkPath)
            }
            try fm.createSymbolicLink(atPath: linkPath, withDestinationPath: helper)
            return true
        } catch {
            return false
        }
    }

    /// For use inside an AppleScript string literal.
    private static func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }

    /// Runs a shell command as an administrator; macOS asks for the password.
    /// `command` is the inside of an AppleScript string literal and may splice in `quoted form of`.
    private static func asAdministrator(_ command: String) -> Outcome {
        let source = "do shell script \"\(command)\" with administrator privileges"
        var error: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        guard let error else { return .done }
        // -128: the person clicked Cancel.
        return (error[NSAppleScript.errorNumber] as? Int) == -128 ? .cancelled : .failed
    }

    private static func confirmReplace(_ current: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = L("Replace the existing sumi command?")
        alert.informativeText = String(format: L("/usr/local/bin/sumi points to %@."), current)
        alert.addButton(withTitle: L("Replace"))
        alert.addButton(withTitle: L("Cancel"))
        return alert.runModal() == .alertFirstButtonReturn
    }

    private static func inform(_ title: String, _ detail: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.runModal()
    }
}
