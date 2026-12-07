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

    /// The canonical form of an existing path (realpath: links resolved, /private kept).
    private func real(_ path: String) -> String { PathResolver.canonicalPath(path) ?? "<no realpath: \(path)>" }
    private func real(_ url: URL) -> String { real(url.path) }
    private var cwd: String { dir.path }

    func testCanonicalPathKeepsPrivate() {
        XCTAssertEqual(PathResolver.canonicalPath("/tmp"), "/private/tmp")
        XCTAssertEqual(PathResolver.canonicalPath("/tmp/"), "/private/tmp")
        XCTAssertNil(PathResolver.canonicalPath("/no/such/path"))
    }

    func testDotIsTheWorkingFolder() {
        guard case .folder(let url) = PathResolver.resolve(".", cwd: cwd) else { return XCTFail("not a folder") }
        XCTAssertEqual(url.path, real(dir))
    }

    func testRelativeFileAndTrailingSlash() {
        guard case .file(let file) = PathResolver.resolve("a.md", cwd: cwd) else { return XCTFail("not a file") }
        XCTAssertEqual(file.path, real(dir.appendingPathComponent("a.md")))
        XCTAssertFalse(file.hasDirectoryPath)
        guard case .folder(let folder) = PathResolver.resolve("docs/", cwd: cwd) else { return XCTFail("not a folder") }
        XCTAssertEqual(folder.path, real(dir.appendingPathComponent("docs")))
    }

    func testDotDot() {
        guard case .file(let file) = PathResolver.resolve("docs/../a.md", cwd: cwd) else { return XCTFail("not a file") }
        XCTAssertEqual(file.path, real(dir.appendingPathComponent("a.md")))
    }

    func testTilde() {
        guard case .folder(let folder) = PathResolver.resolve("~", cwd: "/", home: cwd) else { return XCTFail("not a folder") }
        XCTAssertEqual(folder.path, real(dir))
        guard case .file(let file) = PathResolver.resolve("~/a.md", cwd: "/", home: cwd) else { return XCTFail("not a file") }
        XCTAssertEqual(file.path, real(dir.appendingPathComponent("a.md")))
    }

    func testAbsolutePath() {
        guard case .file(let file) = PathResolver.resolve(dir.appendingPathComponent("a.md").path, cwd: "/") else {
            return XCTFail("not a file")
        }
        XCTAssertEqual(file.path, real(dir.appendingPathComponent("a.md")))
    }

    func testPrivateAndPublicSpellingsGiveOneString() throws {
        let canonical = real(dir.appendingPathComponent("a.md"))
        XCTAssertTrue(canonical.hasPrefix("/private/"), canonical)
        let short = String(canonical.dropFirst("/private".count))
        guard case .file(let viaPrivate) = PathResolver.resolve(canonical, cwd: "/"),
              case .file(let viaShort) = PathResolver.resolve(short, cwd: "/") else { return XCTFail("not files") }
        XCTAssertEqual(viaPrivate.path, canonical)
        XCTAssertEqual(viaShort.path, canonical)
    }

    func testSymlinkIsFollowed() throws {
        try FileManager.default.createSymbolicLink(at: dir.appendingPathComponent("link.md"),
                                                   withDestinationURL: dir.appendingPathComponent("a.md"))
        guard case .file(let file) = PathResolver.resolve("link.md", cwd: cwd) else { return XCTFail("not a file") }
        XCTAssertEqual(file.path, real(dir.appendingPathComponent("a.md")))
    }

    func testNewMarkdownFileInExistingFolder() {
        guard case .create(let url) = PathResolver.resolve("docs/New.MD", cwd: cwd) else { return XCTFail("not create") }
        XCTAssertEqual(url.path, real(dir.appendingPathComponent("docs")) + "/New.MD")
        XCTAssertFalse(url.hasDirectoryPath)
    }

    func testNewFileUnderLinkedFolderKeepsItsPathOnceCreated() throws {
        try FileManager.default.createSymbolicLink(at: dir.appendingPathComponent("linked"),
                                                   withDestinationURL: dir.appendingPathComponent("docs"))
        guard case .create(let before) = PathResolver.resolve("linked/new.md", cwd: cwd) else { return XCTFail("not create") }
        try Data().write(to: before)
        guard case .file(let after) = PathResolver.resolve("linked/new.md", cwd: cwd) else { return XCTFail("not a file") }
        XCTAssertEqual(before.path, after.path)
        XCTAssertEqual(after.path, real(dir.appendingPathComponent("docs")) + "/new.md")
    }

    func testDanglingLinkIsMissing() throws {
        try FileManager.default.createSymbolicLink(at: dir.appendingPathComponent("gone.md"),
                                                   withDestinationURL: dir.appendingPathComponent("nowhere.md"))
        XCTAssertEqual(PathResolver.resolve("gone.md", cwd: cwd), .missing("gone.md"))
    }

    func testTrailingSlashOnAFileIsMissing() {
        XCTAssertEqual(PathResolver.resolve("a.md/", cwd: cwd), .missing("a.md/"))
        XCTAssertEqual(PathResolver.resolve("new.md/", cwd: cwd), .missing("new.md/"))
    }

    func testMissingPaths() {
        XCTAssertEqual(PathResolver.resolve("nope/new.md", cwd: cwd), .missing("nope/new.md"))
        XCTAssertEqual(PathResolver.resolve("nofile", cwd: cwd), .missing("nofile"))
    }

    func testExistingFileThatIsNotMarkdown() throws {
        try Data("{}".utf8).write(to: dir.appendingPathComponent("notes.json"))
        XCTAssertEqual(PathResolver.resolve("notes.json", cwd: cwd), .notMarkdown("notes.json"))
    }

    func testNewFileThatIsNotMarkdown() {
        XCTAssertEqual(PathResolver.resolve("new.txt", cwd: cwd), .notMarkdown("new.txt"))
        XCTAssertEqual(PathResolver.resolve("new.png", cwd: cwd), .notMarkdown("new.png"))
        // Whether or not its folder exists.
        XCTAssertEqual(PathResolver.resolve("nope/new.txt", cwd: cwd), .notMarkdown("nope/new.txt"))
    }

    /// The real file decides, not the link's name.
    func testLinkIsJudgedByItsTarget() throws {
        try Data("text".utf8).write(to: dir.appendingPathComponent("real.txt"))
        try FileManager.default.createSymbolicLink(at: dir.appendingPathComponent("link.md"),
                                                   withDestinationURL: dir.appendingPathComponent("real.txt"))
        XCTAssertEqual(PathResolver.resolve("link.md", cwd: cwd), .notMarkdown("link.md"))
    }

    func testDeviceIsUnsupported() {
        XCTAssertEqual(PathResolver.resolve("/dev/null", cwd: cwd), .unsupported("/dev/null"))
    }

    func testFIFOIsUnsupported() {
        let fifo = dir.appendingPathComponent("pipe.md").path
        XCTAssertEqual(mkfifo(fifo, 0o644), 0)
        XCTAssertEqual(PathResolver.resolve("pipe.md", cwd: cwd), .unsupported("pipe.md"))
    }
}
