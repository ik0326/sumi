import XCTest

final class LineDiffTests: XCTestCase {
    private func marks(_ d: LineDiff) -> [String] {
        d.rows.map { ($0.kind == .added ? "+" : $0.kind == .removed ? "-" : " ") + $0.text }
    }

    func testChangedLineShowsOldThenNew() {
        let d = LineDiff(from: "a\nb\nc", to: "a\nB\nc")
        XCTAssertEqual(marks(d), [" a", "-b", "+B", " c"])
        XCTAssertEqual([d.added, d.removed], [1, 1])
        XCTAssertEqual(d.rows.map(\.old), [1, 2, nil, 3])
        XCTAssertEqual(d.rows.map(\.new), [1, nil, 2, 3])
    }

    func testAddedAndRemoved() {
        XCTAssertEqual(marks(LineDiff(from: "a\nc", to: "a\nb\nc\nd")), [" a", "+b", " c", "+d"])
        XCTAssertEqual(marks(LineDiff(from: "a\nb\nc\nd", to: "b\nd")), ["-a", " b", "-c", " d"])
    }

    func testSameAndEmpty() {
        XCTAssertEqual(LineDiff(from: "a\nb", to: "a\nb").added, 0)
        XCTAssertEqual(marks(LineDiff(from: "", to: "a\nb")), ["+a", "+b"])
        XCTAssertEqual(marks(LineDiff(from: "a", to: "")), ["-a"])
        XCTAssertTrue(LineDiff(from: "", to: "").pieces().isEmpty)
    }

    func testChangedPartOfALine() {
        let d = LineDiff(from: "今日は晴れです", to: "今日は雨です")
        XCTAssertEqual(d.rows.map(\.changed), [3..<5, 3..<4])
        XCTAssertEqual(LineDiff(from: "abc", to: "xyz").rows.map(\.changed), [nil, nil])
    }

    func testLongUnchangedPartsBecomeGaps() {
        let old = (1...20).map(String.init)
        var new = old
        new[9] = "ten"
        let pieces = LineDiff(from: old.joined(separator: "\n"), to: new.joined(separator: "\n")).pieces(context: 2)
        XCTAssertEqual(pieces.count, 3)
        guard case .gap(let first) = pieces[0], case .rows(let rows) = pieces[1], case .gap(let last) = pieces[2] else { return XCTFail() }
        XCTAssertEqual([first.count, rows.count, last.count], [7, 6, 8])
    }

    func testTheRowsGiveBackBothTexts() {
        var seed: UInt64 = 7
        func next(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
        for _ in 0..<300 {
            let a = (0..<next(12)).map { _ in "l\(next(4))" }, b = (0..<next(12)).map { _ in "l\(next(4))" }
            let d = LineDiff(from: a.joined(separator: "\n"), to: b.joined(separator: "\n"))
            XCTAssertEqual(d.rows.filter { $0.kind != .added }.map(\.text), a)
            XCTAssertEqual(d.rows.filter { $0.kind != .removed }.map(\.text), b)
        }
    }
}
