import SwiftUI

struct SuggestedTag: Identifiable, Equatable {
    let id = UUID()
    var name: String
    var on = true
}

/// The tags the AI suggested, to be chosen from, corrected and added to before they go on the note.
struct SuggestedTagsView: View {
    enum Field: Hashable { case list, name(UUID), new }

    @Binding var tags: [SuggestedTag]
    @Binding var draft: String
    @FocusState.Binding var focus: Field?

    @Environment(LibraryStore.self) private var store
    @State private var index = 0
    private static let rowHeight = 28.0

    private func isNew(_ name: String) -> Bool {
        let name = name.trimmingCharacters(in: .whitespaces)
        return !name.isEmpty && !store.tags.contains { $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if tags.isEmpty {
                            Text("No new tags were suggested.").foregroundStyle(.secondary).padding(.horizontal, 8).frame(height: Self.rowHeight)
                        }
                        ForEach($tags) { $tag in row($tag).id(tag.id) }
                    }
                    .padding(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: index) { if tags.indices.contains(index) { proxy.scrollTo(tags[index].id) } }
            }
            .frame(height: min(Double(max(tags.count, 1)) * Self.rowHeight + 12, 240))
            .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
            .focusable()
            .focusEffectDisabled()
            .focused($focus, equals: .list)
            .onKeyPress(phases: [.down, .repeat]) { press in
                guard focus == .list, press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
                switch press.key {
                case .downArrow: move(1); return .handled
                case .upArrow: move(-1); return .handled
                default: break
                }
                switch press.characters {
                case "j": move(1)
                case "k": move(-1)
                case " ", "\u{3000}", "x": if tags.indices.contains(index) { tags[index].on.toggle() }
                case "i", "l": if tags.indices.contains(index) { focus = .name(tags[index].id) }
                case "a", "o": focus = .new
                default: return .ignored
                }
                return .handled
            }

            TextField("Add another tag…", text: $draft)
                .textFieldStyle(.roundedBorder)
                .focused($focus, equals: .new)
                .onSubmit(add)
                .onExitCommand { focus = .list }
            Text("j k  move    Space  on / off    i  edit    a  add    ↩  add the tags to the note")
                .font(.caption).foregroundStyle(.tertiary)
        }
        .onAppear { focus = .list }
    }

    private func row(_ tag: Binding<SuggestedTag>) -> some View {
        let i = tags.firstIndex { $0.id == tag.wrappedValue.id }
        return HStack(spacing: 8) {
            Toggle("", isOn: tag.on).labelsHidden().toggleStyle(.checkbox)
            TextField("", text: tag.name)
                .textFieldStyle(.plain)
                .focused($focus, equals: .name(tag.wrappedValue.id))
                .onSubmit { focus = .list }
                .onExitCommand { focus = .list }
                .foregroundStyle(tag.wrappedValue.on ? .primary : .secondary)
            if isNew(tag.wrappedValue.name) {
                Text("New tag").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: Self.rowHeight)
        .background(i == index && focus == .list ? Color.accentColor.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 6))
        .onChange(of: focus) { if focus == .name(tag.wrappedValue.id), let i { index = i } }
    }

    private func move(_ step: Int) { index = min(max(index + step, 0), max(tags.count - 1, 0)) }

    private func add() {
        let name = draft.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else {
            focus = .list
            return
        }
        tags.append(SuggestedTag(name: name))
        draft = ""
        index = tags.count - 1
    }
}
