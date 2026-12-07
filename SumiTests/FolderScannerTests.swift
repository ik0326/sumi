import XCTest

final class FolderScannerTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("sumi-scan-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private func make(_ paths: String...) throws {
        for path in paths {
            let url = dir.appendingPathComponent(path)
            if path.hasSuffix("/") {
                try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            } else {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data().write(to: url)
            }
        }
    }

    func testListsMarkdownOnlyAndSkipsNoise() throws {
        try make("a.md", "b.txt", ".hidden.md", "docs/z.md", "docs/img.png", "empty/",
                 "node_modules/x.md", ".git/c.md", "Notes/B.markdown")
        let scan = FolderScanner.scan(dir)
        XCTAssertFalse(scan.failed)
        XCTAssertFalse(scan.truncated)
        XCTAssertEqual(scan.nodes.map(\.name), ["docs", "Notes", "a.md"])
        XCTAssertEqual(scan.nodes[0].children?.map(\.name), ["z.md"])
        XCTAssertNil(scan.nodes[2].children)
        XCTAssertEqual(scan.files.map(\.lastPathComponent).sorted(), ["B.markdown", "a.md", "z.md"])
    }

    func testNaturalOrder() throws {
        try make("note10.md", "note2.md", "Note1.md")
        XCTAssertEqual(FolderScanner.scan(dir).nodes.map(\.name), ["Note1.md", "note2.md", "note10.md"])
    }

    func testStopsAtTheLimit() throws {
        try make("1.md", "2.md", "3.md", "4.md", "5.md")
        let scan = FolderScanner.scan(dir, limit: 3)
        XCTAssertTrue(scan.truncated)
        XCTAssertEqual(scan.files.count, 3)
    }

    func testUnreadableFolderFails() {
        XCTAssertTrue(FolderScanner.scan(dir.appendingPathComponent("missing")).failed)
    }

    func testReadme() throws {
        try make("README.md", "a.md")
        XCTAssertEqual(FolderScanner.scan(dir).readme?.lastPathComponent, "README.md")
        try FileManager.default.removeItem(at: dir.appendingPathComponent("README.md"))
        XCTAssertNil(FolderScanner.scan(dir).readme)
    }
}
