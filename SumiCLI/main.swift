import AppKit
import Foundation

// No `!`, `try!`, fatalError or precondition in this target: their crash messages carry source paths,
// which scripts/release.sh refuses to ship.

let usage = """
Usage:
  sumi [path ...]               Open files and folders in Sumi (no path: bring Sumi to the front)
  sumi config                   List the settings
  sumi config <name>            Show one setting
  sumi config <name> <value>    Change a setting
  sumi config <name> --reset    Restore its default
  sumi -h, --help               Show this help
  sumi -v, --version            Show the version of Sumi

A folder is added to the Folders section of Sumi's sidebar; a file opens there, under its folder.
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
/// So refuse when another copy runs: the paths would open in that copy instead.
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
func send(_ urls: [URL], to app: URL) {
    let configuration = NSWorkspace.OpenConfiguration()
    // Activating through Launch Services brings every Sumi window forward. With paths, the app
    // activates itself once the main window shows them, so only that window comes to the front.
    configuration.activates = urls.isEmpty
    // Development: a launched app uses the same scratch library as this shell (see LibraryStore.localRoot).
    let environment = ProcessInfo.processInfo.environment
    configuration.environment = ["SUMI_LOCAL_ROOT", "SUMI_CLOUD_ROOT"].reduce(into: [:]) { $0[$1] = environment[$1] }
    let result = Box<(done: Bool, error: Error?)>((false, nil))
    let completion: @Sendable (NSRunningApplication?, Error?) -> Void = { _, error in
        DispatchQueue.main.async { result.value = (true, error) }
    }
    if urls.isEmpty {
        NSWorkspace.shared.openApplication(at: app, configuration: configuration, completionHandler: completion)
    } else {
        NSWorkspace.shared.open(urls, withApplicationAt: app, configuration: configuration, completionHandler: completion)
    }
    guard spin(timeout: 30, until: { result.value.done }) else { fail("Sumi did not respond") }
    if let error = result.value.error { fail(error.localizedDescription) }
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

    var onlyPaths = false
    var paths: [String] = []
    for arg in args {
        if onlyPaths || !arg.hasPrefix("-") || arg == "-" {
            paths.append(arg)
            continue
        }
        switch arg {
        case "--": onlyPaths = true
        case "-h", "--help":
            print(usage)
            exit(0)
        case "-v", "--version":
            print(version(of: requireApp()))
            exit(0)
        default:
            // -n and -w are gone since 0.11: everything opens in the main window.
            fail("unknown option: \(arg)\n\n\(usage)", code: 2)
        }
    }
    let app = requireApp()
    // Before any file is created or anything is sent.
    refuseOtherRunningCopies(of: app)

    var status: Int32 = 0
    var urls: [URL] = []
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
        guard let request = CLIProtocol.openURL(path: url.path) else {
            warn("cannot open \(path)")
            status = 1
            continue
        }
        urls.append(request)
    }
    if urls.isEmpty && !paths.isEmpty { exit(status) }

    send(urls, to: app)
    exit(status)
}

main()
