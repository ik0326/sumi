import XCTest

final class TagSuggestionsTests: XCTestCase {
    func testOneLine() {
        XCTAssertEqual(TagSuggestions.parse("swift, macOS,ノート、#vim"), ["swift", "macOS", "ノート", "vim"])
    }

    func testLists() {
        XCTAssertEqual(TagSuggestions.parse("- swift\n* Vim\n1. C++\n2) 「設計」"), ["swift", "Vim", "C++", "設計"])
    }

    func testDoublesAndPresentTagsAreLeftOut() {
        XCTAssertEqual(TagSuggestions.parse("Swift, swift, Vim, work", without: ["vim"]), ["Swift", "work"])
    }

    func testEmptyAndOverlongNames() {
        XCTAssertEqual(TagSuggestions.parse(", ,\n" + String(repeating: "a", count: 31)), [])
    }
}
