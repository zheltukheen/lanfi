import Foundation
import XCTest

final class ReleaseNotesTests: XCTestCase {
    func testHeadingsKeepTheirLevel() {
        let blocks = ReleaseNotes.blocks(from: "# Release\n\n## Section\n\n### Detail\n")
        XCTAssertEqual(
            blocks.map(\.kind),
            [.heading(level: 1), .heading(level: 2), .heading(level: 3)])
        XCTAssertEqual(blocks.map(\.text), ["Release", "Section", "Detail"])
    }

    func testBulletsBecomeOneBlockEach() {
        let blocks = ReleaseNotes.blocks(from: "- One\n* Two\n- Three\n")
        XCTAssertEqual(blocks.count, 3)
        XCTAssertTrue(blocks.allSatisfy { $0.kind == .bullet })
        XCTAssertEqual(blocks.map(\.text), ["One", "Two", "Three"])
    }

    func testWrappedLinesJoinOneParagraphAndBlankLinesSplitThem() {
        let markdown = "First line\nsecond line\n\nAnother paragraph\n"
        let blocks = ReleaseNotes.blocks(from: markdown)
        XCTAssertEqual(blocks.map(\.text), ["First line second line", "Another paragraph"])
        XCTAssertTrue(blocks.allSatisfy { $0.kind == .paragraph })
    }

    func testParagraphEndsWhenAHeadingOrBulletStarts() {
        let blocks = ReleaseNotes.blocks(from: "Lead in\n- point\nText after\n")
        XCTAssertEqual(blocks.map(\.kind), [.paragraph, .bullet, .paragraph])
        XCTAssertEqual(blocks.map(\.text), ["Lead in", "point", "Text after"])
    }

    func testHTMLCommentsAndEmptyHeadingsAreSkipped() {
        let markdown = "<!-- editor note -->\n\n# Key ###-free\n\n\n"
        let blocks = ReleaseNotes.blocks(from: markdown)
        XCTAssertEqual(blocks.count, 1)
        XCTAssertEqual(blocks.first?.text, "Key ###-free")
    }

    func testSevenHashesAreNotAHeading() {
        let blocks = ReleaseNotes.blocks(from: "####### too deep\n")
        XCTAssertEqual(blocks.map(\.kind), [.paragraph])
        XCTAssertEqual(blocks.first?.text, "####### too deep")
    }

    func testBlocksGetStableSequentialIdentifiers() {
        let blocks = ReleaseNotes.blocks(from: "# One\n- Two\nThree\n")
        XCTAssertEqual(blocks.map(\.id), Array(0..<blocks.count))
    }

    func testEmptyExcerptHasNoBlocks() {
        XCTAssertTrue(ReleaseNotes.blocks(from: "").isEmpty)
        XCTAssertTrue(ReleaseNotes.blocks(from: "\n  \n").isEmpty)
    }

    func testShouldPresentNeedsANewBuild() {
        XCTAssertFalse(ReleaseNotes.shouldPresent(currentBuild: nil, seenBuild: nil))
        XCTAssertFalse(ReleaseNotes.shouldPresent(currentBuild: "", seenBuild: nil))
        XCTAssertTrue(ReleaseNotes.shouldPresent(currentBuild: "125", seenBuild: nil))
        XCTAssertTrue(ReleaseNotes.shouldPresent(currentBuild: "125", seenBuild: ""))
        XCTAssertTrue(ReleaseNotes.shouldPresent(currentBuild: "126", seenBuild: "125"))
        XCTAssertFalse(ReleaseNotes.shouldPresent(currentBuild: "125", seenBuild: "125"))
    }
}
