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

    func testReadmeSurvivesALimitHitInASubfolder() throws {
        try make("README.md", "a/1.md", "a/2.md", "a/3.md", "a/4.md", "a/5.md")
        let scan = FolderScanner.scan(dir, limit: 3)
        XCTAssertTrue(scan.truncated)
        XCTAssertEqual(scan.readme?.lastPathComponent, "README.md")
        XCTAssertEqual(scan.nodes.map(\.name), ["a", "README.md"])
        XCTAssertEqual(scan.files.count, 3)
    }

    func testLinksAreListedOnlyWhenTheyPointAtMarkdownFiles() throws {
        try make("real.md", "target/inner.md", "notes.txt")
        let fm = FileManager.default
        try fm.createSymbolicLink(at: dir.appendingPathComponent("good.md"), withDestinationURL: dir.appendingPathComponent("real.md"))
        try fm.createSymbolicLink(at: dir.appendingPathComponent("folder.md"), withDestinationURL: dir.appendingPathComponent("target"))
        try fm.createSymbolicLink(at: dir.appendingPathComponent("dangling.md"), withDestinationURL: dir.appendingPathComponent("gone.md"))
        // The link's own name decides, not its target's.
        try fm.createSymbolicLink(at: dir.appendingPathComponent("text.md"), withDestinationURL: dir.appendingPathComponent("notes.txt"))
        try fm.createSymbolicLink(at: dir.appendingPathComponent("plain"), withDestinationURL: dir.appendingPathComponent("real.md"))
        let scan = FolderScanner.scan(dir)
        XCTAssertEqual(scan.nodes.map(\.name), ["target", "good.md", "real.md", "text.md"])
    }

    func testPackagesAreSkipped() throws {
        try make("Foo.app/a.md", "b.md")
        XCTAssertEqual(FolderScanner.scan(dir).nodes.map(\.name), ["b.md"])
    }

    func testLibraryInTheHomeFolderIsSkipped() throws {
        try make("Library/a.md", "docs/Library/b.md", "c.md")
        let scan = FolderScanner.scan(dir, home: dir)
        XCTAssertEqual(scan.nodes.map(\.name), ["docs", "c.md"])
        XCTAssertEqual(scan.nodes[0].children?.map(\.name), ["Library"])
        XCTAssertEqual(FolderScanner.scan(dir, home: dir.appendingPathComponent("docs")).nodes.map(\.name), ["Library", "c.md"])
    }

    func testEntryCapStopsTheScan() throws {
        try make("a.md", "b/1.txt", "b/2.txt", "b/3.txt", "b/4.txt", "b/5.txt", "c/z.md")
        let scan = FolderScanner.scan(dir, entryLimit: 5)
        XCTAssertTrue(scan.truncated)
        XCTAssertTrue(scan.files.contains { $0.lastPathComponent == "a.md" })
        XCTAssertFalse(scan.files.contains { $0.lastPathComponent == "z.md" })
        XCTAssertFalse(FolderScanner.scan(dir, entryLimit: 100).truncated)
    }
}
