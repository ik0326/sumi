import XCTest

final class RecentListTests: XCTestCase {
    func testNewestFirstWithoutDuplicates() {
        var list = RecentList()
        list.add(path: "/a.md", isFolder: false)
        list.add(path: "/b", isFolder: true)
        list.add(path: "/a.md", isFolder: false)
        XCTAssertEqual(list.entries.map(\.path), ["/a.md", "/b"])
        XCTAssertEqual(list.entries.last?.isFolder, true)
    }

    func testKeepsTwenty() {
        var list = RecentList()
        for i in 0..<25 { list.add(path: "/\(i).md", isFolder: false) }
        XCTAssertEqual(list.entries.count, RecentList.limit)
        XCTAssertEqual(list.entries.first?.path, "/24.md")
    }

    func testExistingFiltersMissingPaths() {
        var list = RecentList()
        list.add(path: "/gone.md", isFolder: false)
        list.add(path: "/here.md", isFolder: false)
        XCTAssertEqual(list.existing { $0 == "/here.md" }.map(\.path), ["/here.md"])
    }

    func testSavesAndLoads() {
        var list = RecentList()
        list.add(path: "/a.md", isFolder: false)
        XCTAssertEqual(RecentList(data: list.data), list)
        XCTAssertEqual(RecentList(data: nil), RecentList())
        XCTAssertEqual(RecentList(data: Data("garbage".utf8)), RecentList())
    }

    func testClear() {
        var list = RecentList()
        list.add(path: "/a.md", isFolder: false)
        list.clear()
        XCTAssertTrue(list.entries.isEmpty)
    }

    func testName() {
        XCTAssertEqual(RecentEntry(path: "/x/notes", isFolder: true).name, "notes")
    }
}
