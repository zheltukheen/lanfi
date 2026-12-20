import XCTest
import LanFiCore

final class InformationElementParserTests: XCTestCase {

    func testEmptyInputIsSafe() {
        let parsed = InformationElementParser.parse(nil)
        XCTAssertTrue(parsed.elements.isEmpty)
        XCTAssertNil(parsed.ieCount)
        XCTAssertNil(parsed.wpsEnabled)
    }

    func testTruncatedElementIsIgnoredWithoutCrashing() {
        let data = Data([0, 20, 0x41, 0x42])
        let parsed = InformationElementParser.parse(data)
        XCTAssertNotNil(parsed)
        // A declared length past the frame body is a real defect, and the walk
        // must name the element that cuts the chain.
        XCTAssertEqual(parsed.truncatedElementId, 0)
        XCTAssertTrue(parsed.elements.isEmpty)
    }

    func testTrailingBytesAreCounted() {
        // One SSID element, then a lone byte that cannot hold a header.
        let data = Data([0, 3, 0x41, 0x42, 0x43, 0x7F])
        let parsed = InformationElementParser.parse(data)
        XCTAssertNil(parsed.truncatedElementId)
        XCTAssertEqual(parsed.elements.count, 1)
        XCTAssertEqual(parsed.trailingByteCount, 1)
    }

    func testCleanFrameHasNoDefectFlags() {
        let data = Data([0, 3, 0x41, 0x42, 0x43])
        let parsed = InformationElementParser.parse(data)
        XCTAssertNil(parsed.truncatedElementId)
        XCTAssertEqual(parsed.trailingByteCount, 0)
    }

    func testParsesSSIDBSSLoadRSNAndWPS() {
        var bytes: [UInt8] = []
        bytes += ie(0, Array("Test Network".utf8))
        bytes += ie(1, [0x82, 0x84, 0x8B, 0x96])
        bytes += ie(11, [0x0A, 0x00, 0x80, 0x00, 0x00])
        bytes += ie(48, rsnPayload(pmfRequired: true))
        bytes += ie(221, wpsPayload())

        let parsed = InformationElementParser.parse(Data(bytes))

        XCTAssertEqual(parsed.channelUtilization, 50)
        XCTAssertEqual(parsed.stations, 10)
        XCTAssertEqual(parsed.pmfRequired, true)
        XCTAssertEqual(parsed.pmfCapable, true)
        XCTAssertEqual(parsed.wpsEnabled, true)
        XCTAssertTrue(parsed.wpsSummary?.contains("AP-1") == true)

        let names = parsed.elements.map(\.name)
        XCTAssertTrue(names.contains("SSID"))
        XCTAssertTrue(names.contains("RSNE"))
        XCTAssertTrue(names.contains("BSS Load"))
        XCTAssertTrue(names.contains { $0.contains("Vendor Specific") })

        let rates = parsed.elements.first { $0.name == "Supported Rates" }
        XCTAssertNotNil(rates)
        XCTAssertTrue(rates?.summary.contains("1(B)") == true)
        XCTAssertTrue(rates?.summary.contains("11(B)") == true)
    }

    func testParsesTwentyFortyAndSixGHzChannels() {
        let channel2 = InformationElementParser.parse(Data(ie(3, [6])))
        XCTAssertEqual(channel2.elements.first?.name, "DSSS Parameter Set")

        let country = InformationElementParser.parse(Data(ie(7, Array("US ".utf8) + [1, 11, 20])))
        XCTAssertEqual(country.elements.first?.name, "Country")
        XCTAssertTrue(country.elements.first?.summary.contains("US") == true)
    }

    func testExtendedBssLoadReportsMuMimoAndSecondaryUtilization() throws {
        let payload: [UInt8] = [0x03, 0x00, 0x80, 0xFF, 0x80, 0x00]
        let parsed = InformationElementParser.parse(Data(ie(193, payload)))
        let element = try XCTUnwrap(parsed.elements.first { $0.elementId == 193 })
        XCTAssertEqual(element.name, "Extended BSS Load")
        XCTAssertTrue(element.summary.contains("3 MU-MIMO"), element.summary)
        XCTAssertTrue(element.summary.contains("50%"), element.summary)
        XCTAssertTrue(element.detailLines.contains { $0.contains("Secondary 20 MHz utilization: 100%") })
        XCTAssertTrue(element.detailLines.contains { $0.contains("Secondary 80 MHz utilization: 0%") })
    }

    func testMultipleBssidListsNonTransmittedProfiles() throws {
        // Max BSSID indicator 2 (up to 4 BSSIDs), one profile whose element 85
        // reports BSSID index 1.
        let profile: [UInt8] = [85, 1, 1]
        let payload: [UInt8] = [2, 0, UInt8(profile.count)] + profile
        let parsed = InformationElementParser.parse(Data(ie(71, payload)))
        let element = try XCTUnwrap(parsed.elements.first { $0.elementId == 71 })
        XCTAssertEqual(element.name, "Multiple BSSID")
        XCTAssertTrue(element.summary.contains("Up to 4 BSSIDs"), element.summary)
        XCTAssertTrue(element.summary.contains("1 profile"), element.summary)
        XCTAssertTrue(element.detailLines.contains { $0.contains("BSSID index 1") })
    }

    func testRSNWithoutPMFIsReportedAsNotRequired() {
        let parsed = InformationElementParser.parse(Data(ie(48, rsnPayload(pmfRequired: false))))
        XCTAssertEqual(parsed.pmfRequired, false)
    }

    func testVendorWPSIsNotFlaggedForOtherOUIs() {
        let payload: [UInt8] = [0x00, 0x11, 0x22, 0x04, 0x00, 0x01, 0x02]
        let parsed = InformationElementParser.parse(Data(ie(221, payload)))
        XCTAssertNil(parsed.wpsEnabled)
    }

    func testRsnNamesOWEAndExtendedSAEAKMs() throws {
        for (type, expected) in [(UInt8(18), "OWE"), (24, "SAE-EXT-KEY"), (25, "FT-SAE-EXT-KEY")] {
            let payload = rsnPayload(pmfRequired: false, akmType: type)
            let parsed = InformationElementParser.parse(Data(ie(48, payload)))
            let element = try XCTUnwrap(parsed.elements.first { $0.elementId == 48 })
            XCTAssertTrue(element.summary.contains(expected), "\(type): \(element.summary)")
        }
    }

    func testRsnxeReportsSAEH2EAndSAEPK() {
        // Field length 1, SAE H2E (bit 5) and SAE-PK (bit 6).
        let parsed = InformationElementParser.parse(Data(ie(244, [0x60])))
        XCTAssertEqual(parsed.saeH2E, true)
        XCTAssertEqual(parsed.saePK, true)
        let element = parsed.elements.first { $0.elementId == 244 }
        XCTAssertEqual(element?.name, "RSNXE")
        XCTAssertTrue(element?.summary.contains("SAE Hash-to-Element") == true)
        XCTAssertTrue(element?.summary.contains("SAE-PK") == true)
    }

    func testMdieReportsFTOverDS() {
        let parsed = InformationElementParser.parse(Data(ie(54, [0x12, 0x34, 0x01])))
        XCTAssertEqual(parsed.ftOverDS, true)
        let element = parsed.elements.first { $0.elementId == 54 }
        XCTAssertEqual(element?.name, "Mobility Domain")
        XCTAssertTrue(element?.summary.contains("FT over DS") == true)
    }

    func testRmAndExtendedCapabilitiesReportNeighborAndTransitionBits() {
        let rm = InformationElementParser.parse(Data(ie(70, [0x02, 0, 0, 0, 0])))
        XCTAssertEqual(rm.neighborReport, true)
        let ext = InformationElementParser.parse(Data(ie(127, [0, 0, 0x08])))
        XCTAssertEqual(ext.bssTransition, true)
        let element = ext.elements.first { $0.elementId == 127 }
        XCTAssertTrue(element?.summary.contains("BSS Transition") == true)
    }

    func testNeighborReportElementIsDecoded() throws {
        let payload: [UInt8] = [
            0x00, 0x11, 0x22, 0x33, 0x44, 0x55,
            0xAF, 0x58, 0x00, 0x00,
            0x51, 0x06, 0x07,
        ]
        let parsed = InformationElementParser.parse(Data(ie(52, payload)))
        let element = try XCTUnwrap(parsed.elements.first { $0.elementId == 52 })
        XCTAssertEqual(element.name, "Neighbor Report")
        XCTAssertTrue(element.summary.contains("00:11:22:33:44:55"), element.summary)
        XCTAssertTrue(element.summary.contains("reachable"), element.summary)
        XCTAssertTrue(element.detailLines.contains { $0.contains("PHY Type: HT") })
    }

    func testWpsStateLockedAndVersion2() {
        var payload: [UInt8] = [0x00, 0x50, 0xF2, 0x04]
        payload += wpsAttribute(type: 0x104A, value: [0x10])
        payload += wpsAttribute(type: 0x1044, value: [0x02])
        payload += wpsAttribute(type: 0x1057, value: [0x01])
        payload += wpsAttribute(type: 0x1041, value: [0x01])
        payload += wpsAttribute(type: 0x1012, value: [0x00, 0x04])
        payload += wpsAttribute(type: 0x1008, value: [0x01, 0x80])
        payload += wpsAttribute(type: 0x1049, value: [0x00, 0x37, 0x2A, 0x00, 0x01, 0x20])
        let parsed = InformationElementParser.parse(Data(ie(221, payload)))
        XCTAssertEqual(parsed.wpsEnabled, true)
        XCTAssertEqual(parsed.wpsState, "Configured")
        XCTAssertEqual(parsed.wpsLocked, true)
        XCTAssertEqual(parsed.wpsSelectedRegistrar, true)
        XCTAssertEqual(parsed.wpsVersion2, 0x20)
        XCTAssertEqual(parsed.wpsConfigMethods, ["PushButton", "Keypad"])
        let element = parsed.elements.first { $0.elementId == 221 }
        XCTAssertTrue(element?.detailLines.contains { $0.contains("PushButton") } == true)
        XCTAssertTrue(element?.detailLines.contains { $0.contains("Setup locked") } == true)
    }

    func testWpsTruncatedAttributesAreRejected() {
        var payload: [UInt8] = [0x00, 0x50, 0xF2, 0x04]
        payload += wpsAttribute(type: 0x104A, value: [0x10])
        payload += wpsAttribute(type: 0x1044, value: [0x02])
        payload += [0x10, 0x47, 0x00, 0x10, 0x00, 0x11, 0x22, 0x33]
        let parsed = InformationElementParser.parse(Data(ie(221, payload)))
        XCTAssertEqual(parsed.wpsEnabled, true)
        XCTAssertNil(parsed.wpsState)
        XCTAssertTrue(parsed.wpsSummary?.contains("malformed") == true)
    }

    func testWpsStringsTrimTrailingNULs() {
        let payload: [UInt8] =
            [0x00, 0x50, 0xF2, 0x04]
            + wpsAttribute(type: 0x1021, value: Array("Acme".utf8) + [0, 0, 0, 0])
        let parsed = InformationElementParser.parse(Data(ie(221, payload)))
        let element = parsed.elements.first { $0.elementId == 221 }
        XCTAssertTrue(element?.detailLines.contains("Manufacturer: Acme") == true)
    }

    func testOweTransitionVendorElementDecodesPartner() throws {
        let payload: [UInt8] =
            [0x50, 0x6F, 0x9A, 0x1C, 0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF]
            + Array("Open Guest".utf8)
        let parsed = InformationElementParser.parse(Data(ie(221, payload)))
        let element = try XCTUnwrap(parsed.elements.first { $0.elementId == 221 })
        XCTAssertEqual(element.name, "OWE Transition")
        XCTAssertTrue(element.summary.contains("aa:bb:cc:dd:ee:ff"), element.summary)
        XCTAssertTrue(element.detailLines.contains { $0.contains("Open Guest") })
    }

    // MARK: - Builders

    private func ie(_ id: UInt8, _ payload: [UInt8]) -> [UInt8] {
        [id, UInt8(payload.count)] + payload
    }

    private func rsnPayload(pmfRequired: Bool, akmType: UInt8 = 2) -> [UInt8] {
        var payload: [UInt8] = [
            0x01, 0x00,  // version
            0x00, 0x0F, 0xAC, 0x04,  // group cipher: CCMP-128
            0x01, 0x00,  // pairwise count
            0x00, 0x0F, 0xAC, 0x04,  // pairwise cipher: CCMP-128
            0x01, 0x00,  // AKM count
            0x00, 0x0F, 0xAC, akmType,  // AKM
        ]
        if pmfRequired {
            payload += [0xC0, 0x00]  // PMF required + capable
        } else {
            payload += [0x00, 0x00]
        }
        return payload
    }

    private func wpsPayload() -> [UInt8] {
        var payload: [UInt8] = [0x00, 0x50, 0xF2, 0x04]  // WFA OUI + WPS type
        payload += wpsAttribute(type: 0x1044, value: [0x02])
        payload += wpsAttribute(type: 0x1011, value: Array("Test AP".utf8))
        payload += wpsAttribute(type: 0x1023, value: Array("AP-1".utf8))
        return payload
    }

    private func wpsAttribute(type: UInt16, value: [UInt8]) -> [UInt8] {
        [UInt8(type >> 8), UInt8(type & 0xFF), 0x00, UInt8(value.count)] + value
    }
}

final class EHTInformationElementTests: XCTestCase {
    func testEhtOperationReports320MHz() throws {
        // Element 255, extension 106, params, 4-byte MCS, control width=4.
        let payload: [UInt8] = [106, 0x01, 0, 0, 0, 0, 0x04, 0x2A, 0x2A]
        var data = Data([255, UInt8(payload.count)])
        data.append(contentsOf: payload)
        let parsed = InformationElementParser.parse(data)
        let element = try XCTUnwrap(parsed.elements.first { $0.name.contains("EHT Operation") })
        XCTAssertTrue(element.summary.contains("320 MHz"))
    }

    func testEhtOperationDecodesPuncturingBitmap() throws {
        // params = info present | bitmap present, control width=2 (80 MHz),
        // CCFS0=42, CCFS1=42, bitmap 0x0005: bits 0 and 2 punctured.
        let payload: [UInt8] = [106, 0x03, 0, 0, 0, 0, 0x02, 0x2A, 0x2A, 0x05, 0x00]
        var data = Data([255, UInt8(payload.count)])
        data.append(contentsOf: payload)
        let parsed = InformationElementParser.parse(data)
        let element = try XCTUnwrap(parsed.elements.first { $0.name.contains("EHT Operation") })
        XCTAssertTrue(element.summary.contains("80 MHz"), element.summary)
        XCTAssertTrue(element.summary.contains("punctured"), element.summary)
        XCTAssertTrue(
            element.detailLines.contains { $0.contains("Punctured subchannels: 1, 3 (of 4)") },
            "\(element.detailLines)"
        )
        XCTAssertTrue(
            element.detailLines.contains { $0.contains("Channel center segment 0: 42") },
            "\(element.detailLines)"
        )
    }

    func testEhtOperationWithoutBitmapReportsNone() throws {
        let payload: [UInt8] = [106, 0x01, 0, 0, 0, 0, 0x02, 0x2A, 0x2A]
        var data = Data([255, UInt8(payload.count)])
        data.append(contentsOf: payload)
        let parsed = InformationElementParser.parse(data)
        let element = try XCTUnwrap(parsed.elements.first { $0.name.contains("EHT Operation") })
        XCTAssertFalse(element.summary.contains("punctured"))
        XCTAssertFalse(element.detailLines.contains { $0.contains("Punctured subchannels") })
    }

    func testEhtCapabilitiesIsDecoded() throws {
        let payload: [UInt8] = [108] + Array(repeating: 0, count: 11)
        var data = Data([255, UInt8(payload.count)])
        data.append(contentsOf: payload)
        let parsed = InformationElementParser.parse(data)
        XCTAssertTrue(parsed.elements.contains { $0.name.contains("EHT Capabilities") })
    }
}

final class RsnOverrideElementTests: XCTestCase {
    /// WPA3 v3.5 §14.4: vendor IE, OUI 50-6F-9A, OUI type 0x29/0x2A, then the
    /// RSNE Information field.
    private func overridePayload(type: UInt8, akm: UInt8) -> [UInt8] {
        [0x50, 0x6F, 0x9A, type] + [
            0x01, 0x00,  // version
            0x00, 0x0F, 0xAC, 0x04,  // group cipher: CCMP-128
            0x01, 0x00,  // pairwise count
            0x00, 0x0F, 0xAC, 0x04,  // pairwise cipher: CCMP-128
            0x01, 0x00,  // AKM count
            0x00, 0x0F, 0xAC, akm,  // AKM suite
            0xC0, 0x00,  // PMF required + capable
        ]
    }

    func testRsnOverrideDecodesAkmsAndCapabilities() throws {
        var data = Data([221, 24])
        data.append(contentsOf: overridePayload(type: 0x29, akm: 0x08))
        let parsed = InformationElementParser.parse(data)
        let element = try XCTUnwrap(parsed.elements.first { $0.name == "RSNE Override" })
        XCTAssertTrue(element.summary.contains("CCMP-128"))
        XCTAssertTrue(element.summary.contains("SAE"), "\(element.summary)")
        XCTAssertTrue(element.detailLines.contains { $0.contains("PMF Required") })
        XCTAssertTrue(element.detailLines.contains { $0.contains("Overrides the RSNE") })
    }

    func testRsnOverride2IsNamedSeparately() throws {
        var data = Data([221, 24])
        data.append(contentsOf: overridePayload(type: 0x2A, akm: 0x18))
        let parsed = InformationElementParser.parse(data)
        let element = try XCTUnwrap(parsed.elements.first { $0.name == "RSNE Override 2" })
        XCTAssertTrue(element.detailLines.contains { $0.contains("AKM Suite(s):") })
    }

    func testTruncatedRsnOverrideFallsBackToRaw() throws {
        var data = Data([221, 6])
        data.append(contentsOf: [0x50, 0x6F, 0x9A, 0x29, 0x01, 0x00])
        let parsed = InformationElementParser.parse(data)
        let element = try XCTUnwrap(parsed.elements.first { $0.name == "RSNE Override" })
        XCTAssertTrue(element.summary.hasPrefix("Raw:"))
    }

    func testRsnxeOverrideDecodesExtendedCapabilities() throws {
        // RSNXE Information field: length nibble = 1 means two octets, then
        // SAE H2E (bit 5) and Secure LTF (bit 8).
        var data = Data([221, 9])
        data.append(contentsOf: [0x50, 0x6F, 0x9A, 0x2B, 0x21, 0x01, 0x00, 0x00, 0x00])
        let parsed = InformationElementParser.parse(data)
        let element = try XCTUnwrap(parsed.elements.first { $0.name == "RSNXE Override" })
        XCTAssertTrue(element.summary.contains("SAE Hash-to-Element"), "\(element.summary)")
        XCTAssertTrue(element.summary.contains("Secure LTF"), "\(element.summary)")
        XCTAssertFalse(element.summary.contains("SAE-PK"), "\(element.summary)")
        XCTAssertTrue(element.detailLines.contains { $0.contains("Field length: 2") })
        XCTAssertTrue(element.detailLines.contains { $0.contains("Overrides the RSNXE") })
    }

    func testRsnxeOverrideWithoutCapabilitiesAndTruncatedPayload() throws {
        var empty = Data([221, 5])
        empty.append(contentsOf: [0x50, 0x6F, 0x9A, 0x2B, 0x00])
        var truncated = Data([221, 6])
        truncated.append(contentsOf: [0x50, 0x6F, 0x9A, 0x2B, 0x03, 0x20])

        let parsed = InformationElementParser.parse(empty + truncated)
        let elements = parsed.elements.filter { $0.name == "RSNXE Override" }
        XCTAssertEqual(elements.count, 2)
        XCTAssertTrue(elements[0].summary.contains("no extended capabilities"))
        XCTAssertTrue(elements[1].detailLines.contains { $0.contains("Payload truncated") })
    }

    func testWfaCapabilitiesDecodeQosManagementBits() throws {
        var data = Data([221, 7])
        data.append(contentsOf: [0x50, 0x6F, 0x9A, 0x23, 0x03, 0x00, 0x00])
        let parsed = InformationElementParser.parse(data)
        let element = try XCTUnwrap(parsed.elements.first { $0.name == "WFA Capabilities" })
        XCTAssertTrue(element.summary.contains("QoS Management DSCP Policy"))
        XCTAssertTrue(element.summary.contains("Unsolicited DSCP Policy"))
        XCTAssertFalse(element.summary.contains("Non-EHT"))
        XCTAssertTrue(element.detailLines.contains { $0.contains("03 00 00") })
    }

    func testWfaCapabilitiesWithoutBitsIsNamed() throws {
        var data = Data([221, 5])
        data.append(contentsOf: [0x50, 0x6F, 0x9A, 0x23, 0x00])
        let parsed = InformationElementParser.parse(data)
        let element = try XCTUnwrap(parsed.elements.first { $0.name == "WFA Capabilities" })
        XCTAssertTrue(element.summary.contains("none"))
        XCTAssertTrue(element.detailLines.contains { $0.contains("none advertised") })
    }

    func testRsnSelectionIsDecoded() throws {
        var data = Data([221, 5])
        data.append(contentsOf: [0x50, 0x6F, 0x9A, 0x2C, 0x02])
        let parsed = InformationElementParser.parse(data)
        let element = try XCTUnwrap(parsed.elements.first { $0.name == "RSN Selection" })
        XCTAssertTrue(element.summary.contains("0x02"))
        XCTAssertTrue(element.detailLines.contains { $0.contains("Variant: 0x02") })
    }

    func testHotspotAndSaePkAreNamed() throws {
        var hotspot = Data([221, 8])
        hotspot.append(contentsOf: [0x50, 0x6F, 0x9A, 0x10, 0x01, 0x02, 0x03, 0x04])
        var saePk = Data([221, 8])
        saePk.append(contentsOf: [0x50, 0x6F, 0x9A, 0x1F, 0x01, 0x02, 0x03, 0x04])

        let parsed = InformationElementParser.parse(hotspot + saePk)
        let names = parsed.elements.map(\.name)
        XCTAssertTrue(names.contains("Hotspot 2.0"))
        XCTAssertTrue(names.contains("SAE-PK"))
    }
}

final class MultiLinkInformationElementTests: XCTestCase {
    func testMultiLinkElementIsDecoded() throws {
        let payload: [UInt8] = [107, 0x00, 0x00, 0x10, 0x00, 0x01]
        var data = Data([255, UInt8(payload.count)])
        data.append(contentsOf: payload)
        let parsed = InformationElementParser.parse(data)
        let element = try XCTUnwrap(parsed.elements.first { $0.name.contains("Multi-Link") })
        XCTAssertTrue(element.summary.contains("Basic"))
    }
}

final class MultiLinkProfileTests: XCTestCase {
    func testBasicMultiLinkDecodesMldAndLink() throws {
        // control=basic, presence=link-id, common-len=8, MLD 6 bytes, link id, then per-STA profile.
        let payload: [UInt8] = [
            107, 0x00, 0x00, 0x10, 0x00,
            0x08, 0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF, 0x00,
            0x00, 0x02, 0x01, 0x00,
        ]
        var data = Data([255, UInt8(payload.count)])
        data.append(contentsOf: payload)
        let parsed = InformationElementParser.parse(data)
        let element = try XCTUnwrap(parsed.elements.first { $0.name.contains("Multi-Link") })
        XCTAssertTrue(element.summary.contains("AP MLD AA:BB:CC:DD:EE:FF"))
        XCTAssertTrue(element.summary.contains("links 1") || element.summary.contains("link 1"))
        XCTAssertTrue(element.detailLines.contains { $0.contains("Per-STA profile link IDs") })
    }

    func testPerSTAProfileReadsMACAfterSTAInfoLength() throws {
        // Per-STA Profile: STA Control (link 1, MAC present), STA Info Length = 7, then MAC.
        let payload: [UInt8] = [
            107, 0x00, 0x00, 0x10, 0x00,
            0x08, 0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF, 0x00,
            0x00, 0x09, 0x21, 0x00, 0x07, 0x11, 0x22, 0x33, 0x44, 0x55, 0x66,
        ]
        var data = Data([255, UInt8(payload.count)])
        data.append(contentsOf: payload)
        let parsed = InformationElementParser.parse(data)
        let element = try XCTUnwrap(parsed.elements.first { $0.name.contains("Multi-Link") })
        XCTAssertTrue(
            element.detailLines.contains("Link 1 BSSID: 11:22:33:44:55:66"),
            "detailLines: \(element.detailLines)"
        )
    }
}

final class AdvancedInformationElementTests: XCTestCase {
    func testBssLoadReportsStationCountUtilizationAndAdmissionCapacity() throws {
        let parsed = InformationElementParser.parse(Data([11, 5, 0x12, 0x00, 0x7F, 0x34, 0x12]))
        let element = try XCTUnwrap(parsed.elements.first { $0.elementId == 11 })
        XCTAssertEqual(element.name, "BSS Load")
        XCTAssertEqual(parsed.stations, 18)
        XCTAssertEqual(parsed.channelUtilization, 50)
        XCTAssertTrue(element.summary.contains("18 stations"), element.summary)
        XCTAssertTrue(element.detailLines.contains { $0.contains("Available admission capacity: 4660") })
        XCTAssertTrue(element.detailLines.contains { $0.contains("AP-reported") })
    }

    func testWmmParameterDecodesFourAccessCategories() throws {
        let payload: [UInt8] = [
            0x00, 0x50, 0xF2, 0x02, 0x01, 0x01, 0x80, 0x00,
            0x03, 0xA4, 0x00, 0x00,
            0x27, 0xA4, 0x00, 0x00,
            0x42, 0xA4, 0x00, 0x00,
            0x62, 0x32, 0x00, 0x00,
        ]
        let parsed = InformationElementParser.parse(Data([221, UInt8(payload.count)] + payload))
        let element = try XCTUnwrap(parsed.elements.first { $0.elementId == 221 })
        XCTAssertTrue(element.summary.contains("Wireless Multimedia (WMM)"), element.summary)
        XCTAssertTrue(element.detailLines.contains { $0.contains("U-APSD: yes") })
        XCTAssertTrue(element.detailLines.contains { $0.contains("WMM BE: AIFSN 3, ECW 4-10, TXOP 0") })
        XCTAssertTrue(element.detailLines.contains { $0.contains("WMM VO: AIFSN 2") })
    }

    func testRsnGroupManagementCipherAndPmf() throws {
        let body: [UInt8] = [
            0x01, 0x00,
            0x00, 0x0F, 0xAC, 0x04,
            0x01, 0x00, 0x00, 0x0F, 0xAC, 0x04,
            0x02, 0x00, 0x00, 0x0F, 0xAC, 0x02, 0x00, 0x0F, 0xAC, 0x08,
            0x80, 0x00,
            0x00, 0x00,
            0x00, 0x0F, 0xAC, 0x06,
        ]
        let parsed = InformationElementParser.parse(Data([48, UInt8(body.count)] + body))
        let element = try XCTUnwrap(parsed.elements.first { $0.name == "RSNE" })
        XCTAssertEqual(parsed.pmfCapable, true)
        XCTAssertEqual(parsed.pmfRequired, false)
        XCTAssertTrue(element.detailLines.contains("Group Management Cipher: BIP-CMAC-128"))
        XCTAssertTrue(element.summary.contains("SAE"), element.summary)
    }

    func testBeaconProtectionNeedsFullExtendedCapabilities() throws {
        let full: [UInt8] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0x10]
        let parsed = InformationElementParser.parse(Data([127, 11] + full))
        let element = try XCTUnwrap(parsed.elements.first { $0.elementId == 127 })
        XCTAssertTrue(element.summary.contains("Beacon Protection"), element.summary)
        let short: [UInt8] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
        let other = InformationElementParser.parse(Data([127, 10] + short))
        let otherElement = try XCTUnwrap(other.elements.first { $0.elementId == 127 })
        XCTAssertFalse(otherElement.summary.contains("Beacon Protection"))
    }

    func testRsnxeDecodesHigherCapabilityBits() throws {
        let parsed = InformationElementParser.parse(Data([244, 4, 0x03, 0x00, 0x20, 0x08]))
        let element = try XCTUnwrap(parsed.elements.first { $0.elementId == 244 })
        XCTAssertTrue(element.detailLines.contains { $0.contains("SSID Protection") })
        XCTAssertTrue(element.detailLines.contains { $0.contains("Association Frame Encryption") })
    }
}
