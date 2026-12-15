import Foundation

/// A snippet from snippets.json. The body keeps VS Code's syntax (`$1`, `${1:text}`, `$CURRENT_YEAR` …);
/// the editor expands it when it is picked, so dates are those of that moment.
struct Snippet: Equatable, Sendable {
    let name: String
    let prefixes: [String]
    let body: String
    let description: String?
    /// Lowercased languages; "markdown" is the text outside code blocks.
    let scopes: [String]

    var json: [String: Any] {
        ["name": name, "prefixes": prefixes, "body": body, "description": description ?? "", "scopes": scopes]
    }
}

/// Reads snippets.json, which has the format of a VS Code snippets file.
enum SnippetFile {
    enum Problem: Equatable, Sendable {
        case invalidJSON
        case noPrefix(String)
        case noBody(String)
    }

    /// Snippets with a problem are left out, the others are kept. Both lists are in the order of the names.
    static func parse(_ text: String) -> (snippets: [Snippet], problems: [Problem]) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return ([], []) }
        // JSON5 allows comments and trailing commas, as VS Code does.
        guard let object = try? JSONSerialization.jsonObject(with: Data(text.utf8), options: .json5Allowed),
              let entries = object as? [String: Any] else { return ([], [.invalidJSON]) }
        var snippets: [Snippet] = []
        var problems: [Problem] = []
        for name in entries.keys.sorted(by: { $0.localizedStandardCompare($1) == .orderedAscending }) {
            let entry = entries[name] as? [String: Any] ?? [:]
            let prefixes = (strings(entry["prefix"]) ?? []).filter { !$0.isEmpty }
            guard !prefixes.isEmpty else { problems.append(.noPrefix(name)); continue }
            guard let body = strings(entry["body"]) else { problems.append(.noBody(name)); continue }
            let scopes = (entry["scope"] as? String ?? "").split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty }
            snippets.append(Snippet(name: name, prefixes: prefixes, body: body.joined(separator: "\n"),
                                    description: entry["description"] as? String,
                                    scopes: scopes.isEmpty ? ["markdown"] : scopes))
        }
        return (snippets, problems)
    }

    /// A string or an array of strings.
    private static func strings(_ value: Any?) -> [String]? {
        if let one = value as? String { return [one] }
        return value as? [String]
    }
}
