import XCTest

@testable import LanFiCore

final class LanFiDirectoryTests: XCTestCase {
    func testSupportFolderIsTheAppFolder() {
        let url = LanFiDirectory.support()
        XCTAssertEqual(url.lastPathComponent, "LanFi")
        XCTAssertEqual(url.deletingLastPathComponent().lastPathComponent, "Application Support")
    }

    func testSubdirectoryAppendsToTheSameFolder() {
        let url = LanFiDirectory.support(subdirectory: "spectrum-recordings")
        XCTAssertEqual(url.lastPathComponent, "spectrum-recordings")
        XCTAssertEqual(url.deletingLastPathComponent(), LanFiDirectory.support())
    }

    /// Every default store URL the package owns must sit in that one folder,
    /// so a typo cannot send one store to another directory.
    func testPackageStoresDefaultIntoTheSupportFolder() {
        let support = LanFiDirectory.support()
        XCTAssertEqual(NetworkBaselineStore.defaultURL.deletingLastPathComponent(), support)
        XCTAssertEqual(ScanSnapshotStore.defaultURL.deletingLastPathComponent(), support)
        XCTAssertEqual(OUIParser.indexFileURL.deletingLastPathComponent(), support)
        XCTAssertEqual(SpectrumRecordingStore.directory.deletingLastPathComponent(), support)
    }
}
