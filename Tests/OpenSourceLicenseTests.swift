import Foundation
import XCTest

final class OpenSourceLicenseTests: XCTestCase {
    func testComponentIdentifiersAreUniqueAcrossBothLists() {
        let identifiers =
            OpenSourceLicenseCatalog.components.map(\.id)
            + OpenSourceLicenseCatalog.systemComponents.map(\.id)
        XCTAssertEqual(identifiers.count, Set(identifiers).count)
    }

    func testEveryEntryStatesItsLicenceAndNotice() {
        for component in OpenSourceLicenseCatalog.components + OpenSourceLicenseCatalog.systemComponents {
            XCTAssertFalse(component.name.isEmpty, "\(component.id) has no name")
            XCTAssertFalse(component.licence.isEmpty, "\(component.id) has no licence")
            XCTAssertFalse(component.notice.isEmpty, "\(component.id) has no notice")
            if let text = component.licenceText {
                XCTAssertFalse(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    func testEveryBundledDataFileIsAccountedForByAComponent() {
        let covered = Set(OpenSourceLicenseCatalog.components.flatMap(\.bundledFiles))
        for file in OpenSourceLicenseCatalog.bundledDataFiles {
            XCTAssertTrue(covered.contains(file), "\(file) ships without a licence entry")
        }
    }

    func testComponentsThatAskForRedistributionCarryTheFullText() {
        // Sparkle (MIT) and wireless-regdb (ISC) both require the text to travel
        // with the binary; the notice-only entries say so by having no text.
        let withText = OpenSourceLicenseCatalog.components.compactMap { component in
            component.licenceText == nil ? nil : component.id
        }
        XCTAssertEqual(Set(withText), ["sparkle", "wireless-regdb"])
    }
}
