import SwiftUI

/// The earlier versions of a note and what changed in each.
struct RevisionsView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var revisions: [LibraryStore.Revision] = []
    @State private var selected: LibraryStore.Revision.ID?
    @State private var stats: [String: Stat] = [:]
    @State private var diff: LineDiff?
    @State private var opened: Set<Int> = []
    @State private var page = PageScroller()
    @AppStorage("revisionMode") private var mode = Mode.changes
    @FocusState private var listFocused: Bool

    private static let nowID = "now"

    private enum Mode: String, CaseIterable {
        case changes, sinceThen, text

        var title: String {
            switch self {
            case .changes: L("Changes")
            case .sinceThen: L("Compared with Now")
            case .text: L("Full Text")
            }
        }
    }

    private struct Stat: Sendable { let added, removed: Int }

    /// What the shown comparison depends on.
    private struct Request: Equatable { let old, new: String? }

    /// Newest first. The note as it is now comes first when it differs from the newest kept version.
    private var versions: [LibraryStore.Revision] {
        guard let note = app.selectedNote, let newest = revisions.first,
              newest.body != note.body || newest.title != note.title else { return revisions }
        return [LibraryStore.Revision(id: Self.nowID, date: note.updatedAt, title: note.title, body: note.body)] + revisions
    }

    var body: some View {
        let versions = self.versions
        let i = versions.firstIndex { $0.id == selected }
        let current = i.map { versions[$0] }
        let previous = i.flatMap { versions.indices.contains($0 + 1) ? versions[$0 + 1] : nil }
        let now = app.selectedNote
        // The oldest version has nothing before it to compare with.
        let base = mode == .changes ? previous : mode == .sinceThen ? current : nil
        let target = mode == .sinceThen ? now.map { (title: $0.title, body: $0.body) } : current.map { (title: $0.title, body: $0.body) }

        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ScrollViewReader { proxy in
                    List(versions, selection: $selected) { rev in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(rev.id == Self.nowID ? L("Now") : rev.date.formatted(date: .abbreviated, time: .shortened))
                            HStack(spacing: 6) {
                                if let stat = stats[rev.id] {
                                    Text("+\(stat.added)").foregroundStyle(.green)
                                    Text("−\(stat.removed)").foregroundStyle(.red)
                                } else {
                                    Text("\(rev.body.count) chars").foregroundStyle(.secondary)
                                }
                            }
                            .font(.caption.monospacedDigit())
                        }
                        .tag(rev.id)
                    }
                    .focused($listFocused)
                    .onChange(of: selected) { if let selected { proxy.scrollTo(selected) } }
                }
                .frame(width: 210)
                Divider()
                VStack(spacing: 0) {
                    if let current, let target {
                        Picker("", selection: $mode) {
                            ForEach(Mode.allCases, id: \.self) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                        .padding(10)
                        Divider()
                        if let base {
                            changes(from: base.title, to: target.title)
                        } else {
                            fullText(current)
                        }
                    } else {
                        ContentUnavailableView(
                            L(revisions.isEmpty ? "No Revisions Yet" : "Select a Revision"),
                            systemImage: "clock.arrow.circlepath",
                            description: Text(revisions.isEmpty ? L("A copy is kept each time you start editing a note.") : ""))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            HStack {
                Text(now?.displayTitle ?? "").foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                Text("j k  version    h l  view    ⌃D ⌃U  scroll").font(.caption).foregroundStyle(.tertiary).lineLimit(1)
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Restore This Version") {
                    if let rev = current, let id = app.selectedNoteID {
                        store.restore(rev, to: id)
                        app.editorReloadToken += 1
                    }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(current == nil || current?.id == Self.nowID)
            }
            .padding(12)
        }
        .frame(width: 900, height: 600)
        .onKeyPress(phases: [.down, .repeat]) { press in
            if press.modifiers == .control {
                switch press.key.character {
                case "d", "\u{4}": page.scroll(0.5); return .handled
                case "u", "\u{15}": page.scroll(-0.5); return .handled
                default: return .ignored
                }
            }
            guard press.modifiers.isEmpty || press.modifiers == .shift else { return .ignored }
            switch press.characters {
            case "j": move(1); return .handled
            case "k": move(-1); return .handled
            case "g": selected = self.versions.first?.id; return .handled
            case "G": selected = self.versions.last?.id; return .handled
            case "h": turn(-1); return .handled
            case "l": turn(1); return .handled
            case "q": dismiss(); return .handled
            default: return .ignored
            }
        }
        .onAppear {
            listFocused = true
            revisions = app.selectedNoteID.map { store.revisions(for: $0) } ?? []
            selected = self.versions.first?.id
        }
        .task(id: Request(old: base?.body, new: base == nil ? nil : target?.body)) {
            diff = nil
            opened = []
            guard let old = base?.body, let new = target?.body else { return }
            let result = await Task.detached { LineDiff(from: old, to: new) }.value
            if !Task.isCancelled { diff = result }
        }
        .task(id: versions.map(\.id) + [now?.body ?? ""]) {
            let versions = versions
            let result = await Task.detached {
                var out: [String: Stat] = [:]
                for (new, old) in zip(versions, versions.dropFirst()) {
                    let d = LineDiff(from: old.body, to: new.body)
                    out[new.id] = Stat(added: d.added, removed: d.removed)
                }
                return out
            }.value
            if !Task.isCancelled { stats = result }
        }
    }

    private func move(_ step: Int) {
        let versions = self.versions
        guard !versions.isEmpty else { return }
        let i = versions.firstIndex { $0.id == selected } ?? 0
        selected = versions[min(max(i + step, 0), versions.count - 1)].id
    }

    /// To the next or previous way of comparing.
    private func turn(_ step: Int) {
        let all = Mode.allCases
        mode = all[min(max(all.firstIndex(of: mode)! + step, 0), all.count - 1)]
    }

    private func fullText(_ rev: LibraryStore.Revision) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(rev.title.isEmpty ? L("Untitled") : rev.title).font(.title3.bold())
                Text(rev.body)
                    .font(.system(size: 12, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(16)
            .background(PageScroller.Finder(page: page))
        }
    }

    @ViewBuilder
    private func changes(from oldTitle: String, to newTitle: String) -> some View {
        if let diff {
            if diff.added + diff.removed == 0, oldTitle == newTitle {
                ContentUnavailableView(L("No Changes"), systemImage: "equal")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let digits = String(diff.rows.count).count
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if oldTitle != newTitle {
                            Text(String(format: L("Title: %@ → %@"), oldTitle.isEmpty ? L("Untitled") : oldTitle,
                                        newTitle.isEmpty ? L("Untitled") : newTitle))
                                .font(.callout.bold())
                                .padding(.horizontal, 12)
                                .padding(.bottom, 8)
                        }
                        ForEach(diff.pieces()) { piece in
                            switch piece {
                            case .rows(let rows):
                                ForEach(rows) { DiffRow(row: $0, digits: digits) }
                            case .gap(let rows):
                                if opened.contains(piece.id) {
                                    ForEach(rows) { DiffRow(row: $0, digits: digits) }
                                } else {
                                    Button { opened.insert(piece.id) } label: {
                                        Text(String(format: L("⋯ %d unchanged lines"), rows.count))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 5)
                                            .background(Color.primary.opacity(0.05))
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 10)
                    .background(PageScroller.Finder(page: page))
                }
            }
        } else {
            Color.clear
        }
    }
}

/// Scrolls a SwiftUI scroll view from the keyboard (its own way to do that needs macOS 15).
@MainActor private final class PageScroller {
    private weak var view: NSView?

    /// `pages` of the visible height; negative is up.
    func scroll(_ pages: Double) {
        guard let scroll = view?.enclosingScrollView, let document = scroll.documentView else { return }
        let clip = scroll.contentView
        let up = document.isFlipped ? 1.0 : -1.0
        var origin = clip.bounds.origin
        origin.y += clip.bounds.height * pages * up
        clip.setBoundsOrigin(clip.constrainBoundsRect(NSRect(origin: origin, size: clip.bounds.size)).origin)
        scroll.reflectScrolledClipView(clip)
    }

    /// Sits in the scrolled content to find the scroll view around it.
    struct Finder: NSViewRepresentable {
        let page: PageScroller

        func makeNSView(context: Context) -> NSView {
            let view = NSView()
            page.view = view
            return view
        }

        func updateNSView(_ view: NSView, context: Context) { page.view = view }
    }
}

private struct DiffRow: View {
    let row: LineDiff.Row
    let digits: Int

    private var tint: Color { row.kind == .added ? .green : row.kind == .removed ? .red : .clear }

    private var text: AttributedString {
        var out = AttributedString(row.text.isEmpty ? " " : row.text)
        if let changed = row.changed, !changed.isEmpty {
            let from = out.characters.index(out.startIndex, offsetBy: changed.lowerBound)
            let to = out.characters.index(from, offsetBy: changed.count)
            out[from..<to].backgroundColor = tint.opacity(0.35)
        }
        return out
    }

    private func number(_ n: Int?) -> some View {
        Text(n.map(String.init) ?? "")
            .foregroundStyle(.tertiary)
            .frame(width: CGFloat(digits) * 7.5 + 4, alignment: .trailing)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            number(row.old)
            number(row.new)
            Text(row.kind == .added ? "+" : row.kind == .removed ? "−" : " ").foregroundStyle(tint).bold()
            Text(text)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(size: 12, design: .monospaced))
        .padding(.horizontal, 8)
        .padding(.vertical, 1.5)
        .background(tint.opacity(0.13))
    }
}
