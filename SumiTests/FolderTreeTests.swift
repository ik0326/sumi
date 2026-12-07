import XCTest

final class FolderTreeTests: XCTestCase {
    private func file(_ path: String) -> FolderNode {
        FolderNode(url: URL(fileURLWithPath: path), isFolder: false, children: nil)
    }

    private func folder(_ path: String, _ children: [FolderNode]) -> FolderNode {
        FolderNode(url: URL(fileURLWithPath: path, isDirectory: true), isFolder: true, children: children)
    }

    private var sample: [FolderNode] {
        [folder("/r/a", [folder("/r/a/b", [file("/r/a/b/x.md")]), file("/r/a/y.md")]),
         folder("/r/c", [file("/r/c/z.md")]),
         file("/r/top.md")]
    }

    func testFoldersLeaveFilesOut() {
        let tree = FolderScanner.folders(of: sample)
        XCTAssertEqual(tree.map(\.name), ["a", "c"])
        XCTAssertEqual(tree[0].children?.map(\.name), ["b"])
        XCTAssertEqual(tree[0].children?.first?.children?.count, 0)
        XCTAssertEqual(tree[1].children?.count, 0)
    }

    func testRowsFollowWhatIsExpanded() {
        let tree = FolderScanner.folders(of: sample)
        XCTAssertEqual(FolderScanner.rows(tree, expanded: []),
                       [FolderRow(path: "/r/a", depth: 0, hasChildren: true),
                        FolderRow(path: "/r/c", depth: 0, hasChildren: false)])
        let open = FolderScanner.rows(tree, expanded: ["/r/a"], depth: 1)
        XCTAssertEqual(open.map(\.path), ["/r/a", "/r/a/b", "/r/c"])
        XCTAssertEqual(open.map(\.depth), [1, 2, 1])
        XCTAssertEqual(open[1].name, "b")
        // A folder inside a closed one stays hidden even when it is marked open.
        XCTAssertEqual(FolderScanner.rows(tree, expanded: ["/r/a/b"]).map(\.path), ["/r/a", "/r/c"])
    }

    func testFoldersOfARealScan() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("sumi-tree-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        for path in ["docs/guide/a.md", "docs/img.png", "b.md", "empty/x.txt", "node_modules/m/n.md"] {
            let url = dir.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data().write(to: url)
        }
        let tree = FolderScanner.folders(of: FolderScanner.scan(dir).nodes)
        XCTAssertEqual(tree.map(\.name), ["docs"])
        XCTAssertEqual(tree.first?.children?.map(\.name), ["guide"])
    }

    func testGuidesSayWhichTreeLinesGoOnBelowEachRow() {
        func row(_ path: String, _ depth: Int) -> FolderRow { FolderRow(path: path, depth: depth, hasChildren: false) }
        // proj / docs / guide, proj / notes, then another opened folder.
        let rows = [row("/p", 0), row("/p/docs", 1), row("/p/docs/guide", 2), row("/p/notes", 1), row("/q", 0)]
        XCTAssertEqual(FolderScanner.guides(for: rows), [
            [],
            [true],          // docs: notes follows, so proj's line goes on (├─)
            [true, false],   // guide: proj's line goes on; it is docs' last subfolder (└─)
            [false],         // notes: proj's last subfolder (└─)
            [],
        ])
    }
}
