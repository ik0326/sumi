# Folders in the Sidebar Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** フォルダ用・ファイル用のウインドウをやめ、フォルダとファイルをメインウインドウ（サイドバー「フォルダ」→ ファイルの一覧 → エディタ）で扱う。CLI の `-n` / `-w` と「最近使った項目」をなくす。0.11.0 として出す。

**Architecture:** 開いたフォルダの一覧（`FolderList`）、フォルダ直下のファイルの一覧（`FolderScanner.listing`）、一覧の冒頭の文（`MarkdownSnippet`）、サイドバーの木（`FolderScanner.folders` / `rows`）は `Shared/` に置き、XCTest で確かめる。App では、開いたフォルダを `OpenedFolders.shared`（UserDefaults の `openedFolders`）が持ち、メインウインドウの `AppState` が「選んだフォルダ・ファイル」を持つ。ファイルはファイル用の `AppState`（`host` にメインの状態）と `FileStores` のストアで、メインウインドウのエディタに出す。開く経路はすべて `FileOpener` → `OpenedFolders.open` → `AppState.show(folder:file:)` → `MainWindow.bringForward`。

**Tech Stack:** Swift 5 / SwiftUI / AppKit（macOS 14+）、XcodeGen、XCTest、CodeMirror（WKWebView。今回は変えない）

**設計書:** `docs/superpowers/specs/2026-12-08-folders-in-sidebar-design.md`

---

## 作業の前に

- ブランチ `feature/folders-in-sidebar` で作業する。push しない
- `git stash list` にある未完成の stash（フォルダ用ウインドウでの Ctrl+H/L）には触らない
- `Sumi.xcodeproj` は `.gitignore` に入っている生成物。ファイルを足したり消したりしたら `xcodegen generate` が要る（下のビルドのコマンドに含まれている）。`Sumi/Info.plist` は xcodegen が書き直すので、変わったらコミットに含める
- ビルド（以下「ビルド」と書いたらこれ）:
  ```sh
  xcodegen generate && xcodebuild -project Sumi.xcodeproj -scheme Sumi -configuration Debug -derivedDataPath build build 2>&1 | grep -E "error:|BUILD (SUCCEEDED|FAILED)"
  ```
  期待: `** BUILD SUCCEEDED **`
- テスト（以下「テスト」と書いたらこれ）:
  ```sh
  xcodebuild test -project Sumi.xcodeproj -scheme Sumi -derivedDataPath build -only-testing:SumiTests 2>&1 | grep -E "error:|Executed|TEST (SUCCEEDED|FAILED)"
  ```
  テストのファイルを足したり消したりしたタスクでは、先に `xcodegen generate` を実行する。今のテストは 54 件
- `Shared/` と `SumiCLI/` では `!`（強制アンラップ）、`try!`、`as!`、`fatalError`、`precondition` を使わない。クラッシュ時のメッセージにソースのパスが埋め込まれ、`scripts/release.sh` のホームフォルダ検査で止まるため（テストのコードでは使ってよい）
- 各タスクの終わりでビルドが通る順に並べてある。途中のタスクでは、古いファイル用ウインドウにノート用のボタンが出るなどの中間の状態がある（Task 10 で消える）
- **画面の確認では、キー入力を送り込まない。** 確認は最後の「画面での確認」でまとめて行う

## ファイル構成

| ファイル | 責務 |
| --- | --- |
| `Shared/FolderList.swift`（新規） | 開いたフォルダの一覧: 加える・外す・重複を除く・含むフォルダを探す・保存形式 |
| `Shared/FolderListing.swift`（新規） | フォルダ直下の Markdown ファイルの一覧（`FolderFile` / `FolderListing`）と、冒頭の文（`MarkdownSnippet`） |
| `Shared/FolderTree.swift`（新規） | サイドバーの木: フォルダだけを取り出し、開閉に合わせて行にする（`FolderRow`） |
| `Shared/CLIProtocol.swift`（変更） | `instance` / `wait` / `WindowTarget` / `windowClosed` をなくす |
| `Shared/RecentList.swift`（削除） | |
| `SumiCLI/main.swift`（変更） | `-n` / `-w` / `Waiter` をなくす |
| `SumiTests/FolderListTests.swift`、`FolderListingTests.swift`、`FolderTreeTests.swift`（新規） | |
| `SumiTests/CLIProtocolTests.swift`（変更）、`RecentListTests.swift`（削除） | |
| `Sumi/Models.swift`（変更） | `SidebarItem.folder(String)` |
| `Sumi/AppState.swift`（変更） | `OpenFile`、ファイル用の状態との受け渡し、選んだフォルダ・ファイル、保存してからの切り替え |
| `Sumi/OpenedFolders.swift`（新規） | 開いたフォルダ（App 全体で1つ）: 保存、読み込み、木、開閉 |
| `Sumi/FileListView.swift`（新規） | 真ん中のファイルの一覧（`FileListView` / `FileRow`）と、ファイルを選んでいないときのエディタ（`FilePlaceholder`） |
| `Sumi/MainWindow.swift`（新規） | メインウインドウだけを前に出す |
| `Sumi/SidebarView.swift`（変更） | 「フォルダ」の欄 |
| `Sumi/SumiApp.swift`（変更） | メインウインドウでファイルを出す、開く要求の受け口、ファイル用・フォルダ用の WindowGroup と「最近使った項目」をなくす |
| `Sumi/EditorPane.swift`、`NoteListView.swift`、`TelescopeView.swift`、`LibraryStore.swift`（変更） | |
| `Sumi/FileEditing.swift`（変更） | `FileOpener` がメインウインドウに渡す。`FileNoteView` をなくす |
| `Sumi/CommandLineBridge.swift`（変更） | `windowClosed` と `DismissOnAppear` をなくす |
| `Sumi/FolderView.swift`、`Sumi/RecentItems.swift`（削除） | |
| `project.yml`、`scripts/ja.py`、`README.md`、`README.ja.md`（変更） | |

---

### Task 1: 開いたフォルダの一覧（FolderList）

**Files:**
- Create: `Shared/FolderList.swift`
- Test: `SumiTests/FolderListTests.swift`

- [ ] **Step 1: 失敗するテストを書く**

`SumiTests/FolderListTests.swift`:

```swift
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
```

- [ ] **Step 2: テストが失敗することを確かめる**

```sh
xcodegen generate && xcodebuild test -project Sumi.xcodeproj -scheme Sumi -derivedDataPath build -only-testing:SumiTests 2>&1 | grep -E "error:|Executed|TEST (SUCCEEDED|FAILED)"
```

期待: `cannot find 'FolderList' in scope` のエラーと `TEST FAILED`

- [ ] **Step 3: 実装する**

`Shared/FolderList.swift`:

```swift
import Foundation

/// The folders opened in the sidebar, in the order they were added.
/// Paths are canonical (see `PathResolver.canonicalPath`); they are saved as an array of strings.
struct FolderList: Equatable {
    private(set) var paths: [String] = []

    init() {}

    /// Reads what `paths` saved. Anything that is not an absolute path, and repeats, are dropped.
    init(paths saved: [String]?) {
        for path in saved ?? [] { add(path) }
    }

    /// Adds `path` at the end unless it is listed already. Returns whether it was added.
    @discardableResult
    mutating func add(_ path: String) -> Bool {
        let path = Self.trimmed(path)
        guard path.hasPrefix("/"), !paths.contains(path) else { return false }
        paths.append(path)
        return true
    }

    mutating func remove(_ path: String) {
        let path = Self.trimmed(path)
        paths.removeAll { $0 == path }
    }

    func contains(_ path: String) -> Bool {
        paths.contains(Self.trimmed(path))
    }

    /// The listed folder that is `path` or holds it, the closest one when several do; nil when none does.
    func owner(of path: String) -> String? {
        let path = Self.trimmed(path)
        return paths
            .filter { path == $0 || path.hasPrefix($0 == "/" ? "/" : $0 + "/") }
            .max { $0.count < $1.count }
    }

    /// No trailing slash, except for the root folder itself.
    private static func trimmed(_ path: String) -> String {
        var path = path
        while path.count > 1, path.hasSuffix("/") { path.removeLast() }
        return path
    }
}
```

- [ ] **Step 4: テストが通ることを確かめる**

テストを実行する。期待: `Executed 61 tests, with 0 failures` と `TEST SUCCEEDED`

- [ ] **Step 5: コミット**

```sh
git add Shared/FolderList.swift SumiTests/FolderListTests.swift
git commit -m "$(cat <<'EOF'
Add the list of folders opened in the sidebar

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
EOF
)"
```

---

### Task 2: フォルダ直下のファイルの一覧と冒頭の文

**Files:**
- Create: `Shared/FolderListing.swift`
- Test: `SumiTests/FolderListingTests.swift`

- [ ] **Step 1: 失敗するテストを書く**

`SumiTests/FolderListingTests.swift`:

```swift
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
```

- [ ] **Step 2: テストが失敗することを確かめる**

`xcodegen generate` のあとテストを実行する。期待: `cannot find 'FolderScanner.listing'`（または `MarkdownSnippet`）のエラーと `TEST FAILED`

- [ ] **Step 3: 実装する**

`Shared/FolderListing.swift`:

```swift
import Foundation

/// A Markdown file directly inside a folder, as the middle list shows it.
struct FolderFile: Identifiable, Equatable, Sendable {
    /// The folder's path joined with the file's name. A link keeps its own path; it is edited through its target.
    let path: String
    var modified: Date?
    /// The start of the text, as the note list shows it (see `MarkdownSnippet`).
    var snippet: String
    var id: String { path }
    var name: String { (path as NSString).lastPathComponent }
}

/// The Markdown files directly inside one folder.
struct FolderListing: Equatable, Sendable {
    var files: [FolderFile] = []
    /// True when the folder held more Markdown files than were listed.
    var truncated = false
    /// True when the folder itself could not be read (moved, deleted, or not allowed).
    var failed = false
}

/// The one-line start of a text that list rows show, for notes and files alike.
enum MarkdownSnippet {
    /// The first 240 characters, with Markdown marks and spaces trimmed from each line's ends,
    /// blank lines dropped, and the lines joined by spaces.
    static func make(_ text: String) -> String {
        text.prefix(240)
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "#>*-`| \t")) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// The start of a file as text: at most `bytes` bytes, read as UTF-8 (a character cut at the end
    /// becomes U+FFFD). Empty when the file cannot be read.
    static func head(of path: String, bytes: Int = 4096) -> String {
        guard let handle = FileHandle(forReadingAtPath: path) else { return "" }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: bytes) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }
}

extension FolderScanner {
    /// The Markdown files directly inside `folder` (not in its subfolders), by name as Finder sorts them.
    /// The same rules as `scan`: hidden files are left out, and a link is listed only when it leads to a
    /// Markdown file (its target decides, not its own name).
    /// - Parameter limit: the most files listed; when there are more, `truncated` is set.
    static func listing(of folder: String, limit: Int = 2000) -> FolderListing {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder) else {
            return FolderListing(failed: true)
        }
        var listing = FolderListing()
        let sorted = names
            .filter { !$0.hasPrefix(".") }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        for name in sorted {
            let path = (folder as NSString).appendingPathComponent(name)
            guard isMarkdownFile(path) else { continue }
            if listing.files.count >= limit {
                listing.truncated = true
                break
            }
            listing.files.append(FolderFile(path: path, modified: modificationDate(path),
                                            snippet: MarkdownSnippet.make(MarkdownSnippet.head(of: path))))
        }
        return listing
    }

    /// A regular file with a Markdown extension, or a link that leads to one.
    static func isMarkdownFile(_ path: String) -> Bool {
        var info = stat()
        guard lstat(path, &info) == 0 else { return false }
        switch info.st_mode & S_IFMT {
        case S_IFREG:
            return CLIProtocol.hasMarkdownExtension(path)
        case S_IFLNK:
            guard stat(path, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { return false }
            return CLIProtocol.isMarkdown(path: path)
        default:
            return false
        }
    }

    /// When the file (a link's target) was last changed.
    private static func modificationDate(_ path: String) -> Date? {
        var info = stat()
        guard stat(path, &info) == 0 else { return nil }
        let time = info.st_mtimespec
        return Date(timeIntervalSince1970: TimeInterval(time.tv_sec) + TimeInterval(time.tv_nsec) / 1_000_000_000)
    }
}
```

- [ ] **Step 4: テストが通ることを確かめる**

テストを実行する。期待: `Executed 68 tests, with 0 failures` と `TEST SUCCEEDED`

- [ ] **Step 5: コミット**

```sh
git add Shared/FolderListing.swift SumiTests/FolderListingTests.swift
git commit -m "$(cat <<'EOF'
List the Markdown files directly in a folder, with the start of their text

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
EOF
)"
```

---

### Task 3: サイドバーの木（フォルダだけ、開閉に合わせた行）

**Files:**
- Create: `Shared/FolderTree.swift`
- Test: `SumiTests/FolderTreeTests.swift`

- [ ] **Step 1: 失敗するテストを書く**

`SumiTests/FolderTreeTests.swift`:

```swift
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
}
```

- [ ] **Step 2: テストが失敗することを確かめる**

`xcodegen generate` のあとテストを実行する。期待: `FolderRow` などが見つからないエラーと `TEST FAILED`

- [ ] **Step 3: 実装する**

`Shared/FolderTree.swift`:

```swift
import Foundation

/// A row of the sidebar's folder tree.
struct FolderRow: Hashable, Sendable {
    let path: String
    let depth: Int
    /// True when the folder has subfolders to show (a disclosure triangle).
    let hasChildren: Bool
    var name: String { (path as NSString).lastPathComponent }
}

extension FolderScanner {
    /// Only the folders of a scan, each of which holds Markdown files somewhere below; files are left out.
    /// A folder without subfolders keeps an empty `children` array.
    static func folders(of nodes: [FolderNode]) -> [FolderNode] {
        nodes.filter(\.isFolder).map { node in
            var folder = node
            folder.children = folders(of: node.children ?? [])
            return folder
        }
    }

    /// The rows for `nodes` (folders only, see `folders(of:)`): each folder, followed by its subfolders'
    /// rows when its path is in `expanded`.
    static func rows(_ nodes: [FolderNode], expanded: Set<String>, depth: Int = 0) -> [FolderRow] {
        nodes.flatMap { node -> [FolderRow] in
            let children = node.children ?? []
            let row = FolderRow(path: node.url.path, depth: depth, hasChildren: !children.isEmpty)
            guard !children.isEmpty, expanded.contains(row.path) else { return [row] }
            return [row] + rows(children, expanded: expanded, depth: depth + 1)
        }
    }
}
```

- [ ] **Step 4: テストが通ることを確かめる**

テストを実行する。期待: `Executed 71 tests, with 0 failures` と `TEST SUCCEEDED`

- [ ] **Step 5: コミット**

```sh
git add Shared/FolderTree.swift SumiTests/FolderTreeTests.swift
git commit -m "$(cat <<'EOF'
Build the sidebar's folder tree from a folder scan

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
EOF
)"
```

---

### Task 4: サイドバーの項目に「フォルダ」を加える

**Files:**
- Modify: `Sumi/Models.swift`（`SidebarItem`）
- Modify: `Sumi/LibraryStore.swift`（`filtered`）
- Modify: `Sumi/NoteListView.swift`（`title`）
- Modify: `Sumi/AppState.swift`（`newNote`）

- [ ] **Step 1: `SidebarItem` に `.folder` を加える**

`Sumi/Models.swift` の `enum SidebarItem` を置き換える:

```swift
enum SidebarItem: Hashable {
    case all
    case book(String)
    case status(NoteStatus)
    case tag(String)
    case trash
    /// A folder opened from outside the library (its canonical path); the middle list shows its Markdown files.
    case folder(String)

    var folderPath: String? {
        if case .folder(let path) = self { return path }
        return nil
    }
}
```

- [ ] **Step 2: switch に場合を足す**

`Sumi/LibraryStore.swift` の `filtered` で、`case .tag(let t):` の2行のあとに加える:

```swift
        case .folder:
            // A folder's list holds files, never notes.
            result = []
```

`Sumi/NoteListView.swift` の `title` で、`case .trash: L("Trash")` のあとに加える:

```swift
        case .folder(let path): (path as NSString).lastPathComponent
```

`Sumi/AppState.swift` の `newNote()` で、

```swift
        case .trash: sidebar = .all
```

を次に置き換える:

```swift
        case .trash, .folder: sidebar = .all
```

- [ ] **Step 3: ビルド**

ビルドする。期待: `** BUILD SUCCEEDED **`

- [ ] **Step 4: コミット**

```sh
git add Sumi/Models.swift Sumi/LibraryStore.swift Sumi/NoteListView.swift Sumi/AppState.swift
git commit -m "$(cat <<'EOF'
Add a folder item to the sidebar's selection

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
EOF
)"
```

---

### Task 5: メインウインドウの状態でファイルを開く仕組み

ファイル用の `AppState` を作ってエディタだけに使い、コマンドを受け渡す。選んだフォルダの一覧を読み、切り替えの前に保存する。画面はまだ変えない。

**Files:**
- Modify: `Sumi/AppState.swift`
- Modify: `Sumi/LibraryStore.swift`（`forgetFile`）
- Modify: `Sumi/FileEditing.swift`（`FileStores`、`FileNoteView.save`）

- [ ] **Step 1: 消えたファイルに書かないようにする（LibraryStore）**

`Sumi/LibraryStore.swift` で、`@ObservationIgnored private var fileSession: FileSession?` の次の行に加える:

```swift
    /// Set when the file was deleted or moved: saving would bring it back, so nothing is written any more.
    @ObservationIgnored private(set) var fileGone = false
```

`reloadFile()` の前に加える:

```swift
    /// Stops writing to the file: it was deleted or moved, and saving would bring it back.
    func forgetFile() {
        saveTask?.cancel()
        dirtyNotes.removeAll()
        fileGone = true
    }
```

`flush()` の

```swift
            if dirtyNotes.contains(Self.fileNoteID), let note = notes[Self.fileNoteID] {
```

を次に置き換える:

```swift
            if !fileGone, dirtyNotes.contains(Self.fileNoteID), let note = notes[Self.fileNoteID] {
```

- [ ] **Step 2: FileStores が消えたファイルのストアを渡さないようにする**

`Sumi/FileEditing.swift` の `FileStores.store(for:)` で、

```swift
        if let live = stores[path]?.store {
```

を次に置き換える:

```swift
        // A store whose file went away writes nothing any more; a file back in its place gets a new one.
        if let live = stores[path]?.store, !live.fileGone {
```

- [ ] **Step 3: `OpenFile` を加える**

`Sumi/AppState.swift` の `enum TelescopeMode` の前に加える:

```swift
/// A Markdown file shown in the main window's editor, edited in place through its own store.
@MainActor
final class OpenFile {
    let path: String
    let store: LibraryStore
    /// The editor's state: the store's one note and the view mode. Window-wide commands go to its `host`.
    let app: AppState

    init(path: String, store: LibraryStore, app: AppState) {
        self.path = path
        self.store = store
        self.app = app
    }
}
```

- [ ] **Step 4: 状態を加える**

`AppState` の

```swift
    var sidebar: SidebarItem? = .all {
        didSet { if sidebar != oldValue { tagFilter = [] } }
    }
```

を次に置き換える:

```swift
    var sidebar: SidebarItem? = .all {
        didSet {
            guard sidebar != oldValue else { return }
            tagFilter = []
            folderChanged(from: oldValue?.folderPath)
        }
    }
```

`var viewMode: ViewMode = .edit` を次に置き換える:

```swift
    /// Shared by the main window and the file shown in it: switching to preview stays when going back to notes.
    var viewMode: ViewMode = .edit {
        didSet {
            guard viewMode != oldValue else { return }
            host?.viewMode = viewMode
            file?.app.viewMode = viewMode
        }
    }
```

`@ObservationIgnored private var telescopeFromEditor = false` の次に加える:

```swift

    /// On the state of a file shown in the main window: the main window's state. Commands about the window
    /// (moving between panes, Telescope, new notes…) are handed to it.
    @ObservationIgnored weak var host: AppState?
    /// The file chosen in the folder's list (its path). The editor shows it once the previous file is saved.
    private(set) var selectedFile: String?
    /// The file in the editor, instead of a note.
    private(set) var file: OpenFile?
    /// The chosen file when it could not be opened (not UTF-8).
    private(set) var fileFailed: String?
    /// The Markdown files directly in the selected folder; nil while they are read.
    private(set) var folderListing: FolderListing?
    @ObservationIgnored private var listingGeneration = 0

    /// The state of what the editor shows: the open file's, or this one.
    var editing: AppState { file?.app ?? self }
```

- [ ] **Step 5: コマンドを受け渡す**

`private static let libraryOnly: Set<String> = [` の前に加える:

```swift
    /// Handled by the main window's state even while a file is shown; a file's state hands them over.
    /// Everything else is about the text and goes to the file's state. The two never overlap, so a command
    /// is never handed back and forth.
    private static let windowCommands: Set<String> = [
        "core:new-note", "application:quick-note", "application:new-quick-note", "core:new-notebook",
        "core:choose-template", "view:toggle-distraction-free", "view:toggle-sidebar", "window:toggle-always-on-top",
        "application:install-command-line", "application:uninstall-command-line",
        "core:find", "core:find-global", "core:find-clear", "core:clear-tag-filter",
        "core:toggle-telescope", "core:show-telescope", "core:telescope-commands", "core:telescope-notebooks",
        "core:telescope-tags", "core:telescope-toc", "ai:menu",
        "core:navigate-back", "core:navigate-forward", "core:open-next-note", "core:open-prev-note",
        "core:open-first-note", "core:sidebar-focus", "core:focus-note-list-bar",
    ]

    private static let noteOnly: Set<String> = [
        "core:delete-note", "core:duplicate-note", "core:pin-note-to-top", "editor:focus-tags", "editor:focus-title",
        "core:show-editor-action-menu", "core:show-revisions", "editor:copy-link", "ai:title", "ai:tags",
    ]

    /// About a library note's title, place and metadata; a file has none of these.
    static func isNoteOnly(_ id: String) -> Bool {
        noteOnly.contains(id) || id.hasPrefix("editor:change-note-status-")
    }
```

`func run(_ id: String) {` の直後（`if store.fileURL != nil, Self.libraryOnly…` の前）に加える:

```swift
        if let host {
            // A file shown in the main window: moving around and window-wide commands are the window's.
            if Self.windowCommands.contains(id) {
                host.run(id)
                return
            }
            if Self.isNoteOnly(id) {
                NSSound.beep()
                return
            }
        } else if let file, !Self.windowCommands.contains(id) {
            // Everything about the text goes to the file's editor.
            file.app.run(id)
            return
        }
```

`run` の switch の中を次のとおり変える。

```swift
        case "ai:menu": if selectedNote != nil { showTelescope(.ai) }
```
→
```swift
        case "ai:menu": if editing.selectedNote != nil { showTelescope(.ai) }
```

```swift
        case "core:find-global":
            sidebar = .all
            focusSearch()
```
→
```swift
        case "core:find-global":
            // From a folder, focusSearch goes to All Notes itself.
            if sidebar?.folderPath == nil { sidebar = .all }
            focusSearch()
```

```swift
        case "core:telescope-toc": if selectedNote != nil { showTelescope(.toc) }
```
→
```swift
        case "core:telescope-toc": if editing.selectedNote != nil { showTelescope(.toc) }
```

```swift
        case "core:open-first-note": selectedNoteID = currentList().first?.id
```
→
```swift
        case "core:open-first-note":
            if sidebar?.folderPath != nil {
                select(file: folderListing?.files.first?.path)
            } else {
                selectedNoteID = currentList().first?.id
            }
```

- [ ] **Step 6: 新規ノート、検索、次・前、ノートを開く、読み込み、Telescope を合わせる**

`newNote()` を次に置き換える（フォルダから来たときは、ノートのエディタが新しく現れてからタイトルに移る）:

```swift
    func newNote() {
        var bookId: String?
        var status = NoteStatus.none
        var tagIds: [String] = []
        let fromFolder = sidebar?.folderPath != nil
        switch sidebar ?? .all {
        case .book(let id): bookId = id
        case .status(let s): status = s
        case .tag(let t): tagIds = [t]
        case .trash, .folder: sidebar = .all
        case .all: break
        }
        if bookId == nil { bookId = workspace }
        for t in tagFilter where !tagIds.contains(t) { tagIds.append(t) }
        search = ""
        if viewMode == .preview { viewMode = .edit }
        selectedNoteID = store.createNote(bookId: bookId, status: status, tagIds: tagIds)
        if fromFolder {
            // The note editor replaces the folder's views first; a request made now would not reach it.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self.titleFocusRequest += 1 }
        } else {
            titleFocusRequest += 1
        }
    }
```

`step(_:)` を次に置き換える:

```swift
    private func step(_ delta: Int) {
        if sidebar?.folderPath != nil {
            let paths = folderListing?.files.map(\.path) ?? []
            guard !paths.isEmpty else { return }
            let i = paths.firstIndex { $0 == selectedFile }
            select(file: i.map { paths[min(max($0 + delta, 0), paths.count - 1)] } ?? paths.first)
            return
        }
        let list = currentList()
        guard !list.isEmpty else { return }
        guard let i = list.firstIndex(where: { $0.id == selectedNoteID }) else {
            selectedNoteID = list.first?.id
            return
        }
        selectedNoteID = list[min(max(i + delta, 0), list.count - 1)].id
    }
```

`open(noteID:)` の先頭（`guard let note = store.notes[id] else {` の前）に加える:

```swift
        // A link in a file opens the library's note in the main window.
        if let host {
            host.open(noteID: id)
            return
        }
```

`focusSearch()` を次に置き換える:

```swift
    func focusSearch() {
        exitDistractionFree()
        // Notes are searched; a folder's list has no search field. The note list appears first.
        if sidebar?.folderPath != nil {
            sidebar = .all
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self.searchFocusRequest += 1 }
        } else {
            searchFocusRequest += 1
        }
    }
```

`showTelescope(_:)` と `closeTelescope(restoreFocus:)` で、`editor.hasFocus` を `editing.editor.hasFocus` に、`self.editor.focus()` を `self.editing.editor.focus()` に変える:

```swift
    func showTelescope(_ mode: TelescopeMode) {
        if telescope == nil { telescopeFromEditor = editing.editor.hasFocus }
        telescope = mode
    }
```

```swift
    func closeTelescope(restoreFocus: Bool = true) {
        telescope = nil
        if restoreFocus, telescopeFromEditor {
            DispatchQueue.main.async { self.editing.editor.focus() }
        }
    }
```

`importMarkdown()` の最後の行

```swift
        if let last { selectedNoteID = last }
```

を次に置き換える（フォルダを選んでいるときは、ノートの一覧に移って見せる）:

```swift
        if let last { open(noteID: last) }
```

- [ ] **Step 7: 保存・切り替え・一覧の読み込みを加える**

`// MARK: Print / HTML` の前に加える:

```swift
    // MARK: Files

    /// Starts saving what an editor shows and returns the task that finishes it: the editor first hands over
    /// the text it has not sent yet (typing is sent 200 ms after it stops), then the store is written.
    /// The web view and the store are held until then, so the editor may be taken away at once.
    @discardableResult
    static func save(store: LibraryStore, app: AppState) -> Task<Void, Never> {
        let webView = app.editor.webView
        return Task {
            _ = await app.editor.eval("window.sumi.flush(); true")
            withExtendedLifetime(webView) {}
            store.flush()
        }
    }

    /// Saves what the editor shows now: the open file, or the selected note.
    @discardableResult
    func saveEditor() -> Task<Void, Never> {
        Self.save(store: editing.store, app: editing)
    }

    /// Shows a file of the selected folder in the editor once the file shown now is saved.
    /// While that save runs, a later choice wins. nil takes the file away.
    func select(file path: String?) {
        selectedFile = path
        fileFailed = nil
        guard path != file?.path else { return }
        let saving = file.map { Self.save(store: $0.store, app: $0.app) }
        Task {
            await saving?.value
            guard selectedFile == path else { return }
            openEditor(path)
        }
    }

    private func openEditor(_ path: String?) {
        // Edits that reached the store while it was being saved are written too.
        file?.store.flush()
        guard let path else {
            file = nil
            return
        }
        guard let store = FileStores.store(for: URL(fileURLWithPath: path)) else {
            file = nil
            fileFailed = path
            return
        }
        let state = AppState(store: store)
        state.selectedNoteID = LibraryStore.fileNoteID
        state.viewMode = viewMode
        state.host = self
        file = OpenFile(path: path, store: store, app: state)
    }

    /// Saves the file in the editor and takes it away (its folder was left or removed).
    func closeFile() {
        selectedFile = nil
        fileFailed = nil
        guard let shown = file else { return }
        Self.save(store: shown.store, app: shown.app)
        file = nil
    }

    /// Reads the selected folder's files again, off the main thread. Only the newest read is used.
    func reloadFolder() {
        guard let path = sidebar?.folderPath else { return }
        listingGeneration += 1
        let generation = listingGeneration
        Task {
            let listing = await Task.detached(priority: .userInitiated) { FolderScanner.listing(of: path) }.value
            guard generation == listingGeneration, sidebar?.folderPath == path else { return }
            folderListing = listing
            // The shown file was deleted or moved meanwhile: close it without saving, which would bring it back.
            // The shown and the chosen file differ while a switch waits for a save: each is checked on its own.
            if let shown = file, PathResolver.canonicalPath(shown.path) == nil {
                shown.store.forgetFile()
                file = nil
            }
            if let selected = selectedFile, PathResolver.canonicalPath(selected) == nil {
                selectedFile = nil
            }
        }
    }

    /// Entering, leaving or switching folders: what the editor shows is saved before it is replaced.
    private func folderChanged(from old: String?) {
        let new = sidebar?.folderPath
        guard old != nil || new != nil else { return }
        if old == nil {
            // The note editor gives way to the folder's files.
            saveEditor()
            selectedNoteID = nil
        } else {
            closeFile()
        }
        folderListing = nil
        reloadFolder()
    }
```

- [ ] **Step 8: FileNoteView の保存をここに寄せる**

`Sumi/FileEditing.swift` の `FileNoteView.save(store:app:)` の中身を次に置き換える（`FileNoteView` は Task 10 で消す）:

```swift
    @MainActor
    static func save(store: LibraryStore, app: AppState) -> Task<Void, Never> {
        AppState.save(store: store, app: app)
    }
```

- [ ] **Step 9: ビルド**

ビルドする。期待: `** BUILD SUCCEEDED **`

- [ ] **Step 10: コミット**

```sh
git add Sumi/AppState.swift Sumi/LibraryStore.swift Sumi/FileEditing.swift
git commit -m "$(cat <<'EOF'
Let the main window's state show a folder's files and edit one of them

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
EOF
)"
```

---

### Task 6: 開いたフォルダ（OpenedFolders）

**Files:**
- Create: `Sumi/OpenedFolders.swift`
- Modify: `Sumi/AppState.swift`（`show(folder:file:)`、`open(file:)`）

- [ ] **Step 1: OpenedFolders を作る**

`Sumi/OpenedFolders.swift`:

```swift
import AppKit
import Observation

/// The folders in the sidebar's Folders section. One list for the whole app, kept across launches.
@MainActor @Observable
final class OpenedFolders {
    static let shared = OpenedFolders()
    private static let key = "openedFolders"

    private(set) var list: FolderList
    /// Each opened folder's subfolders that hold Markdown files somewhere below, from its last scan.
    private(set) var trees: [String: [FolderNode]] = [:]
    /// The Markdown files in each opened folder's tree, for Telescope.
    private(set) var files: [String: Set<URL>] = [:]
    /// Opened folders that could not be read at their last scan: moved, deleted or not allowed.
    private(set) var unavailable: Set<String> = []
    /// Folders whose subfolders are shown (until the app quits).
    var expanded: Set<String> = []
    /// Bumped per scan of a folder; only the newest scan's result is used, as an older one can finish last.
    @ObservationIgnored private var generations: [String: Int] = [:]

    private init() {
        list = FolderList(paths: UserDefaults.standard.stringArray(forKey: Self.key))
        // Open Recent was replaced by this list in 0.11.
        UserDefaults.standard.removeObject(forKey: "recentItems")
        rescanAll()
    }

    var paths: [String] { list.paths }

    /// Every Markdown file in the opened folders' trees, once each: a folder opened inside another
    /// opened folder lists its files twice.
    var allFiles: [URL] {
        var byPath: [String: URL] = [:]
        for url in files.values.joined() { byPath[url.path] = url }
        return Array(byPath.values)
    }

    /// The rows of the Folders section: each opened folder, and its subfolders when it is expanded.
    var rows: [FolderRow] {
        list.paths.flatMap { root -> [FolderRow] in
            let tree = trees[root] ?? []
            let row = FolderRow(path: root, depth: 0, hasChildren: !tree.isEmpty)
            guard expanded.contains(root) else { return [row] }
            return [row] + FolderScanner.rows(tree, expanded: expanded, depth: 1)
        }
    }

    /// Makes the folder at `path` (canonical) selectable: inside an opened folder, the folders above it are
    /// expanded; otherwise it is added. The folder that holds it is read again either way.
    func open(_ path: String) {
        if let owner = list.owner(of: path) {
            expand(towards: path, from: owner)
            rescan(owner)
            return
        }
        list.add(path)
        save()
        rescan(path)
    }

    /// Takes a folder out of the sidebar. The folder and its files are not touched.
    func remove(_ path: String) {
        list.remove(path)
        save()
        trees[path] = nil
        files[path] = nil
        unavailable.remove(path)
        generations[path] = nil
        expanded = expanded.filter { $0 != path && !$0.hasPrefix(path + "/") }
    }

    func rescanAll() {
        list.paths.forEach(rescan)
    }

    /// Reads one opened folder again, off the main thread.
    func rescan(_ root: String) {
        let generation = (generations[root] ?? 0) + 1
        generations[root] = generation
        Task {
            let scan = await Task.detached(priority: .utility) {
                FolderScanner.scan(URL(fileURLWithPath: root, isDirectory: true))
            }.value
            guard generations[root] == generation, list.contains(root) else { return }
            trees[root] = FolderScanner.folders(of: scan.nodes)
            files[root] = scan.files
            if scan.failed { unavailable.insert(root) } else { unavailable.remove(root) }
        }
    }

    /// Expands the folders from `owner` down to the one holding `path`, so `path`'s row shows.
    private func expand(towards path: String, from owner: String) {
        var folder = (path as NSString).deletingLastPathComponent
        var opened = expanded
        while folder.count >= owner.count, folder.hasPrefix(owner) {
            opened.insert(folder)
            if folder == owner { break }
            folder = (folder as NSString).deletingLastPathComponent
        }
        expanded = opened
    }

    private func save() {
        UserDefaults.standard.set(list.paths, forKey: Self.key)
    }
}
```

- [ ] **Step 2: フォルダとファイルを見せる入口を AppState に加える**

`Sumi/AppState.swift` の `// MARK: Files` の節の終わり（`folderChanged(from:)` のあと）に加える:

```swift
    /// Shows an opened folder in the middle list and, when given, one of its files in the editor.
    func show(folder: String, file path: String?) {
        // Folders are not shown inside a workspace or in distraction-free mode.
        workspace = nil
        search = ""
        exitDistractionFree()
        sidebarVisible = true
        if sidebar == .folder(folder) {
            reloadFolder()
        } else {
            sidebar = .folder(folder)
        }
        if let path { select(file: path) }
    }

    /// Opens a Markdown file found in an opened folder (Telescope): its folder in the list, the file in the editor.
    func open(file path: String) {
        let folder = (path as NSString).deletingLastPathComponent
        OpenedFolders.shared.open(folder)
        show(folder: folder, file: path)
    }
```

- [ ] **Step 3: ビルド**

ビルドする。期待: `** BUILD SUCCEEDED **`

- [ ] **Step 4: コミット**

```sh
git add Sumi/OpenedFolders.swift Sumi/AppState.swift
git commit -m "$(cat <<'EOF'
Keep the opened folders across launches and scan their trees

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
EOF
)"
```

---

### Task 7: サイドバーの「フォルダ」の欄

**Files:**
- Modify: `Sumi/SidebarView.swift`

- [ ] **Step 1: 欄を加える**

`SidebarView` の `private var tagEntries: [Tag] { … }` のあとに加える:

```swift
    private var folders: OpenedFolders { OpenedFolders.shared }
```

`body` の List の中で、ノートブックの `Section { … } header: { … }` の閉じ括弧のあと（`Section("Status") {` の前）に加える:

```swift
            if app.workspace == nil, !folders.paths.isEmpty {
                Section {
                    ForEach(folders.rows, id: \.self) { row in
                        folderRow(row)
                    }
                } header: {
                    HStack {
                        Text("Folders")
                        Spacer()
                        headerButton("plus", "Open…") { FileOpener.shared.choose() }
                    }
                }
            }
```

- [ ] **Step 2: 行と操作を加える**

`private func bookRow(` の前に加える:

```swift
    /// A folder of the Folders section. Like notebooks, a triangle opens and closes its subfolders.
    private func folderRow(_ row: FolderRow) -> some View {
        let unavailable = folders.unavailable.contains(row.path)
        return HStack(spacing: 2) {
            if row.hasChildren {
                Button {
                    setExpanded(row.path, !folders.expanded.contains(row.path))
                } label: {
                    Image(systemName: folders.expanded.contains(row.path) ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 12, height: 16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                Color.clear.frame(width: 12, height: 1)
            }
            Label {
                Text(row.name).lineLimit(1)
                    .foregroundStyle(unavailable ? Color.secondary : Color.primary)
            } icon: {
                Image(systemName: unavailable ? "folder.badge.questionmark" : "folder")
                    .foregroundStyle(unavailable ? Color.secondary : Color.accentColor)
            }
        }
        .padding(.leading, CGFloat(row.depth) * 14 - 6)
        .help((row.path as NSString).abbreviatingWithTildeInPath)
        .tag(SidebarItem.folder(row.path))
        .contextMenu {
            Button("Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: row.path)])
            }
            .disabled(unavailable)
            if row.depth == 0 {
                Divider()
                Button("Remove from Sidebar") { removeFolder(row.path) }
            }
        }
    }

    private func setExpanded(_ path: String, _ open: Bool) {
        if open {
            OpenedFolders.shared.expanded.insert(path)
        } else {
            OpenedFolders.shared.expanded.remove(path)
        }
    }

    /// Takes an opened folder out of the sidebar; when the selection is in it, All Notes is shown
    /// (the file in the editor is saved and closed first).
    private func removeFolder(_ path: String) {
        if let selected = app.sidebar?.folderPath, folders.list.owner(of: selected) == path {
            app.sidebar = .all
        }
        OpenedFolders.shared.remove(path)
    }
```

- [ ] **Step 3: キー操作に加える**

`move(_:)` の

```swift
        items += bookEntries.map { .book($0.book.id) }
```

の次の行に加える:

```swift
        if app.workspace == nil { items += folders.rows.map { .folder($0.path) } }
```

`.onKeyPress(phases: [.down, .repeat]) { press in` の中で、Ctrl+L の `if` の次（`guard press.modifiers.isEmpty else { return .ignored }` の前）に加える:

```swift
            // → and ← open and close a folder's subfolders, like a disclosure triangle.
            if let path = app.sidebar?.folderPath, press.key == .rightArrow || press.key == .leftArrow,
               press.modifiers.isDisjoint(with: [.command, .option, .control, .shift]) {
                let open = press.key == .rightArrow
                guard folders.expanded.contains(path) != open,
                      folders.rows.contains(where: { $0.path == path && $0.hasChildren }) else { return .ignored }
                setExpanded(path, open)
                return .handled
            }
```

- [ ] **Step 4: ビルド**

ビルドする。期待: `** BUILD SUCCEEDED **`

（この時点ではフォルダを開く手段がまだないので、欄は出ない。画面は Task 10 のあとで確かめる）

- [ ] **Step 5: コミット**

```sh
git add Sumi/SidebarView.swift
git commit -m "$(cat <<'EOF'
Show the opened folders in the sidebar

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
EOF
)"
```

---

### Task 8: ファイルの一覧とエディタをメインウインドウに出す

**Files:**
- Create: `Sumi/FileListView.swift`
- Modify: `Sumi/SumiApp.swift`（`ContentView`）
- Modify: `Sumi/EditorPane.swift`（ツールバー）
- Modify: `Sumi/NoteListView.swift`（戻ったときの選択、冒頭の文）
- Modify: `Sumi/FileEditing.swift`（`WindowCloseObserver`）

- [ ] **Step 1: FileListView を作る**

`Sumi/FileListView.swift`:

```swift
import SwiftUI

/// The middle list while a folder is selected: the Markdown files directly in it, by name.
/// Keys work as in the note list.
struct FileListView: View {
    @Environment(AppState.self) private var app
    @FocusState private var focused: Bool

    private var folderName: String {
        app.sidebar?.folderPath.map { ($0 as NSString).lastPathComponent } ?? ""
    }

    var body: some View {
        let listing = app.folderListing
        let files = listing?.files ?? []

        List(selection: Binding(get: { app.selectedFile }, set: { app.select(file: $0) })) {
            ForEach(files) { file in
                FileRow(file: file, liveText: liveText(for: file.path))
                    .tag(file.path)
            }
            if listing?.truncated == true {
                Text("Too many files to show them all.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .contextMenu(forSelectionType: String.self) { paths in
            if !paths.isEmpty {
                Button("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting(paths.map { URL(fileURLWithPath: $0) })
                }
            }
        } primaryAction: { paths in
            // Double-click: the file in distraction-free mode, as for notes.
            guard let path = paths.first else { return }
            app.select(file: path)
            withAnimation { app.distractionFree = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { app.editing.editor.focus() }
        }
        .listStyle(.inset)
        .focused($focused)
        .onKeyPress(phases: [.down, .repeat]) { press in
            if press.modifiers == .control {
                switch press.key.character {
                case "h", "\u{8}": app.run("core:sidebar-focus"); return .handled
                case "l", "\u{c}": return focusEditor()
                default: return .ignored
                }
            }
            if press.modifiers.contains(.command) {
                switch press.key {
                case .leftArrow: app.run("core:navigate-back"); return .handled
                case .rightArrow: app.run("core:navigate-forward"); return .handled
                default: return .ignored
                }
            }
            guard press.modifiers.isEmpty || press.modifiers == .shift else { return .ignored }
            switch press.characters {
            case "j": app.run("core:open-next-note"); return .handled
            case "k": app.run("core:open-prev-note"); return .handled
            case "g": app.select(file: files.first?.path); return .handled
            case "G": app.select(file: files.last?.path); return .handled
            case "h": app.run("core:sidebar-focus"); return .handled
            case "\r", "l", "i": return focusEditor()
            default: return .ignored
            }
        }
        .overlay {
            if listing?.failed == true {
                ContentUnavailableView("This folder could not be opened", systemImage: "folder.badge.questionmark",
                                       description: Text("It may have been moved or deleted, or Sumi may not be allowed to read it."))
            } else if listing != nil, files.isEmpty {
                ContentUnavailableView("No Markdown Files", systemImage: "doc.text")
            }
        }
        .navigationTitle(folderName)
        .onChange(of: app.listFocusRequest) {
            NSApp.keyWindow?.makeFirstResponder(nil)
            if app.selectedFile == nil { app.select(file: files.first?.path) }
            focused = true
        }
    }

    /// Moves to the editor once it shows the selected file.
    private func focusEditor() -> KeyPress.Result {
        guard let selected = app.selectedFile, app.file?.path == selected else { return .ignored }
        app.editing.editor.focus()
        return .handled
    }

    /// The shown file's text as edited, so its row follows the typing.
    private func liveText(for path: String) -> String? {
        guard let file = app.file, file.path == path else { return nil }
        return file.store.notes[LibraryStore.fileNoteID]?.body
    }
}

/// A file in the list, shaped like a note's row: name, date, and the start of the text.
struct FileRow: View {
    let file: FolderFile
    var liveText: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(file.name)
                .font(.headline)
                .lineLimit(1)
            if let modified = file.modified {
                Text(modified.formatted(.relative(presentation: .named)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            let snippet = liveText.map(MarkdownSnippet.make) ?? file.snippet
            if !snippet.isEmpty {
                Text(snippet).font(.callout).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .padding(.vertical, 4)
    }
}

/// The editor's place while a folder is selected and no file is shown.
struct FilePlaceholder: View {
    @Environment(AppState.self) private var app

    var body: some View {
        if app.fileFailed != nil {
            ContentUnavailableView("This file could not be opened", systemImage: "doc.questionmark",
                                   description: Text("Sumi opens Markdown files saved as UTF-8."))
        } else if app.selectedFile != nil {
            // The chosen file opens once the previous one is saved.
            Color.clear
        } else {
            ContentUnavailableView("Choose a File", systemImage: "doc.text",
                                   description: Text("Choose a file from the list."))
        }
    }
}
```

- [ ] **Step 2: ContentView で一覧とエディタを切り替える**

`Sumi/SumiApp.swift` の `ContentView.body` の `detail:` の中を次に置き換える:

```swift
        } detail: {
            HStack(spacing: 0) {
                if !app.distractionFree {
                    Group {
                        if app.sidebar?.folderPath != nil {
                            FileListView()
                        } else {
                            NoteListView()
                        }
                    }
                    .frame(width: listWidth)
                    .modifier(ThemedPane(part: .list))
                    Divider()
                        .overlay {
                            Color.clear
                                .frame(width: 9)
                                .contentShape(Rectangle())
                                .onHover { inside in
                                    if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
                                }
                                .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global).onChanged { v in
                                    if dragStart == nil { dragStart = listWidth }
                                    listWidth = min(max((dragStart ?? listWidth) + v.translation.width, 220), 520)
                                }.onEnded { _ in dragStart = nil })
                        }
                }
                editor
                    .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)
                    .modifier(ThemedPane(part: .editor))
            }
        }
        .modifier(NoteWindowChrome(app: app))
        // Closing the window takes its editor away: what was typed in the last 200 ms is saved first.
        .background(WindowCloseObserver { _ = app.saveEditor() })
        .onChange(of: app.selectedNoteID) { old, new in
            app.recordHistory(from: old, to: new)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // Files may have been added, changed or removed meanwhile.
            app.reloadFolder()
            OpenedFolders.shared.rescanAll()
        }
```

（元の `.modifier(NoteWindowChrome(app: app))` と `.onChange(of: app.selectedNoteID) { … }` は上に含めたので、重ならないよう消す。`.onAppear { … }` 以降はそのまま残す）

`ContentView` の `applyTheme()` の前に加える:

```swift
    /// A file of a folder when one is shown, otherwise the selected note.
    @ViewBuilder
    private var editor: some View {
        if let file = app.file {
            EditorPane()
                .environment(file.store)
                .environment(file.app)
                // One editor per opened file: a file opened again gets a new state, and its editor must be new too.
                .id(ObjectIdentifier(file))
                .sheet(item: Binding(get: { file.app.ai }, set: { file.app.ai = $0 })) { request in
                    AIPanelView(request: request)
                        .environment(file.store)
                        .environment(file.app)
                }
        } else if app.sidebar?.folderPath != nil {
            FilePlaceholder()
        } else {
            EditorPane()
        }
    }
```

- [ ] **Step 3: 閉じて開き直したウインドウでも保存されるようにする**

`Sumi/FileEditing.swift` の `WindowCloseObserver.ObserverView.viewDidMoveToWindow()` を次に置き換える（メインウインドウは閉じたあと開き直せるため、ウインドウに付くたびに見張り直す）:

```swift
        /// The view is not in a window when it is made; it is attached later, and again when the
        /// window is opened again after a close.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopObserving()
            guard let window else { return }
            fired = false
            observer = NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.windowWillClose() }
            }
        }
```

- [ ] **Step 4: ツールバーをファイルでも使えるようにする**

`Sumi/EditorPane.swift` の `.toolbar { … }` を次に置き換える（戻る・進む・集中モードはウインドウの操作なので、ファイルでも出す。ノートの操作のメニューはノートだけ）:

```swift
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button { app.run("core:navigate-back") } label: { Image(systemName: "chevron.left") }
                    .help("Back (⌘←)")
                Button { app.run("core:navigate-forward") } label: { Image(systemName: "chevron.right") }
                    .help("Forward (⌘→)")
            }
            ToolbarItemGroup {
                Picker("View", selection: $app.viewMode) {
                    Image(systemName: "pencil").tag(ViewMode.edit).help("Editor")
                    Image(systemName: "rectangle.split.2x1").tag(ViewMode.split).help("Side by Side (⌘P)")
                    Image(systemName: "eye").tag(ViewMode.preview).help("Preview (⌘E)")
                }
                .pickerStyle(.segmented)
                // A file's state hands both to the main window's state, so the icons show that state.
                Button { app.run("window:toggle-always-on-top") } label: {
                    Image(systemName: (app.host ?? app).alwaysOnTop ? "pin.fill" : "pin")
                }
                .help("Float on Top (⌃⌘T)")
                Button { app.run("view:toggle-distraction-free") } label: {
                    Image(systemName: (app.host ?? app).distractionFree
                          ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                }
                .help("Distraction Free (⌘⇧D)")
                if let note, store.fileURL == nil {
                    Menu {
                        NoteActions(note: note)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .help("Note Actions (⌘J)")
                }
            }
        }
```

ファイルの状態の `alwaysOnTop` と `distractionFree` は使われない（どちらのボタンも `run` でメインの状態に渡る）ので、アイコンは `app.host ?? app` の値を映す。`host` は `@ObservationIgnored` だが、たどった先のメインの状態の `alwaysOnTop` / `distractionFree` は観測される。

- [ ] **Step 5: ノートの一覧に戻ったとき、最後に見ていたノートを選ぶ**

`Sumi/NoteListView.swift` の

```swift
        .onAppear { ensureSelection(notes) }
        .onChange(of: app.sidebar) {
            // Come back to the note last viewed in this list.
            let notes = self.notes
            if let sidebar = app.sidebar, let last = app.lastViewed[sidebar], notes.contains(where: { $0.id == last }) {
                app.select(last)
            } else {
                ensureSelection(notes)
            }
        }
```

を次に置き換える（フォルダから戻ると一覧は作り直されるので、現れたときにも同じことをする）:

```swift
        .onAppear { restoreSelection() }
        .onChange(of: app.sidebar) { restoreSelection() }
```

`private func ensureSelection(` の前に加える:

```swift
    /// Comes back to the note last viewed in this list, or keeps a note selected.
    private func restoreSelection() {
        let notes = self.notes
        if let sidebar = app.sidebar, let last = app.lastViewed[sidebar], notes.contains(where: { $0.id == last }) {
            app.select(last)
        } else {
            ensureSelection(notes)
        }
    }
```

`NoteRow` の `snippet` を、ファイルの一覧と同じ作り方にする:

```swift
    private var snippet: String { MarkdownSnippet.make(note.body) }
```

- [ ] **Step 6: ビルド**

ビルドする。期待: `** BUILD SUCCEEDED **`

- [ ] **Step 7: コミット**

```sh
git add Sumi/FileListView.swift Sumi/SumiApp.swift Sumi/EditorPane.swift Sumi/NoteListView.swift Sumi/FileEditing.swift
git commit -m "$(cat <<'EOF'
Show a folder's files and the chosen file in the main window

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
EOF
)"
```

---

### Task 9: Telescope

ファイルを表示中は、目次と AI をファイルに対して行う。開いたフォルダのファイルを候補に出す（「最近使った項目」の代わり）。

**Files:**
- Modify: `Sumi/TelescopeView.swift`
- Modify: `Sumi/OpenedFolders.swift`（`allFiles` から重複を除く。Task 6 のコードは直してある）

`~/proj` と `~/proj/docs` の両方を開くと、同じファイルが2つの木に入る。そのままでは Telescope の行の `id` が重なるため、`allFiles` はパスごとに1つにする。

- [ ] **Step 1: 見出しをエディタに出ているものから取る**

`headings` の1行目を変える:

```swift
        guard let body = app.editing.selectedNote?.body else { return [] }
```

- [ ] **Step 2: 最近使った項目の代わりにフォルダのファイルを出す**

`case .all:` の中の、

```swift
            // Recent files and folders only when something is typed, so ⌘K ↩ still opens the latest note.
            out = q.isEmpty ? [] : RecentItems.shared.entries.map { entry in
                Item(id: "recent:" + entry.path, icon: entry.isFolder ? "folder" : "doc",
                     title: entry.name, detail: (entry.path as NSString).abbreviatingWithTildeInPath) {
                    RecentItems.shared.open(entry)
                }
            }
```

を次に置き換える:

```swift
            // Files of the opened folders only when something is typed, so ⌘K ↩ still opens the latest note.
            out = q.isEmpty ? [] : OpenedFolders.shared.allFiles
                .filter { matches($0.lastPathComponent, q) }
                .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
                .prefix(20)
                .map { url in
                    Item(id: "file:" + url.path, icon: "doc", title: url.lastPathComponent,
                         detail: (url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath) {
                        app.open(file: url.path)
                    }
                }
```

- [ ] **Step 3: ファイルで使えないコマンドと AI を候補から外す**

`case .commands:` を次に置き換える:

```swift
        case .commands:
            // A file has no title, notebook, tags, status or history: those commands would only beep.
            let forFile = app.file != nil
            out = (AppState.commands + AIAction.allCases.map { AppCommand(id: $0.commandID, title: "AI: " + $0.title) }
                   + Customization.shared.pluginCommands)
                .filter { !forFile || !AppState.isNoteOnly($0.id) }
                .map { c in
                    Item(id: c.id, icon: "command", title: c.title, detail: c.keys) { app.run(c.id) }
                }
```

`case .ai:` を次に置き換える:

```swift
        case .ai:
            // A file has no title or tags to set.
            let forFile = app.file != nil
            out = AIAction.allCases.filter { !forFile || !AppState.isNoteOnly($0.commandID) }.map { a in
                Item(id: a.commandID, icon: a.symbol, title: a.title) { app.editing.startAI(a) }
            }
```

`case .toc:` の中の2か所の `app.editor` を `app.editing.editor` にする:

```swift
                    app.editing.editor.call("gotoLine", ["line": h.line, "text": h.text])
                    DispatchQueue.main.async { app.editing.editor.focus() }
```

- [ ] **Step 4: ビルド**

ビルドする。期待: `** BUILD SUCCEEDED **`

- [ ] **Step 5: コミット**

```sh
git add Sumi/TelescopeView.swift Sumi/OpenedFolders.swift
git commit -m "$(cat <<'EOF'
Offer the opened folders' files in Telescope and work on the shown file

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
EOF
)"
```

---

### Task 10: 開く要求をメインウインドウへ。ファイル用・フォルダ用のウインドウをなくす

**Files:**
- Create: `Sumi/MainWindow.swift`
- Modify: `Sumi/FileEditing.swift`（全体を置き換える）
- Modify: `Sumi/SumiApp.swift`
- Modify: `Sumi/CommandLineBridge.swift`
- Modify: `Sumi/AppState.swift`（`libraryOnly` をなくす）
- Modify: `project.yml`（コメント）
- Delete: `Sumi/FolderView.swift`

- [ ] **Step 1: MainWindow を作る**

`Sumi/MainWindow.swift`:

```swift
import AppKit
import SwiftUI

/// The main window, so a file or folder opened from outside brings only that window forward.
@MainActor
enum MainWindow {
    private static weak var window: NSWindow?
    /// Set while the window is being opened again; it comes forward once it is shown.
    private static var raiseWhenShown = false

    /// Brings the main window to the front and makes Sumi active, opening the window again with `reopen`
    /// when it was closed. Activating the app brings its key window forward, not every window: only Launch
    /// Services activation (which the `sumi` command does not ask for when it opens paths) raises them all.
    static func bringForward(reopen: () -> Void) {
        // A hidden app's windows are not visible; showing them again puts them back where they were.
        if NSApp.isHidden { NSApp.unhide(nil) }
        if let window, window.isVisible || window.isMiniaturized {
            raise(window)
            return
        }
        raiseWhenShown = true
        reopen()
        // When the window was only hidden, it may already be back without being attached again.
        DispatchQueue.main.async {
            guard raiseWhenShown, let window, window.isVisible else { return }
            raiseWhenShown = false
            raise(window)
        }
    }

    /// Called by `MainWindowReader` when the main view is put in a window.
    static func attach(_ window: NSWindow) {
        self.window = window
        guard raiseWhenShown else { return }
        raiseWhenShown = false
        DispatchQueue.main.async { raise(window) }
    }

    private static func raise(_ window: NSWindow) {
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

/// Tells `MainWindow` which window holds the main view.
struct MainWindowReader: NSViewRepresentable {
    func makeNSView(context: Context) -> ReaderView { ReaderView() }

    func updateNSView(_ view: ReaderView, context: Context) {}

    final class ReaderView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { MainWindow.attach(window) }
        }
    }
}
```

- [ ] **Step 2: FileEditing.swift を置き換える**

`Sumi/FileEditing.swift` の全体を次にする（`FileNoteView` と `DocumentTitle` をなくし、`FileOpener` がメインウインドウ向けの要求を作る。`AppDelegate`、`FileStores`、`WindowCloseObserver` は残す）:

```swift
import SwiftUI
import UniformTypeIdentifiers

/// Routes files and folders opened from Finder, the Dock, File › Open and the `sumi` command to the main window:
/// a folder goes into the sidebar's Folders section, a Markdown file opens in the editor under its folder.
@MainActor
final class FileOpener {
    static let shared = FileOpener()

    struct Request: Equatable {
        /// The folder to show (canonical path).
        let folder: String
        /// The file to edit (canonical path), when a file was opened.
        let file: String?
    }

    private var pending: [Request] = []
    /// Set when the main window appears; shows a request and brings that window forward.
    var handler: ((Request) -> Void)? {
        didSet {
            guard let handler else { return }
            let requests = pending
            pending = []
            requests.forEach(handler)
        }
    }

    /// Accepts file URLs and `sumi://open` URLs.
    /// Paths are canonicalized like the `sumi` command does, so a folder is always listed once.
    func open(_ urls: [URL]) {
        for url in urls {
            let raw: String
            if url.isFileURL {
                raw = url.path
            } else if let request = CLIProtocol.parseOpen(url) {
                raw = request.path
            } else {
                continue
            }
            guard let path = PathResolver.canonicalPath(raw), let request = Self.request(for: path) else { continue }
            if let handler { handler(request) } else { pending.append(request) }
        }
    }

    /// `path` is canonical. Only Markdown files and folders are opened: Sumi is Markdown-only, `sumi://` links
    /// can come from web pages, and reading a device or FIFO could block or never end. nil for anything else.
    static func request(for path: String) -> Request? {
        guard let kind = PathResolver.kind(ofCanonical: path) else { return nil }
        if kind.isFolder { return Request(folder: path, file: nil) }
        guard kind.isRegularFile, CLIProtocol.isMarkdown(path: path) else { return nil }
        return Request(folder: (path as NSString).deletingLastPathComponent, file: path)
    }

    func choose() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        // Folders go into the sidebar, like `sumi .`.
        panel.canChooseDirectories = true
        panel.allowedContentTypes = CLIProtocol.markdownExtensions.sorted().compactMap { UTType(filenameExtension: $0) } + [.folder]
        if panel.runModal() == .OK { open(panel.urls) }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated { CommandLineBridge.start() }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        MainActor.assumeIsolated { FileOpener.shared.open(urls) }
    }
}

/// The stores of files being edited, one per file: a save still running for a file and the editor that
/// opens it again share one store, so neither overwrites the other's edits.
@MainActor
enum FileStores {
    private final class WeakStore {
        weak var store: LibraryStore?
        init(_ store: LibraryStore) { self.store = store }
    }

    /// Keyed by canonical path, so a link and its target share a store too.
    private static var stores: [String: WeakStore] = [:]

    /// The live store for the file, or a new one. A link is edited through its target, so saving never
    /// replaces the link with a plain file. nil when the file cannot be opened.
    static func store(for url: URL) -> LibraryStore? {
        stores = stores.filter { $0.value.store != nil }
        guard let path = PathResolver.canonicalPath(url.path) else { return nil }
        // A store whose file went away writes nothing any more; a file back in its place gets a new one.
        if let live = stores[path]?.store, !live.fileGone {
            live.reloadFile()
            return live
        }
        guard let store = LibraryStore(file: URL(fileURLWithPath: path)) else { return nil }
        stores[path] = WeakStore(store)
        return store
    }
}

/// Calls `onClose` once, when the window holding this view is about to close.
/// Unlike onDisappear, it does not fire for a window tab that is only hidden.
struct WindowCloseObserver: NSViewRepresentable {
    let onClose: @MainActor () -> Void

    func makeNSView(context: Context) -> ObserverView { ObserverView() }

    func updateNSView(_ view: ObserverView, context: Context) { view.onClose = onClose }

    static func dismantleNSView(_ view: ObserverView, coordinator: ()) { view.stopObserving() }

    final class ObserverView: NSView {
        var onClose: (@MainActor () -> Void)?
        private var observer: NSObjectProtocol?
        private var fired = false

        /// The view is not in a window when it is made; it is attached later, and again when the
        /// window is opened again after a close.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopObserving()
            guard let window else { return }
            fired = false
            observer = NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.windowWillClose() }
            }
        }

        func stopObserving() {
            if let observer { NotificationCenter.default.removeObserver(observer) }
            observer = nil
        }

        private func windowWillClose() {
            guard !fired else { return }
            fired = true
            stopObserving()
            onClose?()
        }
    }
}
```

- [ ] **Step 3: SumiApp からファイル用・フォルダ用のウインドウをなくし、要求をメインウインドウで受ける**

`Sumi/SumiApp.swift` の `SumiApp.body` から、`WindowGroup("Markdown File", id: "file", …) { … }` と `.defaultSize(width: 900, height: 700)`、`WindowGroup("Folder", id: "folder", …) { … }` と `.defaultSize(width: 1100, height: 720)` を消す。

`ContentView` の `.onAppear {` の中の

```swift
            FileOpener.shared.handler = { request in
                openWindow(id: request.isFolder ? "folder" : "file", value: request.target)
                // Bring only the opened window forward: activating the app shows its key window,
                // which is the one just opened (the sumi command does not activate Sumi itself).
                DispatchQueue.main.async { NSApp.activate(ignoringOtherApps: true) }
            }
```

を次に置き換える:

```swift
            FileOpener.shared.handler = { [app] request in
                OpenedFolders.shared.open(request.folder)
                app.show(folder: request.folder, file: request.file)
                // Only the main window comes forward; it is opened again when it was closed.
                MainWindow.bringForward { openWindow(id: "main") }
            }
```

`.onAppear {` の直前に加える:

```swift
        .background(MainWindowReader())
```

- [ ] **Step 4: CommandLineBridge からウインドウ用のものを消す**

`Sumi/CommandLineBridge.swift` から、`static func windowClosed(_ target: WindowTarget) { … }`（とその doc コメント）と、`struct DismissOnAppear { … }`（とその doc コメント）を消す。

- [ ] **Step 5: AppState の libraryOnly をなくす**

`Sumi/AppState.swift` から、

```swift
    /// Commands that act on the library; they do nothing in a window that edits a file in place.
    private static let libraryOnly: Set<String> = [
        …
    ]
```

と、`run` の中の

```swift
        if store.fileURL != nil, Self.libraryOnly.contains(id) || id.hasPrefix("editor:change-note-status-") {
            NSSound.beep()
            return
        }
```

を消す（ファイルの状態は必ず `host` を持ち、上の受け渡しで同じことをする）。

- [ ] **Step 6: フォルダ用ウインドウを消し、project.yml のコメントを直す**

```sh
git rm Sumi/FolderView.swift
```

`project.yml` の

```yaml
          # Folders dropped on the Dock icon or opened with Finder's Open With open folder windows.
```

を次に置き換える:

```yaml
          # Folders dropped on the Dock icon or opened with Finder's Open With go into the sidebar's Folders section.
```

- [ ] **Step 7: 残りの参照がないことを確かめる**

```sh
grep -rn --include='*.swift' "FolderView\|FileNoteView\|DocumentTitle\|DismissOnAppear\|windowClosed\|libraryOnly\|request.target\|isFolder ? \"folder\"" Sumi
```

期待: 何も出ない

- [ ] **Step 8: ビルド**

ビルドする。期待: `** BUILD SUCCEEDED **`

- [ ] **Step 9: コミット**

```sh
git add -A Sumi project.yml
git commit -m "$(cat <<'EOF'
Open files and folders in the main window instead of their own windows

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
EOF
)"
```

（`git add -A Sumi` は `Sumi/Info.plist` と、消した `FolderView.swift` も含む。`git status --short` で、関係のないファイルが入っていないことを確かめてからコミットする）

---

### Task 10b: ファイルの `[[` をライブラリのノートに向ける（計画の追加）

ファイルはファイル用のストア（ファイルの1ノートだけを持ち、ライブラリとしては保存されない）で編集する。そのため、ファイルの中で `[[` と打つと候補が何も出ず、「新しいノートを作成」を選ぶとノートがファイル用のストアに作られて失われていた。候補・作成・ノートのドロップは、ライブラリ（`host` のストア）に対して行う。

**Files:**
- Modify: `Sumi/EditorWebView.swift`（`Coordinator`）

- [ ] **Step 1: ライブラリのストアを使う**

`Coordinator` の `weak var webView: WKWebView?` の下に加える:

```swift
        /// Where `[[` finds and creates notes: the library. A file shown in the main window has a store of
        /// its own that holds only the file, so links from it go to the main window's library.
        private var library: LibraryStore { app.host?.store ?? store }
```

`case "notes":` の `store.notes.values` と `store.book(...)` を `library` のものにする（`let library = library` で1度だけ取る）。`case "createLinked":` は次にする:

```swift
                    // A file is in no notebook: its new note goes to the library's top level.
                    let id = library.createNote(title: title, bookId: app.host == nil ? app.selectedNote?.bookId : nil)
```

`case "dropNote":` の `store.notes[id]` を `library.notes[id]` にする。

- [ ] **Step 2: ビルドとコミット**

ビルドする。期待: `** BUILD SUCCEEDED **`

```sh
git add Sumi/EditorWebView.swift
git commit -m "Find and create [[ linked notes in the library while editing a file"
```

---

### Task 11: CLI から -n / -w をなくす

**Files:**
- Modify: `Shared/CLIProtocol.swift`
- Modify: `SumiCLI/main.swift`
- Modify: `SumiTests/CLIProtocolTests.swift`

- [ ] **Step 1: テストを書き換える**

`SumiTests/CLIProtocolTests.swift` の全体を次にする:

```swift
import XCTest

final class CLIProtocolTests: XCTestCase {
    func testOnlyMarkdownExtensionsAreMarkdown() {
        for path in ["/x/a.md", "/x/b.MARKDOWN", "/x/c.mdown", "/no/such/New.Md"] {
            XCTAssertTrue(CLIProtocol.isMarkdown(path: path), path)
        }
        for path in ["/x/a.txt", "/x/b.json", "/x/md", "/x/c.md.png", "/no/such/new"] {
            XCTAssertFalse(CLIProtocol.isMarkdown(path: path), path)
        }
    }

    func testRoundTripKeepsAwkwardPaths() throws {
        for path in ["/tmp/a b.md", "/Users/me/メモ/日記.md", "/x/#1 & 2=3+4?.md", "/x/100%.md"] {
            let url = try XCTUnwrap(CLIProtocol.openURL(path: path))
            XCTAssertEqual(CLIProtocol.parseOpen(url), .init(path: path), path)
        }
    }

    func testOpenURLIsAlwaysASumiURL() throws {
        let url = try XCTUnwrap(CLIProtocol.openURL(path: "/a.md"))
        XCTAssertEqual(url.scheme, CLIProtocol.scheme)
        XCTAssertFalse(url.isFileURL)
    }

    /// Sumi 0.10's command also sent `instance` and `wait`; they mean nothing now.
    func testOldParametersAreIgnored() {
        let url = URL(string: "sumi://open?path=/a.md&instance=X&wait=T")!
        XCTAssertEqual(CLIProtocol.parseOpen(url), .init(path: "/a.md"))
    }

    func testRejectsRelativeAndForeignURLs() {
        XCTAssertNil(CLIProtocol.parseOpen(URL(string: "sumi://open?path=a.md")!))
        XCTAssertNil(CLIProtocol.parseOpen(URL(string: "sumi://config?path=/a.md")!))
        XCTAssertNil(CLIProtocol.parseOpen(URL(string: "https://open?path=/a.md")!))
        XCTAssertNil(CLIProtocol.parseOpen(URL(string: "sumi://open")!))
    }
}
```

- [ ] **Step 2: テストが失敗することを確かめる**

テストを実行する。期待: `openURL(path:)` の引数が足りない、`.init(path:)` が合わないなどのエラーと `TEST FAILED`

- [ ] **Step 3: CLIProtocol を直す**

`Shared/CLIProtocol.swift` の全体を次にする:

```swift
import Foundation

/// What the `sumi` command and the app agree on. Built into both.
enum CLIProtocol {
    static let bundleID = "local.sumi.Sumi"
    static let scheme = "sumi"
    /// Posted by `sumi config` (object: the UserDefaults key) after it changes a setting.
    static let settingsChanged = Notification.Name("local.sumi.Sumi.settingsChanged")
    /// Sumi is Markdown-only: it opens, creates and lists only files with these extensions (any case).
    static let markdownExtensions: Set<String> = ["md", "markdown", "mdown"]

    /// Whether `path` is a Markdown file. The real file decides: an existing path is judged by its canonical
    /// path (every link resolved), so a link named `a.md` to `notes.txt` is not Markdown. A path that does
    /// not exist yet is judged by its own name.
    static func isMarkdown(path: String) -> Bool {
        hasMarkdownExtension(PathResolver.canonicalPath(path) ?? path)
    }

    /// Whether the name (the last part of `path`) has a Markdown extension. Looks only at the text.
    static func hasMarkdownExtension(_ path: String) -> Bool {
        markdownExtensions.contains((path as NSString).pathExtension.lowercased())
    }

    struct OpenRequest: Equatable {
        let path: String
    }

    /// Characters left as they are in a query value. `&`, `=`, `+`, `?` and `#` are escaped so paths survive intact.
    private static let valueCharacters: CharacterSet = {
        var set = CharacterSet.urlQueryAllowed
        set.remove(charactersIn: "&=+?#%")
        return set
    }()

    /// `sumi://open?path=…`, or nil if no such URL can be built.
    static func openURL(path: String) -> URL? {
        guard let value = path.addingPercentEncoding(withAllowedCharacters: valueCharacters) else { return nil }
        var components = URLComponents()
        components.scheme = scheme
        components.host = "open"
        components.percentEncodedQuery = "path=" + value
        return components.url
    }

    /// nil unless `url` is a `sumi://open` URL with an absolute path. Other parameters are ignored
    /// (Sumi 0.10's command also sent `instance` and `wait`).
    static func parseOpen(_ url: URL) -> OpenRequest? {
        guard url.scheme == scheme, url.host == "open",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let path = items.first(where: { $0.name == "path" })?.value, path.hasPrefix("/") else { return nil }
        return OpenRequest(path: path)
    }
}
```

- [ ] **Step 4: CLI を直す**

`SumiCLI/main.swift` の `let usage = """ … """` を次に置き換える:

```swift
let usage = """
Usage:
  sumi [path ...]               Open files and folders in Sumi (no path: bring Sumi to the front)
  sumi config                   List the settings
  sumi config <name>            Show one setting
  sumi config <name> <value>    Change a setting
  sumi config <name> --reset    Restore its default
  sumi -h, --help               Show this help
  sumi -v, --version            Show the version of Sumi

A folder is added to the Folders section of Sumi's sidebar; a file opens there, under its folder.
Only Markdown files (.md, .markdown, .mdown) are opened.
One that does not exist yet is created.
"""
```

`send(_:to:)` を次に置き換える:

```swift
/// Opens `urls` in the app, launching it if needed; with no URLs, just brings it to the front.
func send(_ urls: [URL], to app: URL) {
    let configuration = NSWorkspace.OpenConfiguration()
    // Activating through Launch Services brings every Sumi window forward. With paths, the app
    // activates itself once the main window shows them, so only that window comes to the front.
    configuration.activates = urls.isEmpty
    // Development: a launched app uses the same scratch library as this shell (see LibraryStore.localRoot).
    let environment = ProcessInfo.processInfo.environment
    configuration.environment = ["SUMI_LOCAL_ROOT", "SUMI_CLOUD_ROOT"].reduce(into: [:]) { $0[$1] = environment[$1] }
    let result = Box<(done: Bool, error: Error?)>((false, nil))
    let completion: @Sendable (NSRunningApplication?, Error?) -> Void = { _, error in
        DispatchQueue.main.async { result.value = (true, error) }
    }
    if urls.isEmpty {
        NSWorkspace.shared.openApplication(at: app, configuration: configuration, completionHandler: completion)
    } else {
        NSWorkspace.shared.open(urls, withApplicationAt: app, configuration: configuration, completionHandler: completion)
    }
    guard spin(timeout: 30, until: { result.value.done }) else { fail("Sumi did not respond") }
    if let error = result.value.error { fail(error.localizedDescription) }
}
```

`final class Waiter { … }`（とその doc コメント）を消す。

`main()` を次に置き換える:

```swift
func main() -> Never {
    let args = Array(CommandLine.arguments.dropFirst())
    if args.first == "config" { runConfig(Array(args.dropFirst())) }

    var onlyPaths = false
    var paths: [String] = []
    for arg in args {
        if onlyPaths || !arg.hasPrefix("-") || arg == "-" {
            paths.append(arg)
            continue
        }
        switch arg {
        case "--": onlyPaths = true
        case "-h", "--help":
            print(usage)
            exit(0)
        case "-v", "--version":
            print(version(of: requireApp()))
            exit(0)
        default:
            // -n and -w are gone since 0.11: everything opens in the main window.
            fail("unknown option: \(arg)\n\n\(usage)", code: 2)
        }
    }
    let app = requireApp()
    // Before any file is created or anything is sent.
    refuseOtherRunningCopies(of: app)

    var status: Int32 = 0
    var urls: [URL] = []
    let cwd = FileManager.default.currentDirectoryPath
    for path in paths {
        var url: URL
        switch PathResolver.resolve(path, cwd: cwd) {
        case .file(let found), .folder(let found):
            url = found
        case .create(let new):
            url = new
            let descriptor = open(new.path, O_WRONLY | O_CREAT | O_EXCL, 0o644)
            let error = errno
            if descriptor >= 0 {
                close(descriptor)
            } else if error == EEXIST {
                // It appeared meanwhile: open it as it is.
                switch PathResolver.resolve(new.path, cwd: cwd) {
                case .file(let found), .folder(let found): url = found
                case .unsupported:
                    warn("not a file or folder: \(path)")
                    status = 1
                    continue
                case .notMarkdown:
                    warn("not a Markdown file: \(path)")
                    status = 1
                    continue
                case .create, .missing:
                    warn("no such file or directory: \(path)")
                    status = 1
                    continue
                }
            } else {
                warn("cannot create \(new.path): \(String(cString: strerror(error)))")
                status = 1
                continue
            }
        case .missing(let typed):
            warn("no such file or directory: \(typed)")
            status = 1
            continue
        case .unsupported(let typed):
            warn("not a file or folder: \(typed)")
            status = 1
            continue
        case .notMarkdown(let typed):
            warn("not a Markdown file: \(typed)")
            status = 1
            continue
        }
        guard let request = CLIProtocol.openURL(path: url.path) else {
            warn("cannot open \(path)")
            status = 1
            continue
        }
        urls.append(request)
    }
    if urls.isEmpty && !paths.isEmpty { exit(status) }

    send(urls, to: app)
    exit(status)
}
```

`refuseOtherRunningCopies` の doc コメントの2行目を直す:

```swift
/// NSWorkspace hands URLs to whichever copy with this bundle ID is already running, not to `app`.
/// So refuse when another copy runs: the paths would open in that copy instead.
```

- [ ] **Step 5: 決まりを守っていることを確かめる**

```sh
grep -nE 'try!|as!|fatalError|precondition|[A-Za-z0-9_)]![^=]|[A-Za-z0-9_)]!$' Shared/*.swift SumiCLI/main.swift | grep -v ':[0-9]*: *//'
grep -rn --include='*.swift' "WindowTarget\|windowClosed\|waitToken\|Waiter\|newWindow\|\.instance" Shared SumiCLI Sumi SumiTests
```

期待: どちらも何も出ない（1つめは、コメントの行を除いた強制アンラップなどを探す）

- [ ] **Step 6: テストとビルド**

テストを実行する。期待: `Executed 69 tests, with 0 failures` と `TEST SUCCEEDED`

ビルドする。期待: `** BUILD SUCCEEDED **`

- [ ] **Step 7: コミット**

```sh
git add Shared/CLIProtocol.swift SumiCLI/main.swift SumiTests/CLIProtocolTests.swift
git commit -m "$(cat <<'EOF'
Remove -n and -w from the sumi command

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
EOF
)"
```

---

### Task 12: 「最近使った項目」をなくす

**Files:**
- Modify: `Sumi/SumiApp.swift`（メニュー）
- Delete: `Sumi/RecentItems.swift`、`Shared/RecentList.swift`、`SumiTests/RecentListTests.swift`

- [ ] **Step 1: メニューから消す**

`Sumi/SumiApp.swift` の `AppCommands` の `CommandGroup(replacing: .newItem)` から、次を消す:

```swift
            Menu("Open Recent") {
                let entries = RecentItems.shared.entries
                ForEach(entries) { entry in
                    Button(RecentItems.title(of: entry, among: entries)) { RecentItems.shared.open(entry) }
                }
                if !entries.isEmpty { Divider() }
                Button("Clear Menu") { RecentItems.shared.clear() }
                    .disabled(entries.isEmpty)
            }
```

- [ ] **Step 2: ファイルを消す**

```sh
git rm Sumi/RecentItems.swift Shared/RecentList.swift SumiTests/RecentListTests.swift
grep -rn --include='*.swift' "RecentItems\|RecentList\|RecentEntry\|Open Recent" Sumi Shared SumiTests SumiCLI
```

期待: grep は `Sumi/OpenedFolders.swift` のコメント（`// Open Recent was replaced by this list in 0.11.`）の1行だけ

- [ ] **Step 3: テストとビルド**

`xcodegen generate` のあとテストを実行する。期待: `Executed 63 tests, with 0 failures` と `TEST SUCCEEDED`

ビルドする。期待: `** BUILD SUCCEEDED **`

- [ ] **Step 4: コミット**

```sh
git add Sumi/SumiApp.swift   # 消した3つのファイルは git rm で既に入っている
git commit -m "$(cat <<'EOF'
Remove Open Recent; opened folders stay in the sidebar instead

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
EOF
)"
```

---

### Task 13: 日本語の文言

**Files:**
- Modify: `scripts/ja.py`
- Regenerate: `Sumi/ja.lproj/Localizable.strings`（`Sumi/en.lproj/Localizable.strings` は ja.py では変わらない）

- [ ] **Step 1: ja.py を直す**

`# Files` の行の

```python
"Open…": "開く…", "Markdown File": "Markdown ファイル", "Show in Finder": "Finder に表示",
```

を次に置き換える（ウインドウの題名がなくなったため）:

```python
"Open…": "開く…", "Show in Finder": "Finder に表示",
```

`# Command line, folders and recent items` の節で、

```python
# Command line, folders and recent items
"Open Recent": "最近使った項目を開く", "Clear Menu": "メニューを消去",
```

を次に置き換える:

```python
# Command line and folders
"Folders": "フォルダ", "Remove from Sidebar": "サイドバーから外す", "No Markdown Files": "Markdown ファイルがありません",
"Choose a file from the list.": "一覧からファイルを選んでください。",
```

同じ節の

```python
"Folder": "フォルダ",
```

と、

```python
"Choose a File": "ファイルを選択", "Markdown files in this folder are listed on the left.": "このフォルダの Markdown ファイルが左に表示されます。",
```

を、次の1行に置き換える:

```python
"Choose a File": "ファイルを選択",
```

- [ ] **Step 2: 生成する**

```sh
python3 scripts/ja.py
grep -c "サイドバーから外す\|一覧からファイルを選んでください" Sumi/ja.lproj/Localizable.strings
grep -c "最近使った項目を開く" Sumi/ja.lproj/Localizable.strings
```

期待: 件数が表示され、1つめの grep は `2`、2つめは `0`

- [ ] **Step 3: 画面の文字が辞書にあることを確かめる**

```sh
for s in "Folders" "Remove from Sidebar" "No Markdown Files" "Choose a File" "Choose a file from the list." "Show in Finder" "Open…" "This folder could not be opened" "Too many files to show them all." "This file could not be opened"; do
  grep -q "^\"$s\" = " Sumi/ja.lproj/Localizable.strings && echo "ok  $s" || echo "MISSING  $s"
done
```

期待: すべて `ok`

- [ ] **Step 4: ビルド**

ビルドする。期待: `** BUILD SUCCEEDED **`

- [ ] **Step 5: コミット**

```sh
git add scripts/ja.py Sumi/ja.lproj/Localizable.strings Sumi/en.lproj/Localizable.strings
git commit -m "$(cat <<'EOF'
Add Japanese strings for the sidebar's folders

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
EOF
)"
```

---

### Task 14: README（英語・日本語）

**Files:**
- Modify: `README.md`
- Modify: `README.ja.md`

- [ ] **Step 1: 英語版**

`README.md` の機能の行

```markdown
- **Open Markdown files and folders** — open a `.md` file from Finder, `⌘O` or the `sumi` command, and a folder from `⌘O`, by dropping it on Sumi's Dock icon or with `sumi .`. Both open in place, without being added to the library. Reopen them from Open Recent.
```

を次に置き換える:

```markdown
- **Folders of Markdown files** — open a folder with `⌘O`, by dropping it on Sumi's Dock icon or with `sumi .`, and it stays under Folders in the sidebar. Its Markdown files are listed in the middle and edited in place, without being added to the library. Opening a `.md` file from Finder, `⌘O` or `sumi file.md` adds its folder and opens the file.
```

「Command line」の節のコードブロックを次に置き換える:

```sh
sumi .                    # add the current folder to the sidebar and show its Markdown files
sumi notes/todo.md        # open a Markdown file under its folder (created if it does not exist)
sumi config               # list the settings
sumi config theme nord    # change a setting (a running Sumi picks it up at once)
sumi config vim --reset   # restore the default
```

- [ ] **Step 2: 日本語版**

`README.ja.md` の機能の行

```markdown
- **Markdown ファイルとフォルダを開く** — `.md` ファイルは Finder、`⌘O`、`sumi` コマンドから、フォルダは `⌘O`、Dock の Sumi アイコンへのドロップ、`sumi .` から開けます。どちらもライブラリに取り込まずに、その場で編集できます。開いたものは「最近使った項目」から開き直せます。
```

を次に置き換える:

```markdown
- **Markdown のフォルダ** — フォルダを `⌘O`、Dock の Sumi アイコンへのドロップ、`sumi .` で開くと、サイドバーの「フォルダ」に残ります。中の Markdown ファイルが真ん中に並び、ライブラリに取り込まずにその場で編集できます。`.md` ファイルを Finder、`⌘O`、`sumi file.md` で開くと、そのフォルダが加わってファイルが開きます。
```

「コマンドライン」の節のコードブロックを次に置き換える:

```sh
sumi .                    # 今いるフォルダをサイドバーに加え、Markdown ファイルを表示
sumi notes/todo.md        # Markdown ファイルをそのフォルダの中で開く（なければ作る）
sumi config               # 設定の一覧
sumi config theme nord    # 設定を変える（起動中の Sumi にすぐ反映）
sumi config vim --reset   # 既定値に戻す
```

- [ ] **Step 3: 古い説明が残っていないことを確かめる**

```sh
grep -n "Open Recent\|最近使った\|sumi -n\|sumi -w\|on the left\|左に" README.md README.ja.md
```

期待: 何も出ない

- [ ] **Step 4: コミット**

```sh
git add README.md README.ja.md
git commit -m "$(cat <<'EOF'
Describe folders in the sidebar in the README

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
EOF
)"
```

---

### Task 15: バージョンを 0.11.0 に上げる

**Files:**
- Modify: `project.yml`

- [ ] **Step 1: 上げる**

`project.yml` の

```yaml
        MARKETING_VERSION: "0.10.0"
        CURRENT_PROJECT_VERSION: "10"
```

を次に置き換える:

```yaml
        MARKETING_VERSION: "0.11.0"
        CURRENT_PROJECT_VERSION: "11"
```

- [ ] **Step 2: ビルドとテスト**

ビルドする。期待: `** BUILD SUCCEEDED **`

テストを実行する。期待: `Executed 63 tests, with 0 failures` と `TEST SUCCEEDED`

```sh
build/Build/Products/Debug/Sumi.app/Contents/Helpers/sumi --version
```

期待: `0.11.0`

- [ ] **Step 3: コミット**

```sh
git add project.yml Sumi/Info.plist
git commit -m "$(cat <<'EOF'
Bump the version to 0.11.0

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
EOF
)"
```

（`Sumi/Info.plist` が変わっていなければ、`git add` はそれを飛ばす）

---

## 画面での確認（コントローラー向け）

コントローラーは、マウスのクリック・AppleScript（`System Events` の UI 操作）・アクセシビリティの木の読み取りと、端末のコマンドで確かめる。**キー入力は送らない**（JIS 配列と日本語入力の組み合わせで本物のノートを壊したことがあるため）。キー操作（j / k、Ctrl+H / L、→ / ←）は、画面では確かめず、Task 7・8 のコードで確かめる。

### 準備

インストール済みの Sumi は、利用者にメニューから終了してもらう（同じバンドル ID の App が2つ動いていると、URL がどちらに届くか分からない）。

```sh
SCRATCH=/private/tmp/claude-501/s/404113346422/scratchpad   # セッションの作業用フォルダ。なければ任意の一時フォルダ
mkdir -p "$SCRATCH/lib" "$SCRATCH/proj/docs/guide" "$SCRATCH/proj/node_modules/x" "$SCRATCH/proj/empty" "$SCRATCH/other"
printf '# A\n\nalpha text\n' > "$SCRATCH/proj/a.md"
printf '# B\n' > "$SCRATCH/proj/b.markdown"
printf 'not md\n' > "$SCRATCH/proj/c.txt"
printf '# Z\n' > "$SCRATCH/proj/docs/guide/z.md"
printf '# N\n' > "$SCRATCH/proj/node_modules/x/n.md"
printf '# O\n' > "$SCRATCH/other/o.md"
printf '\xff\xfe' > "$SCRATCH/proj/bad.md"
defaults read local.sumi.Sumi openedFolders 2>/dev/null   # 確認前の値（ふつうは「存在しない」）を控える
SUMI_LOCAL_ROOT="$SCRATCH/lib" build/Build/Products/Debug/Sumi.app/Contents/MacOS/Sumi >/dev/null 2>&1 &
S=$PWD/build/Build/Products/Debug/Sumi.app/Contents/Helpers/sumi
cd "$SCRATCH/proj"
```

注意: デバッグ版もインストール済みの Sumi と同じ設定（`local.sumi.Sumi`）を使う。起動すると 0.10.0 の `recentItems` が消える（0.11.0 に上げたときと同じ）。確認のあとで `openedFolders` を元に戻す（後片付け）。

### 確かめること

| # | 確かめること | 手順 | 期待 |
| --- | --- | --- | --- |
| 1 | フォルダを開く | `$S .` | サイドバーのノートブックの下に「Folders」の欄ができ、`proj` が選ばれている。真ん中に `a.md`、`b.markdown`、`bad.md` が名前順に並び、`c.txt` はない。`a.md` の行に「A alpha text」 |
| 2 | 前に出るのはメインウインドウだけ | メニュー「File › Quick Note」をクリックしてクイックノートのウインドウを出し、端末をクリックして前に出す。`$S .` | メインウインドウだけが端末より前に出て、クイックノートのウインドウは端末の後ろのまま（スクリーンショットで確かめる） |
| 3 | サブフォルダ | `proj` の三角をクリック、続けて `docs` の三角をクリック | `docs`、その下に `guide` が出る。`node_modules` と `empty` は出ない |
| 4 | ファイルを開く | 一覧の `a.md` をクリック | エディタに「alpha text」。上にファイル名 `a.md` とフォルダの場所、「Finder に表示」のボタン。タイトル欄・ノートブック・ステータス・タグはない。ツールバーに「ノートの操作（…）」がない |
| 5 | 表示の切り替え | ツールバーのプレビュー（目のアイコン）をクリック、サイドバーの「All Notes」をクリック、もう一度 `proj` → `a.md` | ノートもプレビューのまま。`a.md` もプレビュー。元の編集（鉛筆）に戻しておく |
| 6 | 切り替える前の保存 | `a.md` を開いたまま、AppleScript で「Format › Heading 2」をクリックし、間を置かずに一覧の `b.markdown` をクリック（1つの `osascript` で続けて行う）。そのあと `cat a.md` | `a.md` の先頭の行が `## A` に変わっている（エディタが送る前の 200 ms の分も保存された） |
| 7 | ファイル → ノート → ファイル | `a.md` を開いた状態で「All Notes」をクリック、ツールバーの戻る（‹）をクリック | ノートの一覧に戻り、前に見ていたノートが選ばれる。戻るでノートの履歴をたどれる |
| 8 | フォルダの中のファイルを CLI で | `$S docs/guide/z.md` | 新しい段は増えない。`proj` と `docs` が開いて `guide` が選ばれ、`z.md` がエディタに出る |
| 9 | 別のフォルダのファイル | `$S "$SCRATCH/other/o.md"` | 「Folders」に `other` が加わって選ばれ、`o.md` が開く |
| 10 | UTF-8 でないファイル | `proj` を選び、`bad.md` をクリック | エディタの場所に「This file could not be opened」 |
| 11 | 外から変えたファイル | `a.md` を開いた状態で、端末で `printf '# A\n\nchanged\n' > a.md`、Sumi のウインドウをクリック | エディタと一覧の行が「changed」になる |
| 12 | 消えたファイルを作り直さない | `printf '# D\n' > d.md` → Sumi をクリック → `d.md` をクリック → 端末で `rm d.md` → Sumi をクリック → 少し待って `ls d.md` | `d.md` が一覧とエディタから消え、`ls` は `No such file or directory` |
| 13 | 存在しないフォルダ | `mkdir "$SCRATCH/gone" && printf '# G\n' > "$SCRATCH/gone/g.md" && $S "$SCRATCH/gone"` → `mv "$SCRATCH/gone" "$SCRATCH/gone2"` → 端末をクリックしてから Sumi をクリック | `gone` が灰色になり、アイコンが `folder.badge.questionmark`。選ぶと一覧に「This folder could not be opened」 |
| 14 | サイドバーから外す | `gone` と `other` を右クリック →「Remove from Sidebar」 | 欄から消える。`ls "$SCRATCH/other/o.md"` でファイルが残っている。`other` を選んでいたときは「All Notes」に移る |
| 15 | 閉じたメインウインドウ | メインウインドウの閉じるボタンをクリック → `$S .` | メインウインドウが開き直して前に出て、`proj` が選ばれている |
| 16 | 終了しても残る | メニュー「Sumi › Quit Sumi」をクリック → 同じコマンドで起動し直す | 「Folders」に `proj` が残っている。`defaults read local.sumi.Sumi openedFolders` に `…/proj` がある |
| 17 | CLI のオプション | `$S -n .; echo $?`、`$S -w a.md; echo $?`、`$S --help` | 前の2つは `sumi: unknown option` と使い方を出して `2`。`--help` に `-n` / `-w` がない |
| 18 | メニュー | 「File」メニューを開いてアクセシビリティの木を読む | 「Open…」はあり、「Open Recent」はない |
| 19 | ノート専用のメニュー | `a.md` を開いた状態で「Note › Pin / Unpin」をクリック | 警告音だけで、何も変わらない（ノートの一覧のピンも増えない） |
| 20 | ⌘O | 「File › Open…」をクリックし、パネルで `$SCRATCH/other` を選んで「開く」をクリック | `other` が加わって選ばれる |
| 21 | 日本語 | 終了して `SUMI_LOCAL_ROOT="$SCRATCH/lib" build/Build/Products/Debug/Sumi.app/Contents/MacOS/Sumi -AppleLanguages '(ja)' >/dev/null 2>&1 &` | 欄の見出しが「フォルダ」、右クリックに「Finder に表示」「サイドバーから外す」、ファイル未選択で「ファイルを選択」「一覧からファイルを選んでください。」 |
| 22 | 0.10.0 のウインドウが残らない | （0.10.0 でフォルダ用ウインドウを開いたまま終了していた場合のみ）デバッグ版を起動 | 空のウインドウや古いフォルダ用ウインドウが出ない |
| 23 | 隠した App | メニュー「Sumi › Hide Sumi」をクリック → `$S .` | Sumi が再び表示され、メインウインドウがいちばん前のキーウインドウになる（隠す前に出ていたクイックノートのウインドウも、隠す前の位置に戻る） |

Telescope に文字を入力したときのファイルの候補と、ファイルの中での `[[` の候補・新しいノートの作成（Task 10b）は、キー入力を送らない決まりのため画面では確かめない（コードで確かめる）。メニューから Telescope を開き、何も入力していない状態でファイルが出ないことだけを確かめる。

**余分なウインドウ（空のクイックノートなど）が開いた場合:** SwiftUI が `sumi://` の URL を自分で受け取って WindowGroup を開いている。`SumiApp.swift` の `WindowGroup("Quick Note", …)` に `.handlesExternalEvents(matching: [])` を付けて、ビルドと確認をやり直す。

### 後片付け

デバッグ版はメニューの「終了」をクリックして終える（`osascript -e 'quit app "Sumi"'` はインストール済みのほうに届くおそれがある）。

```sh
defaults delete local.sumi.Sumi openedFolders   # 準備で控えた値があった場合は、それを書き戻す
rm -rf "$SCRATCH/lib" "$SCRATCH/proj" "$SCRATCH/other" "$SCRATCH/gone2"
git status --short
```

期待: `git status` に何も出ない（すべてコミット済み）
