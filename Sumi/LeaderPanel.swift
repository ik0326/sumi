import SwiftUI

/// A leader sequence being typed: the keys so far and what they can go on to.
struct LeaderState: Equatable {
    var keys: [String]
    var entries: [LeaderEntry]
}

/// Where the leader key was pressed; not everything makes sense everywhere.
enum LeaderPlace {
    case editor(visual: Bool), preview, list
}

extension LeaderMap {
    @MainActor private static var cached: (vimrc: String, map: LeaderMap)?

    /// The map for the current settings. The leader key belongs to the Vim keybindings.
    @MainActor static var current: LeaderMap {
        let vimrc = UserDefaults.standard.string(forKey: "vimrc") ?? SettingsView.defaultVimrc
        if let cached, cached.vimrc == vimrc { return cached.map }
        let map = LeaderMap(vimrc: vimrc)
        cached = (vimrc, map)
        return map
    }

    func entries(in place: LeaderPlace, isFile: Bool) -> [LeaderEntry] {
        entries.filter { entry in
            if case .command(let id) = entry.action, isFile, AppState.isNoteOnly(id) { return false }
            switch place {
            case .editor(let visual): return entry.modes.contains(visual ? "v" : "n")
            case .preview, .list:
                guard entry.modes.contains("n"), case .command(let id) = entry.action else { return false }
                return !Self.isTextOnly(id)
            }
        }
    }

    /// For the editor page, which follows the keys itself so that none is lost between the two.
    func json(isFile: Bool) -> [String: Any]? {
        guard let leader else { return nil }
        let list = entries(in: .editor(visual: false), isFile: isFile)
        let all = list + entries(in: .editor(visual: true), isFile: isFile).filter { !list.contains($0) }
        return ["key": leader, "entries": all.map { entry -> [String: Any] in
            switch entry.action {
            case .command(let id): ["keys": entry.keys, "modes": entry.modes, "id": id, "text": Self.isTextOnly(id)]
            case .vim(let rhs, let remap): ["keys": entry.keys, "modes": entry.modes, "rhs": rhs, "remap": remap]
            }
        }]
    }
}

extension AppState {
    /// Keys typed in the editor page after the leader; nil when the sequence ended.
    func showLeader(_ keys: [String]?, in place: LeaderPlace) {
        let window = host ?? self
        window.leader = keys.map { LeaderState(keys: $0, entries: LeaderMap.current.entries(in: place, isFile: store.fileURL != nil)) }
    }

    /// The leader key and what follows it in the lists and the sidebar. True when the key was used.
    func handleLeader(_ press: KeyPress) -> Bool {
        guard let state = leader else {
            let map = LeaderMap.current
            // With a Japanese input source the space bar types a wide space.
            let typed = press.characters == "\u{3000}" ? " " : press.characters
            guard UserDefaults.standard.bool(forKey: "vimEnabled"), press.phase == .down, let key = map.leader, typed == key,
                  press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return false }
            leader = LeaderState(keys: [], entries: map.entries(in: .list, isFile: file != nil))
            return true
        }
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else {
            leader = nil
            return false
        }
        var keys = state.keys
        switch press.key {
        case .escape: leader = nil; return true
        case .delete:
            leader = keys.popLast() == nil ? nil : LeaderState(keys: keys, entries: state.entries)
            return true
        case .tab: keys.append("<tab>")
        case .return: keys.append("<cr>")
        default: keys.append(press.characters == "\u{3000}" ? " " : press.characters)
        }
        if let entry = state.entries.first(where: { $0.keys == keys }), case .command(let id) = entry.action {
            leader = nil
            run(id)
        } else if state.entries.contains(where: { $0.keys.starts(with: keys) }) {
            leader = LeaderState(keys: keys, entries: state.entries)
        } else {
            leader = nil
        }
        return true
    }
}

/// The keys that can follow, in the corner of the window. Shown after a moment, so quick typing never sees it.
struct LeaderPanel: View {
    let state: LeaderState
    @Environment(AppState.self) private var app
    @State private var visible = false
    @State private var clicks: Any?

    private struct Row: Identifiable {
        let id: String
        let title: String
        let isGroup: Bool
    }

    private static func name(_ key: String) -> String {
        switch key {
        case " ": "Space"
        case "<tab>": "Tab"
        case "<cr>": "↩"
        default: key
        }
    }

    private static func title(_ action: LeaderEntry.Action) -> String {
        switch action {
        case .vim("/", _): return L("Find in This Note")
        case .vim(let rhs, _): return rhs
        case .command(let id):
            if let command = (AppState.commands + Customization.shared.pluginCommands).first(where: { $0.id == id }) { return command.title }
            if id.hasPrefix("ai:"), let ai = AIAction(rawValue: String(id.dropFirst(3))) { return ai.title }
            return id
        }
    }

    private var rows: [Row] {
        var out: [String: Row] = [:]
        let depth = state.keys.count
        for entry in state.entries where entry.keys.count > depth && entry.keys.starts(with: state.keys) {
            let key = entry.keys[depth]
            if entry.keys.count == depth + 1 {
                out[key] = Row(id: key, title: Self.title(entry.action), isGroup: false)
            } else if out[key] == nil {
                let name = LeaderMap.groups[entry.keys.prefix(depth + 1).joined()].map { L($0) } ?? "…"
                out[key] = Row(id: key, title: "+" + name, isGroup: true)
            }
        }
        return out.values.sorted { a, b in
            let order = a.id.localizedCaseInsensitiveCompare(b.id)
            return order == .orderedSame ? a.id > b.id : order == .orderedAscending
        }
    }

    private static let rowHeight = 20.0

    var body: some View {
        GeometryReader { window in
            panel(in: window.size).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        }
        .opacity(visible ? 1 : 0)
        .allowsHitTesting(false)
        .task {
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { visible = true }
        }
        .onAppear {
            let app = app
            clicks = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { event in
                MainActor.assumeIsolated { app.leader = nil }
                return event
            }
        }
        .onDisappear {
            if let clicks { NSEvent.removeMonitor(clicks) }
        }
    }

    /// At the bottom right, one key per line, as which-key looks in LazyVim. What does not fit in the window's
    /// height goes on in further columns, so every key is always in sight.
    private func panel(in size: CGSize) -> some View {
        let rows = self.rows
        let perColumn = max(4, Int((size.height - 80) / Self.rowHeight))
        let columns = stride(from: 0, to: rows.count, by: perColumn).map { Array(rows[$0..<min($0 + perColumn, rows.count)]) }
        let width = min(250, (size.width - 56) / Double(max(columns.count, 1)))
        return VStack(alignment: .leading, spacing: 6) {
            Text((["Leader"] + state.keys.map(Self.name)).joined(separator: " › "))
                .font(.caption).foregroundStyle(.secondary)
            HStack(alignment: .top, spacing: 0) {
                ForEach(columns.indices, id: \.self) { i in
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(columns[i]) { line($0) }
                    }
                    .frame(width: width, alignment: .leading)
                }
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(.quaternary))
        .shadow(color: .black.opacity(0.2), radius: 16, y: 6)
        .padding(14)
    }

    private func line(_ row: Row) -> some View {
        HStack(spacing: 8) {
            Text(Self.name(row.id))
                .font(.system(.callout, design: .monospaced).weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 44, alignment: .trailing)
            Image(systemName: "arrow.right").font(.caption2).foregroundStyle(.tertiary)
            Text(row.title).font(.callout).lineLimit(1)
                .foregroundStyle(row.isGroup ? Color.purple : Color.primary)
        }
        .frame(height: Self.rowHeight)
    }
}
