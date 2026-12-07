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
                     (git config --global core.editor "sumi -w")
  -h, --help         Show this help
  -v, --version      Show the version of Sumi

A Markdown or text file that does not exist yet is created.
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

/// The Sumi.app this command is part of (…/Sumi.app/Contents/Helpers/sumi), or SUMI_APP.
func appURL() -> URL? {
    if let path = ProcessInfo.processInfo.environment["SUMI_APP"] { return URL(fileURLWithPath: path) }
    guard let executable = Bundle.main.executableURL?.resolvingSymlinksInPath() else { return nil }
    let app = executable.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return app.pathExtension == "app" ? app : nil
}

func version(of app: URL) -> String {
    Bundle(url: app)?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
}

/// Runs the main run loop (and so the main queue) until `done` is true.
func spin(until done: () -> Bool) {
    while !done() {
        _ = RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.1))
    }
}

/// Opens `urls` in the app, launching it if needed; with no URLs, just brings it to the front.
func send(_ urls: [URL], to app: URL) {
    let configuration = NSWorkspace.OpenConfiguration()
    configuration.activates = true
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
    spin { result.value.done }
    if let error = result.value.error { fail(error.localizedDescription) }
}

/// Waits for the app to report that the windows opened with these tokens closed, or for the app to quit.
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

    func wait() {
        spin {
            pending.isEmpty || NSRunningApplication.runningApplications(withBundleIdentifier: CLIProtocol.bundleID).isEmpty
        }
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
        let width = SettingsSchema.all.map(\.name.count).max() ?? 0
        for setting in SettingsSchema.all {
            let name = setting.name.padding(toLength: width, withPad: " ", startingAt: 0)
            print("\(name)  \(current(setting).display)    (\(setting.choicesText))")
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
        CFPreferencesAppSynchronize(domain)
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
    for arg in args {
        if onlyPaths || !arg.hasPrefix("-") || arg == "-" {
            paths.append(arg)
            continue
        }
        switch arg {
        case "--": onlyPaths = true
        case "-n", "--new-window": newWindow = true
        case "-w", "--wait": wait = true
        case "-h", "--help":
            print(usage)
            exit(0)
        case "-v", "--version":
            guard let app = appURL() else { fail("cannot find Sumi.app") }
            print(version(of: app))
            exit(0)
        default:
            fail("unknown option: \(arg)\n\n\(usage)", code: 2)
        }
    }
    guard let app = appURL() else { fail("cannot find Sumi.app") }

    var status: Int32 = 0
    var urls: [URL] = []
    var tokens = Set<String>()
    let cwd = FileManager.default.currentDirectoryPath
    for path in paths {
        let url: URL
        switch PathResolver.resolve(path, cwd: cwd) {
        case .file(let found), .folder(let found):
            url = found
        case .create(let new):
            guard FileManager.default.createFile(atPath: new.path, contents: Data()) else {
                warn("cannot create \(new.path)")
                status = 1
                continue
            }
            url = new
        case .missing(let typed):
            warn("no such file or directory: \(typed)")
            status = 1
            continue
        }
        // A waited-for window is always a new one, so its closing can be told apart.
        let token = wait ? UUID().uuidString : nil
        if let token { tokens.insert(token) }
        let instance = token ?? (newWindow ? UUID().uuidString : WindowTarget.mainInstance)
        urls.append(CLIProtocol.openURL(path: url.path, instance: instance, wait: token))
    }
    if urls.isEmpty && !paths.isEmpty { exit(status) }

    let waiter = tokens.isEmpty ? nil : Waiter(tokens)
    send(urls, to: app)
    waiter?.wait()
    exit(status)
}

main()
