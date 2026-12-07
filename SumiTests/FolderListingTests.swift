import XCTest

final class FolderListingTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("sumi-list-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private func write(_ path: String, _ text: String = "") throws {
        let url = dir.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func names(_ listing: FolderListing) -> [String] { listing.files.map(\.name) }

    func testListsOnlyMarkdownFilesDirectlyInside() throws {
        for path in ["b.md", "A.markdown", "c.txt", ".hidden.md", "sub/d.md", "note10.md", "note2.MD"] {
            try write(path)
        }
        let listing = FolderScanner.listing(of: dir.path)
        XCTAssertFalse(listing.failed)
        XCTAssertFalse(listing.truncated)
        XCTAssertEqual(names(listing), ["A.markdown", "b.md", "note2.MD", "note10.md"])
        XCTAssertEqual(listing.files.first?.path, dir.path + "/A.markdown")
    }

    func testLinksAreJudgedByTheirTarget() throws {
        try write("real.md")
        try write("notes.txt")
        try write("sub/x.md")
        func link(_ name: String, _ target: String) throws {
            try FileManager.default.createSymbolicLink(at: dir.appendingPathComponent(name),
                                                       withDestinationURL: dir.appendingPathComponent(target))
        }
        try link("good.md", "real.md")
        try link("plain", "real.md")
        try link("text.md", "notes.txt")
        try link("dangling.md", "gone.md")
        try link("folder.md", "sub")
        XCTAssertEqual(names(FolderScanner.listing(of: dir.path)), ["good.md", "plain", "real.md"])
    }

    func testRowsCarryTheStartOfTheTextAndTheDate() throws {
        try write("a.md", "# Title\n\nHello *world*\n> quoted\n")
        let file = try XCTUnwrap(FolderScanner.listing(of: dir.path).files.first)
        XCTAssertEqual(file.snippet, "Title Hello *world quoted")
        XCTAssertNotNil(file.modified)
    }

    func testStopsAtTheLimit() throws {
        for i in 1...5 { try write("\(i).md") }
        let listing = FolderScanner.listing(of: dir.path, limit: 3)
        XCTAssertTrue(listing.truncated)
        XCTAssertEqual(names(listing), ["1.md", "2.md", "3.md"])
    }

    func testUnreadableFolderFails() {
        XCTAssertTrue(FolderScanner.listing(of: dir.appendingPathComponent("missing").path).failed)
    }

    func testSnippet() {
        XCTAssertEqual(MarkdownSnippet.make("# A\n\n- b\n> c\n```\n"), "A b c")
        XCTAssertEqual(MarkdownSnippet.make(String(repeating: "x", count: 300)).count, 240)
        XCTAssertEqual(MarkdownSnippet.make(""), "")
    }

    func testHeadReadsOnlyTheStart() throws {
        try write("big.md", String(repeating: "あ", count: 3000)) // 9,000 bytes
        let head = MarkdownSnippet.head(of: dir.appendingPathComponent("big.md").path, bytes: 4096)
        // A character cut at the end becomes U+FFFD (3 bytes).
        XCTAssertLessThanOrEqual(head.utf8.count, 4096 + 3)
        XCTAssertTrue(head.hasPrefix("あああ"))
        XCTAssertEqual(MarkdownSnippet.head(of: dir.appendingPathComponent("none.md").path), "")
    }
}
