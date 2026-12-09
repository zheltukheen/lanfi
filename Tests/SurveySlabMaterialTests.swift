import XCTest

final class SurveySlabMaterialTests: XCTestCase {
    func testPresetLosses() {
        XCTAssertEqual(SurveySlabMaterial.drywall.attenuationDb, 3)
        XCTAssertEqual(SurveySlabMaterial.wood.attenuationDb, 6)
        XCTAssertEqual(SurveySlabMaterial.concrete.attenuationDb, 15)
        XCTAssertEqual(SurveySlabMaterial.metalDeck.attenuationDb, 25)
        XCTAssertEqual(SurveySlabMaterial.allCases.count, 4)
    }

    /// A floor saved before materials existed keeps its number; when the number
    /// is a preset, the UI can show the name again.
    func testMatchingALegacyNumber() {
        XCTAssertEqual(SurveySlabMaterial.matching(15), .concrete)
        XCTAssertEqual(SurveySlabMaterial.matching(15.4), .concrete)
        XCTAssertEqual(SurveySlabMaterial.matching(25), .metalDeck)
        XCTAssertNil(SurveySlabMaterial.matching(11))
        XCTAssertNil(SurveySlabMaterial.matching(nil))
    }

    func testProjectKeepsTheMaterialAndOpensWithoutIt() throws {
        var project = SurveyProject.new(name: "HQ")
        project.slabMaterial = .concrete
        project.slabAttenuationDb = SurveySlabMaterial.concrete.attenuationDb
        project.updatedAt = Date(timeIntervalSince1970: 1_700_000_000)

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(SurveyProject.self, from: encoder.encode(project))
        XCTAssertEqual(decoded.slabMaterial, .concrete)
        XCTAssertEqual(decoded.slabAttenuationDb, 15)

        var object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: encoder.encode(project)) as? [String: Any])
        object.removeValue(forKey: "slabMaterial")
        let legacy = try decoder.decode(
            SurveyProject.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(legacy.slabMaterial)
        XCTAssertEqual(legacy.slabAttenuationDb, 15)
        XCTAssertEqual(
            SurveySlabMaterial.matching(legacy.slabAttenuationDb), .concrete,
            "an older floor still shows its material name")
    }
}
