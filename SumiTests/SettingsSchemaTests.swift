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

    func testFontSizeIsAWholeNumber() throws {
        let size = try XCTUnwrap(SettingsSchema.named("font-size"))
        XCTAssertThrowsError(try size.parse("13.5")) { error in
            XCTAssertTrue("\(error)".contains("whole number"), "\(error)")
        }
        XCTAssertEqual(try size.parse("13.0"), .number(13))
        XCTAssertThrowsError(try size.parse("nan"))
        XCTAssertThrowsError(try size.parse("inf"))
    }

    func testChoicesIgnoreCase() throws {
        XCTAssertEqual(try SettingsSchema.named("appearance")?.parse("Dark"), .text("dark"))
        XCTAssertEqual(try SettingsSchema.named("theme")?.parse("NORD"), .text("nord"))
        XCTAssertEqual(try SettingsSchema.named("language")?.parse("JA"), .text("ja"))
        for setting in SettingsSchema.all {
            if case .choice(let values) = setting.kind { XCTAssertEqual(values, values.map { $0.lowercased() }, setting.name) }
        }
    }

    func testStoredNumbersOutsideTheRangeAreIgnored() throws {
        let size = try XCTUnwrap(SettingsSchema.named("font-size"))
        XCTAssertNil(size.value(fromPlist: NSNumber(value: 100.0)))
        XCTAssertNil(size.value(fromPlist: NSNumber(value: 1e300)))
        XCTAssertNil(size.value(fromPlist: NSNumber(value: Double.nan)))
        XCTAssertNil(size.value(fromPlist: NSNumber(value: Double.infinity)))
        XCTAssertEqual(size.value(fromPlist: NSNumber(value: 10)), .number(10))
    }

    func testStoredBooleansMustBeZeroOrOne() throws {
        let vim = try XCTUnwrap(SettingsSchema.named("vim"))
        XCTAssertEqual(vim.value(fromPlist: NSNumber(value: 1)), .bool(true))
        XCTAssertEqual(vim.value(fromPlist: NSNumber(value: 0)), .bool(false))
        XCTAssertEqual(vim.value(fromPlist: kCFBooleanFalse), .bool(false))
        XCTAssertNil(vim.value(fromPlist: NSNumber(value: 2)))
        XCTAssertNil(vim.value(fromPlist: NSNumber(value: 0.5)))
        XCTAssertNil(vim.value(fromPlist: NSNumber(value: -1)))
    }

    func testDisplayOfAnyNumber() {
        XCTAssertEqual(SettingValue.number(1e300).display, "1e+300")
        XCTAssertEqual(SettingValue.number(-1e300).display, "-1e+300")
        XCTAssertEqual(SettingValue.number(.infinity).display, "inf")
        XCTAssertEqual(SettingValue.number(.nan).display, "nan")
        XCTAssertEqual(SettingValue.number(-3).display, "-3")
        XCTAssertEqual(SettingValue.number(Double(Int.max)).display, String(Double(Int.max)))
    }

    func testStoredChoicesMustBeOneOfTheChoices() throws {
        let theme = try XCTUnwrap(SettingsSchema.named("theme"))
        XCTAssertEqual(theme.value(fromPlist: "dracula" as NSString), .text("dracula"))
        XCTAssertNil(theme.value(fromPlist: "neon" as NSString))
        XCTAssertNil(theme.value(fromPlist: "Nord" as NSString))
        XCTAssertNil(theme.value(fromPlist: "" as NSString))
    }
}
