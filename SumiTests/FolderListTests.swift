import XCTest

final class FolderListTests: XCTestCase {
    func testAddsInOrderWithoutRepeats() {
        var list = FolderList()
        XCTAssertTrue(list.add("/b"))
        XCTAssertTrue(list.add("/a"))
        XCTAssertFalse(list.add("/b"))
        XCTAssertEqual(list.paths, ["/b", "/a"])
    }

    func testRefusesRelativePaths() {
        var list = FolderList()
        XCTAssertFalse(list.add("notes"))
        XCTAssertFalse(list.add(""))
        XCTAssertEqual(list.paths, [])
    }

    func testTrailingSlashIsTheSameFolder() {
        var list = FolderList()
        list.add("/a/")
        XCTAssertFalse(list.add("/a"))
        XCTAssertEqual(list.paths, ["/a"])
        XCTAssertTrue(list.contains("/a/"))
        list.add("/")
        XCTAssertEqual(list.paths, ["/a", "/"])
    }

    func testRemove() {
        var list = FolderList(paths: ["/a", "/b"])
        list.remove("/a/")
        XCTAssertEqual(list.paths, ["/b"])
        list.remove("/missing")
        XCTAssertEqual(list.paths, ["/b"])
    }

    func testOwnerIsTheClosestFolder() {
        let list = FolderList(paths: ["/a", "/a/b", "/c"])
        XCTAssertEqual(list.owner(of: "/a/b/c.md"), "/a/b")
        XCTAssertEqual(list.owner(of: "/a/b"), "/a/b")
        XCTAssertEqual(list.owner(of: "/a/bc"), "/a")
        XCTAssertEqual(list.owner(of: "/a"), "/a")
        XCTAssertNil(list.owner(of: "/ab"))
        XCTAssertNil(list.owner(of: "/d/a"))
    }

    func testRootFolderHoldsEverything() {
        let list = FolderList(paths: ["/"])
        XCTAssertEqual(list.owner(of: "/x/y.md"), "/")
        XCTAssertEqual(list.owner(of: "/"), "/")
    }

    func testLoadsWhatWasSaved() {
        let list = FolderList(paths: ["/a", "/b"])
        XCTAssertEqual(FolderList(paths: list.paths), list)
        XCTAssertEqual(FolderList(paths: nil), FolderList())
        XCTAssertEqual(FolderList(paths: ["/a", "rel", "/a/", "/b"]).paths, ["/a", "/b"])
    }
}
