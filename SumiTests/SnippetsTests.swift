import XCTest

final class SnippetsTests: XCTestCase {
    func testReadsVSCodeFormatWithCommentsAndTrailingCommas() {
        let (snippets, problems) = SnippetFile.parse("""
        {
          // a comment
          "Link": {
            "prefix": "ln",
            "body": "https://example.com/$1", /* not a comment inside the string */
            "description": "A link",
            "isFileTemplate": true,
          },
        }
        """)
        XCTAssertEqual(problems, [])
        XCTAssertEqual(snippets, [Snippet(name: "Link", prefixes: ["ln"], body: "https://example.com/$1",
                                          description: "A link", scopes: ["markdown"])])
    }

    func testPrefixAndBodyMayBeArrays() {
        let (snippets, _) = SnippetFile.parse(#"{"Flow": {"prefix": ["api", "flow"], "body": ["a", "", "b"], "scope": "Mermaid, python"}}"#)
        XCTAssertEqual(snippets, [Snippet(name: "Flow", prefixes: ["api", "flow"], body: "a\n\nb",
                                          description: nil, scopes: ["mermaid", "python"])])
    }

    func testEmptyScopeMeansMarkdown() {
        let (snippets, _) = SnippetFile.parse(#"{"A": {"prefix": "a", "body": "x", "scope": " "}}"#)
        XCTAssertEqual(snippets.first?.scopes, ["markdown"])
    }

    func testBadSnippetsAreReportedAndTheRestIsKept() {
        let (snippets, problems) = SnippetFile.parse("""
        {
          "1 no prefix": {"body": "x"},
          "2 empty prefix": {"prefix": "", "body": "x"},
          "3 no body": {"prefix": "a"},
          "4 bad body": {"prefix": "a", "body": ["x", 1]},
          "5 not an object": "x",
          "6 good": {"prefix": "g", "body": "x"}
        }
        """)
        XCTAssertEqual(snippets.map(\.name), ["6 good"])
        XCTAssertEqual(problems, [.noPrefix("1 no prefix"), .noPrefix("2 empty prefix"),
                                  .noBody("3 no body"), .noBody("4 bad body"), .noPrefix("5 not an object")])
    }

    func testInvalidJSON() {
        XCTAssertEqual(SnippetFile.parse("{ nope").problems, [.invalidJSON])
        XCTAssertEqual(SnippetFile.parse("[1]").problems, [.invalidJSON])
    }

    func testEmptyFileHasNoSnippetsAndNoProblems() {
        let (snippets, problems) = SnippetFile.parse(" \n")
        XCTAssertEqual(snippets, [])
        XCTAssertEqual(problems, [])
    }
}
