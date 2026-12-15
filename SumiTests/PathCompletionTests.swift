import XCTest

final class PathCompletionTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        for d in ["docs/guide", "Drafts", ".hidden"] {
            try FileManager.default.createDirectory(at: dir.appendingPathComponent(d), withIntermediateDirectories: true)
        }
        for f in ["a.md", "data.txt", "day 1.markdown", "docs/z.md", "docs/b10.md", "docs/b9.md", ".x.md"] {
            try "x".write(to: dir.appendingPathComponent(f), atomically: true, encoding: .utf8)
        }
    }
    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    private func complete(_ typed: String) -> [String] { PathCompletion.candidates(for: typed, cwd: dir.path, home: dir.path + "/docs") }

    func testFoldersAndMarkdownOnly() {
        XCTAssertEqual(complete("d"), ["day 1.markdown", "docs/", "Drafts/"])
        XCTAssertEqual(complete(""), ["a.md", "day 1.markdown", "docs/", "Drafts/"])
    }
    func testInsideAFolder() {
        XCTAssertEqual(complete("docs/"), ["docs/b9.md", "docs/b10.md", "docs/guide/", "docs/z.md"])
        XCTAssertEqual(complete("./docs/z"), ["./docs/z.md"])
        XCTAssertEqual(complete("docs/../a"), ["docs/../a.md"])
    }
    func testHiddenOnlyWhenAskedFor() { XCTAssertEqual(complete("."), [".hidden/", ".x.md"]) }
    func testHomeAndAbsolute() {
        XCTAssertEqual(complete("~"), ["~/"])
        XCTAssertEqual(complete("~/z"), ["~/z.md"])
        XCTAssertEqual(complete(dir.path + "/a"), [dir.path + "/a.md"])
    }
    func testNothing() { XCTAssertEqual(complete("nope/x"), []) }
}
