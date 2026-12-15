import XCTest
import LanFiCore

final class TextEscapingTests: XCTestCase {

    func testHTMLEscapingCoversAllFiveCharacters() {
        XCTAssertEqual(
            "<a href=\"x\">Tom & Jerry's</a>".htmlEscaped,
            "&lt;a href=&quot;x&quot;&gt;Tom &amp; Jerry&#39;s&lt;/a&gt;")
        XCTAssertEqual("plain".htmlEscaped, "plain")
    }

    func testCSVDocumentBuildsHeaderRowsAndOneTrailingNewline() {
        let doc = CSVDocument(
            header: ["a", "b"],
            rows: [["1", "x,y"], ["2", "plain"]])
        XCTAssertEqual(doc.text, "a,b\n1,\"x,y\"\n2,plain\n")

        let bare = CSVDocument(header: ["a"], rows: [["plain"]], trailingNewline: false)
        XCTAssertEqual(bare.text, "a\nplain")
    }

    func testCSVQuotingOnlyWhenNeeded() {
        XCTAssertEqual("plain".csvQuoted, "plain")
        XCTAssertEqual("a,b".csvQuoted, "\"a,b\"")
        XCTAssertEqual("say \"hi\"".csvQuoted, "\"say \"\"hi\"\"\"")
        XCTAssertEqual("two\nlines".csvQuoted, "\"two\nlines\"")
    }
}
