import Foundation

/// What a key sequence after the leader key does.
struct LeaderEntry: Equatable, Sendable {
    enum Action: Equatable, Sendable {
        /// One of the app's commands, by its id.
        case command(String)
        /// Keys for Vim, as on the right of a mapping. Only in the editor.
        case vim(String, remap: Bool)
    }

    /// One character each, or `<tab>` / `<cr>`.
    let keys: [String]
    let action: Action
    /// "n", "v" or "nv".
    var modes: String

    init(_ keys: [String], _ action: Action, modes: String = "nv") {
        self.keys = keys
        self.action = action
        self.modes = modes
    }
}

/// The leader key and its keys: the defaults, changed by the vimrc.
struct LeaderMap: Equatable, Sendable {
    /// nil when the vimrc gives the key itself another meaning.
    private(set) var leader: String? = " "
    private(set) var entries: [LeaderEntry] = []
    /// The vimrc without the lines about the leader, for the editor's Vim.
    private(set) var rest = ""

    // MARK: Defaults

    /// LazyVim's keys, for what Sumi has too (a note or file is a buffer here). A key LazyVim uses for something else
    /// in one of its groups is left free, and what only Sumi has is in groups LazyVim does not use (n is a single key
    /// there). `bd` closes a buffer in LazyVim, which is nothing here: it must not put a note in the Trash by habit.
    static let defaults: [LeaderEntry] = table.map { keys, id in LeaderEntry(keys.map(String.init), .command(id)) }
        + [LeaderEntry(["s", "b"], .vim("/", remap: false), modes: "n")]

    private static let table: [(String, String)] = [
        // Find files, buffers, grep, command history, explorer, scratch buffer, other buffer, split right, keymaps.
        (" ", "core:show-telescope"), (",", "core:show-telescope"), ("/", "core:find-global"), (":", "core:telescope-commands"),
        ("e", "view:toggle-sidebar"), ("E", "core:sidebar-focus"), (".", "application:quick-note"), ("`", "core:navigate-back"),
        ("|", "view:toggle-side-by-side"), ("?", "core:telescope-commands"),
        // file/find: fp is projects, fc the config.
        ("ff", "core:show-telescope"), ("fb", "core:show-telescope"), ("fr", "core:show-telescope"), ("fn", "core:new-note"),
        ("fe", "view:toggle-sidebar"), ("fE", "core:sidebar-focus"), ("fp", "core:telescope-notebooks"),
        ("fc", "application:settings"), ("fo", "core:open-file"), ("fs", "core:save-note"),
        // buffer
        ("bb", "core:navigate-back"), ("bf", "core:navigate-forward"), ("bj", "core:show-telescope"), ("bp", "core:pin-note-to-top"),
        // search: ss is symbols, su the undo tree.
        ("sg", "core:find-global"), ("sG", "core:find"), ("ss", "core:telescope-toc"), ("sk", "core:telescope-commands"),
        ("sC", "core:telescope-commands"), ("su", "core:show-revisions"), ("s#", "core:telescope-tags"), ("sx", "core:clear-tag-filter"),
        // windows
        ("wh", "core:focus-left"), ("wl", "editor:focus-mde"), ("wv", "view:toggle-side-by-side"), ("wm", "view:toggle-distraction-free"),
        // ui: um is render-markdown.
        ("uz", "view:toggle-distraction-free"), ("uZ", "view:toggle-distraction-free"), ("uw", "view:toggle-line-wrap"),
        ("ul", "view:toggle-line-numbers"), ("ub", "view:toggle-dark-mode"), ("um", "view:toggle-preview"),
        ("uW", "view:toggle-readable-width"), ("uo", "window:toggle-always-on-top"),
        // code: cs is symbols.
        ("cp", "view:toggle-preview"), ("cf", "table-editor:format-all"), ("ca", "ai:menu"), ("cr", "editor:focus-title"),
        ("cs", "core:telescope-toc"),
        // quit/session
        ("qq", "application:quit"),
        // ai: as CopilotChat (aa chat, aq quick chat, ap prompts).
        ("aa", "ai:ask"), ("aq", "ai:ask"), ("ap", "ai:menu"), ("as", "ai:summarize"), ("ak", "ai:keyPoints"), ("ai", "ai:improve"),
        ("ag", "ai:proofread"), ("ah", "ai:shorter"), ("ac", "ai:continueWriting"), ("ae", "ai:translateEN"), ("aj", "ai:translateJA"),
        ("at", "ai:title"), ("a#", "ai:tags"),
        // Only Sumi's
        ("nn", "core:new-note"), ("nT", "core:choose-template"), ("nq", "application:new-quick-note"), ("nb", "core:new-notebook"),
        ("na", "core:show-editor-action-menu"), ("nr", "editor:focus-title"), ("nt", "editor:focus-tags"),
        ("nm", "core:move-note"), ("np", "core:pin-note-to-top"), ("ny", "core:duplicate-note"),
        ("nl", "editor:copy-link"), ("nh", "core:show-revisions"), ("nd", "core:delete-note"),
        ("ne", "export-as-html:export"), ("nP", "export-print:print"),
        ("nsn", "editor:change-note-status-none"), ("nsa", "editor:change-note-status-active"),
        ("nsh", "editor:change-note-status-onhold"), ("nsc", "editor:change-note-status-completed"),
        ("nsd", "editor:change-note-status-dropped"),
        ("mb", "core:strong"), ("mi", "core:emphasize"), ("ms", "core:strikethrough"), ("mc", "core:toggle-inline-code"),
        ("mh", "core:toggle-inline-mark-tag"), ("ml", "core:insert-link"), ("mq", "core:toggle-blockquote"),
        ("mu", "core:toggle-bulleted-list"), ("mo", "core:toggle-numbered-list"), ("mt", "core:toggle-task-list"),
        ("m1", "core:toggle-heading-1"), ("m2", "core:toggle-heading-2"), ("m3", "core:toggle-heading-3"),
        ("il", "core:insert-link"), ("ic", "core:insert-code-block"), ("it", "core:insert-table"),
        ("ir", "core:insert-horizontal-rule"), ("in", "core:insert-alert-note"), ("ip", "core:insert-alert-tip"),
        ("ii", "core:insert-alert-important"), ("iw", "core:insert-alert-warning"), ("ix", "core:insert-alert-caution"),
        ("tf", "table-editor:format"), ("tF", "table-editor:format-all"), ("tr", "table-editor:insert-row"),
        ("tc", "table-editor:insert-column"), ("tR", "table-editor:delete-row"), ("tC", "table-editor:delete-column"),
        ("tj", "table-editor:move-row-down"), ("tk", "table-editor:move-row-up"), ("th", "table-editor:move-column-left"),
        ("tl", "table-editor:move-column-right"), ("tal", "table-editor:align-left"), ("tac", "table-editor:align-center"),
        ("tar", "table-editor:align-right"), ("tan", "table-editor:align-none"),
    ]

    /// Names of the groups of keys, LazyVim's where it has them; the app translates them.
    static let groups: [String: String] = [
        "f": "file/find", "b": "buffer", "s": "search", "w": "windows", "u": "ui", "c": "code", "q": "quit", "a": "ai",
        "n": "note", "ns": "status", "m": "markup", "i": "insert", "t": "table", "ta": "align",
    ]

    /// Commands that only make sense while editing the text: not offered from the lists and the sidebar.
    static func isTextOnly(_ id: String) -> Bool {
        id.hasPrefix("table-editor:") || id.hasPrefix("core:toggle-") && id != "core:toggle-telescope" || id.hasPrefix("core:insert-")
            || ["core:strong", "core:emphasize", "core:strikethrough"].contains(id)
    }

    // MARK: vimrc

    private static func regex(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: .caseInsensitive)
    }
    private static let letLeader = regex(#"^let\s+(?:g:)?mapleader\s*=\s*(?:"((?:\\.|[^"\\])+)"|'([^']+)')\s*(?:".*)?$"#)
    private static let letDefaults = regex(#"^let\s+(?:g:)?sumi_leader_defaults\s*=\s*(\d+)\s*(?:".*)?$"#)
    private static let mapping = regex(#"^([nvx]?)(nore)?map\s+((?:<silent>\s*)*)(\S+)\s+(.+)$"#)
    private static let unmapping = regex(#"^([nvx]?)unmap\s+(\S+)$"#)
    private static let commandKeys = regex(#"^:cmd\s+(\S+?)\s*<cr>$"#)

    private static func groups(_ regex: NSRegularExpression, _ line: String) -> [String]? {
        let text = line as NSString
        guard let m = regex.firstMatch(in: line, range: NSRange(location: 0, length: text.length)) else { return nil }
        return (1..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : text.substring(with: m.range(at: $0)) }
    }

    init(vimrc: String) {
        let lines = vimrc.components(separatedBy: .newlines)
        var key = " "
        var base = Self.defaults
        var others: [String] = []
        for line in lines.map({ $0.trimmingCharacters(in: .whitespaces) }) {
            if let m = Self.groups(Self.letLeader, line) {
                let tokens = Self.tokens(m[0].isEmpty ? m[1] : m[0].replacingOccurrences(of: #"\<"#, with: "<").replacingOccurrences(of: #"\\"#, with: #"\"#))
                if tokens?.count == 1 { key = tokens![0] }
            } else if let m = Self.groups(Self.letDefaults, line) {
                base = m[0] == "0" ? [] : Self.defaults
            } else {
                others.append(line)
            }
        }
        leader = key
        var own: [LeaderEntry] = []
        // Changing a default key for normal mode changes it as a whole: its visual mode half is not left behind.
        func remove(_ keys: [String], _ mode: String, group: Bool) {
            base = Self.removing(keys, mode.contains("n") ? "nv" : mode, group: group, from: base)
            own = Self.removing(keys, mode, group: group, from: own)
        }
        var kept: [String] = []
        for line in others {
            let map = Self.groups(Self.mapping, line)
            let unmap = map == nil ? Self.groups(Self.unmapping, line) : nil
            guard let left = map?[3] ?? unmap?[1], let keys = Self.keys(left, after: key) else { kept.append(line); continue }
            let modes = (map ?? unmap)![0].lowercased()
            let mode = modes.isEmpty ? "nv" : modes == "x" ? "v" : modes
            var right = map?[4].trimmingCharacters(in: .whitespaces)
            if right?.lowercased() == "<nop>" { right = nil }
            if keys.isEmpty {
                // The leader key itself. `nmap <Space> <Nop>` is commonly written before using it as the leader.
                if right != nil {
                    leader = nil
                    kept.append(line)
                }
                continue
            }
            guard let right else { remove(keys, mode, group: false); continue }
            remove(keys, mode, group: true)
            let text = right.lowercased().hasPrefix("<cmd>") ? ":" + right.dropFirst(5) : right
            if let id = Self.groups(Self.commandKeys, text)?[0] {
                own.append(LeaderEntry(keys, .command(id), modes: mode))
            } else {
                own.append(LeaderEntry(keys, .vim(text, remap: map![1].isEmpty), modes: mode))
            }
        }
        entries = base + own
        rest = kept.joined(separator: "\n")
    }

    /// Takes the keys away in these modes; with `group`, also what could not be reached beside a new mapping of them.
    private static func removing(_ keys: [String], _ modes: String, group: Bool, from entries: [LeaderEntry]) -> [LeaderEntry] {
        entries.compactMap { entry in
            let hit = entry.keys == keys || group && (entry.keys.starts(with: keys) || keys.starts(with: entry.keys))
            guard hit else { return entry }
            let left = entry.modes.filter { !modes.contains($0) }
            return left.isEmpty ? nil : LeaderEntry(entry.keys, entry.action, modes: left)
        }
    }

    /// The keys after the leader in the left side of a mapping; nil when it does not start with the leader.
    private static func keys(_ left: String, after leader: String) -> [String]? {
        if left.lowercased().hasPrefix("<leader>") { return tokens(String(left.dropFirst(8))) }
        guard let all = tokens(left), all.first == leader else { return nil }
        return Array(all.dropFirst())
    }

    /// Splits Vim's key notation into keys; nil when it has a key the leader cannot be followed by.
    private static func tokens(_ text: String) -> [String]? {
        var out: [String] = []
        var rest = Substring(text)
        while let c = rest.first {
            if c == "<", let end = rest.firstIndex(of: ">"), end != rest.index(after: rest.startIndex) {
                switch rest[rest.startIndex...end].lowercased() {
                case "<space>": out.append(" ")
                case "<bar>": out.append("|")
                case "<lt>": out.append("<")
                case "<bslash>": out.append("\\")
                case "<tab>": out.append("<tab>")
                case "<cr>", "<enter>", "<return>": out.append("<cr>")
                default: return nil
                }
                rest = rest[rest.index(after: end)...]
            } else {
                out.append(String(c))
                rest = rest.dropFirst()
            }
        }
        return out
    }
}
