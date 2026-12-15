import Foundation

enum TagSuggestions {
    /// The tag names in a model's answer, which is meant to be one line with commas but may be a list.
    /// Names the note has already are left out.
    static func parse(_ text: String, without present: [String] = []) -> [String] {
        var seen = Set(present.map { $0.lowercased() })
        return text.split(whereSeparator: { ",、，\n".contains($0) }).compactMap { part in
            let name = part.replacingOccurrences(of: #"^\s*\d+[.)]\s+"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: CharacterSet(charactersIn: " 　#-*・\"“”「」`").union(.whitespaces))
            guard !name.isEmpty, name.count <= 30, seen.insert(name.lowercased()).inserted else { return nil }
            return name
        }
    }
}
