import XCTest

final class SettingsSchemaTests: XCTestCase {
    func testBooleanSpellings() throws {
        let vim = try XCTUnwrap(SettingsSchema.named("vim"))
        for raw in ["on", "true", "1", "yes", "ON"] { XCTAssertEqual(try vim.parse(raw), .bool(true), raw) }
        for raw in ["off", "false", "0", "no"] { XCTAssertEqual(try vim.parse(raw), .bool(false), raw) }
        XCTAssertThrowsError(try vim.parse("maybe"))
    }

    func testNumberRange() throws {
        let size = try XCTUnwrap(SettingsSchema.named("font-size"))
        XCTAssertEqual(try size.parse("16"), .number(16))
        XCTAssertThrowsError(try size.parse("9"))
        XCTAssertThrowsError(try size.parse("29"))
        XCTAssertThrowsError(try size.parse("big"))
    }

    func testChoices() throws {
        let appearance = try XCTUnwrap(SettingsSchema.named("appearance"))
        XCTAssertEqual(try appearance.parse("dark"), .text("dark"))
        XCTAssertThrowsError(try appearance.parse("purple"))
        XCTAssertEqual(try SettingsSchema.named("theme")?.parse("nord"), .text("nord"))
    }

    func testReadsStoredValues() {
        XCTAssertEqual(SettingsSchema.named("font-size")?.value(fromPlist: NSNumber(value: 18.0)), .number(18))
        XCTAssertEqual(SettingsSchema.named("vim")?.value(fromPlist: NSNumber(value: true)), .bool(true))
        XCTAssertEqual(SettingsSchema.named("theme")?.value(fromPlist: "nord" as NSString), .text("nord"))
        XCTAssertNil(SettingsSchema.named("vim")?.value(fromPlist: nil))
        XCTAssertNil(SettingsSchema.named("vim")?.value(fromPlist: "on" as NSString))
    }

    func testDisplay() {
        XCTAssertEqual(SettingValue.number(14).display, "14")
        XCTAssertEqual(SettingValue.number(14.5).display, "14.5")
        XCTAssertEqual(SettingValue.bool(false).display, "off")
        XCTAssertEqual(SettingValue.text("dark").display, "dark")
    }

    func testNamesAndKeysAreUnique() {
        let names = SettingsSchema.all.map(\.name), keys = SettingsSchema.all.map(\.key)
        XCTAssertEqual(names.count, Set(names).count)
        XCTAssertEqual(keys.count, Set(keys).count)
    }

    func testThemesMatchTheEditor() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sumi/Resources/editor/themes.json")
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        XCTAssertEqual(Set(json.keys), Set(SettingsSchema.themes))
    }
}
