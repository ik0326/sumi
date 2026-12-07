import XCTest

final class PathResolverTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("sumi-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("docs"), withIntermediateDirectories: true)
        try Data("# a".utf8).write(to: dir.appendingPathComponent("a.md"))
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    /// The temporary folder is reached through /var → /private/var; compare paths with links resolved.
    private func canon(_ url: URL) -> String { url.resolvingSymlinksInPath().path }
    private var cwd: String { dir.path }

    func testDotIsTheWorkingFolder() {
        guard case .folder(let url) = PathResolver.resolve(".", cwd: cwd) else { return XCTFail("not a folder") }
        XCTAssertEqual(canon(url), canon(dir))
    }

    func testRelativeFileAndTrailingSlash() {
        guard case .file(let file) = PathResolver.resolve("a.md", cwd: cwd) else { return XCTFail("not a file") }
        XCTAssertEqual(canon(file), canon(dir.appendingPathComponent("a.md")))
        guard case .folder(let folder) = PathResolver.resolve("docs/", cwd: cwd) else { return XCTFail("not a folder") }
        XCTAssertEqual(canon(folder), canon(dir.appendingPathComponent("docs")))
    }

    func testDotDot() {
        guard case .file(let file) = PathResolver.resolve("docs/../a.md", cwd: cwd) else { return XCTFail("not a file") }
        XCTAssertEqual(canon(file), canon(dir.appendingPathComponent("a.md")))
    }

    func testTilde() {
        guard case .folder(let folder) = PathResolver.resolve("~", cwd: "/", home: cwd) else { return XCTFail("not a folder") }
        XCTAssertEqual(canon(folder), canon(dir))
        guard case .file(let file) = PathResolver.resolve("~/a.md", cwd: "/", home: cwd) else { return XCTFail("not a file") }
        XCTAssertEqual(canon(file), canon(dir.appendingPathComponent("a.md")))
    }

    func testAbsolutePath() {
        guard case .file(let file) = PathResolver.resolve(dir.appendingPathComponent("a.md").path, cwd: "/") else {
            return XCTFail("not a file")
        }
        XCTAssertEqual(canon(file), canon(dir.appendingPathComponent("a.md")))
    }

    func testSymlinkIsFollowed() throws {
        try FileManager.default.createSymbolicLink(at: dir.appendingPathComponent("link.md"),
                                                   withDestinationURL: dir.appendingPathComponent("a.md"))
        guard case .file(let file) = PathResolver.resolve("link.md", cwd: cwd) else { return XCTFail("not a file") }
        XCTAssertEqual(file.lastPathComponent, "a.md")
    }

    func testNewMarkdownFileInExistingFolder() {
        guard case .create(let url) = PathResolver.resolve("docs/New.MD", cwd: cwd) else { return XCTFail("not create") }
        XCTAssertEqual(url.lastPathComponent, "New.MD")
        XCTAssertEqual(canon(url.deletingLastPathComponent()), canon(dir.appendingPathComponent("docs")))
    }

    func testMissingPaths() {
        XCTAssertEqual(PathResolver.resolve("nope/new.md", cwd: cwd), .missing("nope/new.md"))
        XCTAssertEqual(PathResolver.resolve("nofile", cwd: cwd), .missing("nofile"))
        XCTAssertEqual(PathResolver.resolve("new.png", cwd: cwd), .missing("new.png"))
    }
}
