/// Colors for tags nobody chose one for.
enum TagColors {
    /// Means no color was chosen (it looks gray).
    static let none = "default"

    /// Given in this order, so that the first few tags differ as much as possible.
    static let automatic = ["blue", "orange", "green", "pink", "violet", "teal", "red", "olive", "purple", "yellow", "brown"]

    /// The color the fewest tags have.
    static func next(used: [String]) -> String {
        var counts: [String: Int] = [:]
        for name in used { counts[name, default: 0] += 1 }
        return automatic.min { (counts[$0] ?? 0) < (counts[$1] ?? 0) }!
    }

    /// Gives a color to every tag without one; chosen colors stay. nil when there is nothing to do.
    static func filled(_ names: [String]) -> [String]? {
        guard names.contains(none) else { return nil }
        var out = names
        for i in out.indices where out[i] == none { out[i] = next(used: out) }
        return out
    }
}
