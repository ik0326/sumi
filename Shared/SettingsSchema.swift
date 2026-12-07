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
        // Int(exactly:) is nil for fractions, infinities, NaN and numbers too big for Int; none of them trap.
        case .number(let value): Int(exactly: value).map(String.init) ?? String(value)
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
        /// `wholeOnly`: the app's control steps by 1, so fractions are refused.
        case number(ClosedRange<Double>, wholeOnly: Bool = false)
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
        case .number(let range, _):
            "\(SettingValue.number(range.lowerBound).display)–\(SettingValue.number(range.upperBound).display)"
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
        case .number(let range, let wholeOnly):
            guard let number = Double(raw), range.contains(number) else {
                throw SettingError(description: "\(name) must be a number from \(choicesText), not \(raw)")
            }
            if wholeOnly, number != number.rounded() {
                throw SettingError(description: "\(name) must be a whole number from \(choicesText), not \(raw)")
            }
            return .number(number)
        case .choice(let values):
            // Every choice is lowercase.
            let choice = raw.lowercased()
            guard values.contains(choice) else { throw SettingError(description: "\(name) cannot be \(raw)") }
            return .text(choice)
        }
    }

    /// The stored value, or nil when nothing, something of another type, a value out of range or a string that is not
    /// one of the choices is stored
    /// (another tool may have written it), so the default is shown.
    func value(fromPlist plist: Any?) -> SettingValue? {
        guard let plist else { return nil }
        switch kind {
        case .bool:
            guard let number = plist as? NSNumber, number.doubleValue == 0 || number.doubleValue == 1 else { return nil }
            return .bool(number.doubleValue == 1)
        case .number(let range, _):
            guard let number = (plist as? NSNumber)?.doubleValue, number.isFinite, range.contains(number) else { return nil }
            return .number(number)
        case .choice(let values):
            guard let text = plist as? String, values.contains(text) else { return nil }
            return .text(text)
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
        Setting(name: "font-size", key: "fontSize", kind: .number(10...28, wholeOnly: true), defaultValue: .number(14)),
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
