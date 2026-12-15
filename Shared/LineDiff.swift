import Foundation

/// What changed between two texts, line by line, as `git diff` shows it.
struct LineDiff: Equatable, Sendable {
    enum Kind: Sendable { case same, removed, added }

    struct Row: Identifiable, Equatable, Sendable {
        let id: Int
        let kind: Kind
        /// Line numbers in the old and new text, counted from 1.
        let old: Int?
        let new: Int?
        let text: String
        /// The characters that differ from the line this one replaced or was replaced by.
        var changed: Range<Int>?
    }

    enum Piece: Identifiable, Equatable, Sendable {
        case rows([Row])
        /// Unchanged lines left out.
        case gap([Row])

        var id: Int {
            switch self {
            case .rows(let rows): rows.first?.id ?? -1
            case .gap(let rows): rows.first?.id ?? -1
            }
        }
    }

    let rows: [Row]
    let added: Int
    let removed: Int

    init(from old: String, to new: String) {
        let a = Self.lines(old), b = Self.lines(new)
        // Most edits touch a small part: only what lies between the first and last change is compared.
        var head = 0
        while head < a.count, head < b.count, a[head] == b[head] { head += 1 }
        var tail = 0
        while tail < a.count - head, tail < b.count - head, a[a.count - 1 - tail] == b[b.count - 1 - tail] { tail += 1 }
        var gone = Set<Int>(), come = Set<Int>()
        for change in b[head..<(b.count - tail)].difference(from: a[head..<(a.count - tail)]) {
            switch change {
            case .remove(let offset, _, _): gone.insert(head + offset)
            case .insert(let offset, _, _): come.insert(head + offset)
            }
        }
        var rows: [Row] = []
        var i = 0, j = 0
        while i < a.count || j < b.count {
            let start = rows.count
            while gone.contains(i) { rows.append(Row(id: rows.count, kind: .removed, old: i + 1, new: nil, text: a[i])); i += 1 }
            let middle = rows.count
            while come.contains(j) { rows.append(Row(id: rows.count, kind: .added, old: nil, new: j + 1, text: b[j])); j += 1 }
            for k in 0..<min(middle - start, rows.count - middle) {
                guard let (x, y) = Self.changed(rows[start + k].text, rows[middle + k].text) else { continue }
                rows[start + k].changed = x
                rows[middle + k].changed = y
            }
            if i < a.count, j < b.count {
                rows.append(Row(id: rows.count, kind: .same, old: i + 1, new: j + 1, text: b[j]))
                i += 1
                j += 1
            }
        }
        self.rows = rows
        added = come.count
        removed = gone.count
    }

    /// The changes with a few lines around them; longer unchanged stretches become gaps.
    func pieces(context: Int = 3) -> [Piece] {
        var near = [Bool](repeating: false, count: rows.count)
        for (i, row) in rows.enumerated() where row.kind != .same {
            for k in max(0, i - context)...min(rows.count - 1, i + context) { near[k] = true }
        }
        var out: [Piece] = []
        var i = 0
        while i < rows.count {
            var end = i
            while end < rows.count, near[end] == near[i] { end += 1 }
            // Leaving out a single line would save nothing.
            out.append(near[i] || end - i == 1 ? .rows(Array(rows[i..<end])) : .gap(Array(rows[i..<end])))
            i = end
        }
        return out
    }

    private static func lines(_ text: String) -> [String] {
        text.isEmpty ? [] : text.components(separatedBy: "\n")
    }

    /// The part between the common beginning and end of two lines; nil when they have too little in common.
    private static func changed(_ old: String, _ new: String) -> (Range<Int>, Range<Int>)? {
        let a = Array(old), b = Array(new)
        var head = 0
        while head < a.count, head < b.count, a[head] == b[head] { head += 1 }
        var tail = 0
        while tail < a.count - head, tail < b.count - head, a[a.count - 1 - tail] == b[b.count - 1 - tail] { tail += 1 }
        guard (head + tail) * 3 >= max(a.count, b.count) else { return nil }
        return (head..<(a.count - tail), head..<(b.count - tail))
    }
}
