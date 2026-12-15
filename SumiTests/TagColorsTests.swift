import XCTest

final class TagColorsTests: XCTestCase {
    func testTagsGetDifferentColors() {
        let colors = TagColors.filled(Array(repeating: TagColors.none, count: 11))!
        XCTAssertEqual(Set(colors).count, 11)
        XCTAssertFalse(colors.contains(TagColors.none))
        // With more tags than colors they are used evenly.
        XCTAssertEqual(Set(TagColors.filled(Array(repeating: TagColors.none, count: 22))!.map { c in c }).count, 11)
    }

    func testChosenColorsStayAndAreAvoided() {
        XCTAssertEqual(TagColors.filled(["blue", "default", "grey", "default"]), ["blue", "orange", "grey", "green"])
        XCTAssertNil(TagColors.filled(["blue", "grey", "black"]))
        XCTAssertNil(TagColors.filled([]))
    }

    func testNextIsTheLeastUsed() {
        XCTAssertEqual(TagColors.next(used: TagColors.automatic + TagColors.automatic.filter { $0 != "teal" }), "teal")
    }
}
