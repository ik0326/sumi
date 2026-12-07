import AppKit
import Foundation

// No `!`, `try!`, fatalError or precondition in this target: their crash messages carry source paths,
// which scripts/release.sh refuses to ship.

let usage = """
Usage:
  sumi [options] [path ...]     Open files and folders in Sumi (no path: bring Sumi to the front)
  sumi config                   List the settings
  sumi config <name>            Show one setting
  sumi config <name> <value>    Change a setting
  sumi config <name> --reset    Restore its default

Options:
  -n, --new-window   Open a new window even if the path is already open
  -w, --wait         Wait until the opened windows are closed
  -h, --help         Show this help
  -v, --version      Show the version of Sumi

Only Markdown files (.md, .markdown, .mdown) are opened.
One that does not exist yet is created.
"""

final class Box<Value>: @unchecked Sendable {
    var value: Value
    init(_ value: Value) { self.value = value }
}

func warn(_ message: String) {
    FileHandle.standardError.write(Data("sumi: \(message)\n".utf8))
}

func fail(_ message: String, code: Int32 = 1) -> Never {
    warn(message)
    exit(code)
}

/// The path the app and this command compare: links resolved, `/private` kept.
func canonical(_ url: URL) -> String {
    PathResolver.canonicalPath(url.path) ?? url.standardizedFileURL.path
}

/// The Sumi.app this command is part of (…/Sumi.app/Contents/Helpers/sumi), or SUMI_APP.
func appURL() -> URL? {
    if let path = ProcessInfo.processInfo.environment["SUMI_APP"] {
        return URL(fileURLWithPath: canonical(URL(fileURLWithPath: path)), isDirectory: true)
    }
    guard let executable = Bundle.main.executableURL else { return nil }
    let app = URL(fileURLWithPath: canonical(executable))
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return app.pathExtension == "app" ? app : nil
}

func requireApp() -> URL {
    guard let app = appURL() else {
        fail("cannot find Sumi.app\n"
             + "Install it from Sumi › Install 'sumi' Command in PATH, or link to Sumi.app/Contents/Helpers/sumi.")
    }
    return app
}

/// NSWorkspace hands URLs to whichever copy with this bundle ID is already running, not to `app`.
/// So refuse when another copy runs: its windows would not be the ones this command expects.
func refuseOtherRunningCopies(of app: URL) {
    let expected = canonical(app)
    for running in NSRunningApplication.runningApplications(withBundleIdentifier: CLIProtocol.bundleID) {
        guard let bundle = running.bundleURL, !running.isTerminated else { continue }
        let path = canonical(bundle)
        if path != expected {
            fail("another copy of Sumi is running (\(path)). Quit it, or use the sumi command of that copy.")
        }
    }
}

func version(of app: URL) -> String {
    Bundle(url: app)?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
}

/// Runs the main run loop (and so the main queue) until `done` is true, or until `timeout` seconds pass.
/// Returns false on timeout.
@discardableResult
func spin(timeout: TimeInterval? = nil, until done: () -> Bool) -> Bool {
    let deadline = timeout.map { Date(timeIntervalSinceNow: $0) }
    while !done() {
        if let deadline, Date() >= deadline { return false }
        _ = RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.1))
    }
    return true
}

/// Opens `urls` in the app, launching it if needed; with no URLs, just brings it to the front.
/// Returns the app process that took the request.
func send(_ urls: [URL], to app: URL) -> NSRunningApplication? {
    let configuration = NSWorkspace.OpenConfiguration()
    // Activating through Launch Services brings every Sumi window forward. With paths, the app
    // activates itself once the window is open, so only that window comes to the front.
    configuration.activates = urls.isEmpty
    // Development: a launched app uses the same scratch library as this shell (see LibraryStore.localRoot).
    let environment = ProcessInfo.processInfo.environment
    configuration.environment = ["SUMI_LOCAL_ROOT", "SUMI_CLOUD_ROOT"].reduce(into: [:]) { $0[$1] = environment[$1] }
    let result = Box<(done: Bool, app: NSRunningApplication?, error: Error?)>((false, nil, nil))
    let completion: @Sendable (NSRunningApplication?, Error?) -> Void = { running, error in
        DispatchQueue.main.async { result.value = (true, running, error) }
    }
    if urls.isEmpty {
        NSWorkspace.shared.openApplication(at: app, configuration: configuration, completionHandler: completion)
    } else {
        NSWorkspace.shared.open(urls, withApplicationAt: app, configuration: configuration, completionHandler: completion)
    }
    guard spin(timeout: 30, until: { result.value.done }) else { fail("Sumi did not respond") }
    if let error = result.value.error { fail(error.localizedDescription) }
    return result.value.app
}

/// Waits for the app to report that the windows opened with these tokens closed,
/// or for the app process that opened them to quit.
final class Waiter: @unchecked Sendable {
    private var pending: Set<String>
    private var observer: NSObjectProtocol?

    init(_ tokens: Set<String>) {
        pending = tokens
        observer = DistributedNotificationCenter.default().addObserver(
            forName: CLIProtocol.windowClosed, object: nil, queue: .main) { [unowned self] note in
            if let token = note.object as? String { self.pending.remove(token) }
        }
    }

    /// `process`: the app that took the request. When NSWorkspace did not say, any running copy at `app` will do.
    func wait(for process: NSRunningApplication?, app: URL) {
        let expected = canonical(app)
        func quit() -> Bool {
            if let process { return process.isTerminated }
            return !NSRunningApplication.runningApplications(withBundleIdentifier: CLIProtocol.bundleID).contains {
                !$0.isTerminated && $0.bundleURL.map(canonical) == expected
            }
        }
        spin { pending.isEmpty || quit() }
        if let observer { DistributedNotificationCenter.default().removeObserver(observer) }
    }
}

func runConfig(_ args: [String]) -> Never {
    let domain = CLIProtocol.bundleID as CFString

    func current(_ setting: Setting) -> SettingValue {
        setting.value(fromPlist: CFPreferencesCopyAppValue(setting.key as CFString, domain)) ?? setting.defaultValue
    }

    func setting(_ name: String) -> Setting {
        guard let setting = SettingsSchema.named(name) else {
            fail("unknown setting: \(name)\nRun `sumi config` to list them.", code: 2)
        }
        return setting
    }

    switch args.count {
    case 0:
        let rows = SettingsSchema.all.map { (name: $0.name, value: current($0).display, choices: $0.choicesText) }
        let nameWidth = rows.map(\.name.count).max() ?? 0
        let valueWidth = rows.map(\.value.count).max() ?? 0
        for row in rows {
            let name = row.name.padding(toLength: nameWidth, withPad: " ", startingAt: 0)
            let value = row.value.padding(toLength: valueWidth, withPad: " ", startingAt: 0)
            print("\(name)  \(value)    (\(row.choices))")
        }
    case 1:
        print(current(setting(args[0])).display)
    case 2:
        let setting = setting(args[0])
        var value: SettingValue?
        if args[1] != "--reset" {
            do {
                value = try setting.parse(args[1])
            } catch {
                fail("\(error)\nAllowed: \(setting.choicesText)", code: 2)
            }
        }
        CFPreferencesSetAppValue(setting.key as CFString, value.map { $0.plist as AnyObject }, domain)
        if setting.key == "appLanguage" {
            // What AppLanguage.set does in the app: the language Sumi starts in.
            let code = value?.display ?? "system"
            CFPreferencesSetAppValue("AppleLanguages" as CFString, code == "system" ? nil : [code] as AnyObject, domain)
        }
        guard CFPreferencesAppSynchronize(domain) else { fail("could not save the setting") }
        DistributedNotificationCenter.default().postNotificationName(
            CLIProtocol.settingsChanged, object: setting.key, userInfo: nil, deliverImmediately: true)
        if let note = setting.note { print(note) }
    default:
        fail("usage: sumi config [<name> [<value> | --reset]]", code: 2)
    }
    exit(0)
}

func main() -> Never {
    let args = Array(CommandLine.arguments.dropFirst())
    if args.first == "config" { runConfig(Array(args.dropFirst())) }

    var newWindow = false, wait = false, onlyPaths = false
    var paths: [String] = []
    let shortFlags: Set<Character> = ["n", "w", "h", "v"]
    for arg in args {
        if onlyPaths || !arg.hasPrefix("-") || arg == "-" {
            paths.append(arg)
            continue
        }
        // `-nw` is `-n -w`; every letter must be a known flag.
        var options = [arg]
        if !arg.hasPrefix("--"), arg.count > 2 {
            let letters = arg.dropFirst()
            guard letters.allSatisfy(shortFlags.contains) else { fail("unknown option: \(arg)\n\n\(usage)", code: 2) }
            options = letters.map { "-\($0)" }
        }
        for option in options {
            switch option {
            case "--": onlyPaths = true
            case "-n", "--new-window": newWindow = true
            case "-w", "--wait": wait = true
            case "-h", "--help":
                print(usage)
                exit(0)
            case "-v", "--version":
                print(version(of: requireApp()))
                exit(0)
            default:
                fail("unknown option: \(arg)\n\n\(usage)", code: 2)
            }
        }
    }
    let app = requireApp()
    // Before any file is created or anything is sent.
    refuseOtherRunningCopies(of: app)

    var status: Int32 = 0
    var urls: [URL] = []
    var tokens = Set<String>()
    let cwd = FileManager.default.currentDirectoryPath
    for path in paths {
        var url: URL
        switch PathResolver.resolve(path, cwd: cwd) {
        case .file(let found), .folder(let found):
            url = found
        case .create(let new):
            url = new
            let descriptor = open(new.path, O_WRONLY | O_CREAT | O_EXCL, 0o644)
            let error = errno
            if descriptor >= 0 {
                close(descriptor)
            } else if error == EEXIST {
                // It appeared meanwhile: open it as it is.
                switch PathResolver.resolve(new.path, cwd: cwd) {
                case .file(let found), .folder(let found): url = found
                case .unsupported:
                    warn("not a file or folder: \(path)")
                    status = 1
                    continue
                case .notMarkdown:
                    warn("not a Markdown file: \(path)")
                    status = 1
                    continue
                case .create, .missing:
                    warn("no such file or directory: \(path)")
                    status = 1
                    continue
                }
            } else {
                warn("cannot create \(new.path): \(String(cString: strerror(error)))")
                status = 1
                continue
            }
        case .missing(let typed):
            warn("no such file or directory: \(typed)")
            status = 1
            continue
        case .unsupported(let typed):
            warn("not a file or folder: \(typed)")
            status = 1
            continue
        case .notMarkdown(let typed):
            warn("not a Markdown file: \(typed)")
            status = 1
            continue
        }
        // A waited-for window is always a new one, so its closing can be told apart.
        let token = wait ? UUID().uuidString : nil
        let instance = token ?? (newWindow ? UUID().uuidString : WindowTarget.mainInstance)
        guard let request = CLIProtocol.openURL(path: url.path, instance: instance, wait: token) else {
            warn("cannot open \(path)")
            status = 1
            continue
        }
        if let token { tokens.insert(token) }
        urls.append(request)
    }
    if urls.isEmpty && !paths.isEmpty { exit(status) }

    let waiter = tokens.isEmpty ? nil : Waiter(tokens)
    let process = send(urls, to: app)
    waiter?.wait(for: process, app: app)
    exit(status)
}

main()
