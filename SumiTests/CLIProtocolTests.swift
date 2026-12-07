import XCTest

final class CLIProtocolTests: XCTestCase {
    func testRoundTripKeepsAwkwardPaths() {
        for path in ["/tmp/a b.md", "/Users/me/メモ/日記.md", "/x/#1 & 2=3+4?.md", "/x/100%.md"] {
            let url = CLIProtocol.openURL(path: path, instance: "main", wait: nil)
            XCTAssertEqual(CLIProtocol.parseOpen(url), .init(path: path, instance: "main", wait: nil), path)
        }
    }

    func testWaitTokenRoundTrips() {
        let url = CLIProtocol.openURL(path: "/a.md", instance: "T1", wait: "T1")
        XCTAssertEqual(CLIProtocol.parseOpen(url), .init(path: "/a.md", instance: "T1", wait: "T1"))
    }

    func testMissingInstanceMeansMain() {
        XCTAssertEqual(CLIProtocol.parseOpen(URL(string: "sumi://open?path=/a.md")!)?.instance, WindowTarget.mainInstance)
    }

    func testRejectsRelativeAndForeignURLs() {
        XCTAssertNil(CLIProtocol.parseOpen(URL(string: "sumi://open?path=a.md")!))
        XCTAssertNil(CLIProtocol.parseOpen(URL(string: "sumi://config?path=/a.md")!))
        XCTAssertNil(CLIProtocol.parseOpen(URL(string: "https://open?path=/a.md")!))
        XCTAssertNil(CLIProtocol.parseOpen(URL(string: "sumi://open")!))
    }

    func testWindowTargetURL() {
        XCTAssertEqual(WindowTarget(path: "/tmp/a.md").url.path, "/tmp/a.md")
        XCTAssertEqual(WindowTarget(path: "/tmp/a.md").instance, WindowTarget.mainInstance)
    }
}
