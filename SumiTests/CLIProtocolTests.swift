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
            let url = try XCTUnwrap(CLIProtocol.openURL(path: path, instance: "main", wait: nil))
            XCTAssertEqual(CLIProtocol.parseOpen(url), .init(path: path, instance: "main", wait: nil), path)
        }
    }

    func testWaitTokenRoundTrips() throws {
        let url = try XCTUnwrap(CLIProtocol.openURL(path: "/a.md", instance: "T1", wait: "T1"))
        XCTAssertEqual(CLIProtocol.parseOpen(url), .init(path: "/a.md", instance: "T1", wait: "T1"))
    }

    /// The URL is never a plain file URL: that would drop the instance and the wait token.
    func testOpenURLIsAlwaysASumiURL() throws {
        let built: URL? = CLIProtocol.openURL(path: "/a.md", instance: "main", wait: nil)
        let url = try XCTUnwrap(built)
        XCTAssertEqual(url.scheme, CLIProtocol.scheme)
        XCTAssertFalse(url.isFileURL)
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
