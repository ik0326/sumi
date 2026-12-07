import Foundation

enum SettingValue: Equatable {
    case bool(Bool)
    case number(Double)
    case text(String)

    /// What is stored in UserDefaults.
    var plist: Any {
        switch self {
        case .bool(let value): value
        case .number(let value): value
        case .text(let value): value
        }
    }

    var display: String {
        switch self {
        case .bool(let value): value ? "on" : "off"
        case .number(let value): value == value.rounded() ? String(Int(value)) : String(value)
        case .text(let value): value
        }
    }
}

struct SettingError: Error, Equatable, CustomStringConvertible {
    let description: String
}

/// One setting `sumi config` can read and change.
struct Setting {
    enum Kind: Equatable {
        case bool
        case number(ClosedRange<Double>)
        case choice([String])
    }

    /// The name used on the command line.
    let name: String
    /// The UserDefaults key the app reads (`@AppStorage`).
    let key: String
    let kind: Kind
    let defaultValue: SettingValue
    /// Printed after the value changes.
    var note: String?

    var choicesText: String {
        switch kind {
        case .bool: "on | off"
        case .number(let range): "\(Int(range.lowerBound))–\(Int(range.upperBound))"
        case .choice(let values): values.joined(separator: " | ")
        }
    }

    func parse(_ raw: String) throws -> SettingValue {
        switch kind {
        case .bool:
            switch raw.lowercased() {
            case "on", "true", "1", "yes": return .bool(true)
            case "off", "false", "0", "no": return .bool(false)
            default: throw SettingError(description: "\(name) must be on or off, not \(raw)")
            }
        case .number(let range):
            guard let number = Double(raw), range.contains(number) else {
                throw SettingError(description: "\(name) must be a number from \(choicesText), not \(raw)")
            }
            return .number(number)
        case .choice(let values):
            guard values.contains(raw) else { throw SettingError(description: "\(name) cannot be \(raw)") }
            return .text(raw)
        }
    }

    /// The stored value, or nil when nothing (or something of another type) is stored.
    func value(fromPlist plist: Any?) -> SettingValue? {
        switch kind {
        case .bool: (plist as? NSNumber).map { .bool($0.boolValue) }
        case .number: (plist as? NSNumber).map { .number($0.doubleValue) }
        case .choice: (plist as? String).map { .text($0) }
        }
    }
}

enum SettingsSchema {
    /// Editor theme ids; must match Sumi/Resources/editor/themes.json (checked by a test).
    static let themes = ["default", "solarized", "nord", "gruvbox", "sepia", "github", "one", "dracula",
                         "tokyonight", "catppuccin", "rosepine"]

    static let all: [Setting] = [
        Setting(name: "language", key: "appLanguage", kind: .choice(["system", "en", "ja"]), defaultValue: .text("system"),
                note: "The language changes the next time Sumi starts."),
        Setting(name: "appearance", key: "appTheme", kind: .choice(["system", "light", "dark"]), defaultValue: .text("system")),
        Setting(name: "theme", key: "editorTheme", kind: .choice(themes), defaultValue: .text("default")),
        Setting(name: "font-size", key: "fontSize", kind: .number(10...28), defaultValue: .number(14)),
        Setting(name: "line-numbers", key: "lineNumbers", kind: .bool, defaultValue: .bool(false)),
        Setting(name: "line-wrap", key: "lineWrap", kind: .bool, defaultValue: .bool(true)),
        Setting(name: "readable-width", key: "readableWidth", kind: .bool, defaultValue: .bool(false)),
        Setting(name: "selection-toolbar", key: "selectionToolbar", kind: .bool, defaultValue: .bool(true)),
        Setting(name: "vim", key: "vimEnabled", kind: .bool, defaultValue: .bool(false)),
        Setting(name: "vim-ime-switch", key: "imeSwitch", kind: .bool, defaultValue: .bool(true)),
        Setting(name: "vim-clipboard", key: "vimClipboard", kind: .bool, defaultValue: .bool(true)),
        Setting(name: "quick-note-hotkey", key: "quickNoteHotkey", kind: .bool, defaultValue: .bool(false)),
        Setting(name: "show-finished", key: "showFinished", kind: .bool, defaultValue: .bool(false)),
        Setting(name: "ai-completion", key: "aiInlineCompletion", kind: .bool, defaultValue: .bool(false)),
    ]

    static func named(_ name: String) -> Setting? { all.first { $0.name == name } }
}
