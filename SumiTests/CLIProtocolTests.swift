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
