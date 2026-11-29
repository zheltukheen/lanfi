import XCTest

/// G15: SNMPv3/USM framing and cryptography. The network half needs a switch;
/// the wire format and the keys are checked against RFC 3414's own vectors.
final class SNMPv3Tests: XCTestCase {
    private let engineID: [UInt8] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2]

    private func hex(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02x", $0) }.joined()
    }

    private func context(
        level: SNMPSecurityLevel, auth: SNMPAuthProtocol = .sha256,
        priv: SNMPPrivProtocol = .aes128, authPassword: String = "authpass123",
        privacyPassword: String = "privpass123"
    ) -> SNMPv3Security {
        SNMPv3Security(
            credentials: SNMPv3Credentials(
                userName: "lanfi", securityLevel: level, authProtocol: auth,
                authPassword: authPassword, privacyProtocol: priv,
                privacyPassword: privacyPassword),
            engineID: engineID, engineBoots: 12, engineTime: 3_600, engineDate: Date())
    }

    private func scopedPDU() -> [UInt8] {
        let pdu = SNMPBER.pdu(tag: 0xA1, oids: [SNMPOID.systemName], requestID: 7)
        return SNMPv3Message.scopedPDU(contextEngineID: engineID, pdu: pdu)
    }

    // MARK: - Keys

    /// RFC 3414 A.3, password "maplesyrup", engine id 00…02.
    func testPasswordToKeyMatchesTheStandardVectors() {
        let md5 = USMCrypto.key(for: "maplesyrup", protocol: .md5)
        XCTAssertEqual(hex(md5), "9faf3283884e92834ebc9847d8edd963")
        XCTAssertEqual(
            hex(USMCrypto.localizedKey(md5, engineID: engineID, protocol: .md5)),
            "526f5eed9fcce26f8964c2930787d82b")

        let sha1 = USMCrypto.key(for: "maplesyrup", protocol: .sha1)
        XCTAssertEqual(hex(sha1), "9fb5cc0381497b3793528939ff788d5d79145211")
        XCTAssertEqual(
            hex(USMCrypto.localizedKey(sha1, engineID: engineID, protocol: .sha1)),
            "6695febc9288e36282235fc7151f128497b38f3f")
    }

    func testTheKeyBelongsToTheEngineAndThePassword() {
        let key = USMCrypto.key(for: "maplesyrup", protocol: .sha256)
        let otherEngine = USMCrypto.localizedKey(
            key, engineID: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 3], protocol: .sha256)
        XCTAssertNotEqual(
            USMCrypto.localizedKey(key, engineID: engineID, protocol: .sha256), otherEngine)
        XCTAssertNotEqual(
            USMCrypto.key(for: "maplesyrup2", protocol: .sha256)
                .prefix(16), key.prefix(16))
    }

    func testDigestCoversTheWholeMessage() {
        let key = USMCrypto.key(for: "authpass123", protocol: .sha512)
        let first = USMCrypto.digest(protocol: .sha512, key: key, message: [1, 2, 3])
        XCTAssertEqual(first.count, 64)
        XCTAssertNotEqual(
            first, USMCrypto.digest(protocol: .sha512, key: key, message: [1, 2, 4]))
    }

    // MARK: - Framing

    func testAuthPrivMessageRoundTripsThroughTheWireFormat() throws {
        let security = context(level: .authPriv)
        let scoped = scopedPDU()
        let message = SNMPv3Message(
            messageID: 4_242, scopedPDU: scoped, securityLevel: .authPriv, salt: 9)
        let bytes = try security.encoded(message)

        let parsed = try XCTUnwrap(SNMPv3Message.parse(bytes))
        XCTAssertEqual(parsed.message.messageID, 4_242)
        XCTAssertEqual(parsed.message.securityLevel, .authPriv)
        XCTAssertEqual(parsed.message.usm.userName, "lanfi")
        XCTAssertEqual(parsed.message.usm.engineID, engineID)
        XCTAssertEqual(parsed.message.usm.engineBoots, 12)
        XCTAssertEqual(parsed.message.usm.privacyParameters.count, 8)
        XCTAssertTrue(
            parsed.message.scopedPDU.isEmpty, "an encrypted message carries no clear scoped PDU")
        XCTAssertNotNil(parsed.ciphertext)
        XCTAssertTrue(security.verifies(parsed, raw: bytes))

        let plaintext = try XCTUnwrap(security.plaintext(of: parsed))
        XCTAssertEqual(plaintext, scoped)
        XCTAssertEqual(
            SNMPv3Message.decodeScopedPDU(plaintext)?.contextEngineID, engineID)
    }

    func testAuthOnlyMessageKeepsTheScopedPDUInTheClear() throws {
        let security = context(level: .authNoPriv, auth: .sha1)
        let message = SNMPv3Message(
            messageID: 7, scopedPDU: scopedPDU(), securityLevel: .authNoPriv, salt: 0)
        let bytes = try security.encoded(message)

        let parsed = try XCTUnwrap(SNMPv3Message.parse(bytes))
        XCTAssertNil(parsed.ciphertext)
        XCTAssertEqual(parsed.message.scopedPDU, scopedPDU())
        XCTAssertTrue(security.verifies(parsed, raw: bytes))
        XCTAssertEqual(parsed.message.securityLevel, .authNoPriv)
    }

    func testDiscoveryProbeIsReportableAndUnauthenticated() throws {
        let message = SNMPv3Message(
            messageID: 1,
            scopedPDU: SNMPv3Message.scopedPDU(
                contextEngineID: [],
                pdu: SNMPBER.pdu(tag: 0xA0, oids: [SNMPOID.systemName], requestID: 1)),
            securityLevel: .noAuthNoPriv)
        let (bytes, authOffset) = message.berEncoded()
        XCTAssertNil(authOffset)

        let parsed = try XCTUnwrap(SNMPv3Message.parse(bytes))
        XCTAssertTrue(parsed.message.reportable)
        XCTAssertEqual(parsed.message.securityLevel, .noAuthNoPriv)
        XCTAssertTrue(parsed.message.usm.engineID.isEmpty)
        XCTAssertTrue(parsed.message.usm.userName.isEmpty)
    }

    /// A wrong password must not verify, and neither must a message whose
    /// digest was altered on the way.
    func testAWrongKeyOrAnEditedDigestDoesNotVerify() throws {
        let sender = context(level: .authNoPriv, auth: .sha256)
        let message = SNMPv3Message(
            messageID: 5, scopedPDU: scopedPDU(), securityLevel: .authNoPriv)
        let bytes = try sender.encoded(message)
        let parsed = try XCTUnwrap(SNMPv3Message.parse(bytes))

        let stranger = context(level: .authNoPriv, auth: .sha256, authPassword: "otherpass1")
        XCTAssertFalse(stranger.verifies(parsed, raw: bytes))

        var edited = bytes
        edited[parsed.authRange.lowerBound] ^= 0xFF
        let editedParsed = try XCTUnwrap(SNMPv3Message.parse(edited))
        XCTAssertFalse(sender.verifies(editedParsed, raw: edited))
    }

    // MARK: - Privacy

    /// MD5 gives the 16-byte key DES needs, and DES pads to eight octets, so
    /// this also checks that the padding is trimmed by the BER length.
    func testDESPrivacyRoundTripsAndTrimsPadding() throws {
        let security = context(level: .authPriv, auth: .md5, priv: .des)
        let scoped = scopedPDU()
        let message = SNMPv3Message(
            messageID: 11, scopedPDU: scoped, securityLevel: .authPriv, salt: 0x1234)
        let bytes = try security.encoded(message)

        let parsed = try XCTUnwrap(SNMPv3Message.parse(bytes))
        XCTAssertEqual(parsed.message.usm.privacyParameters.count, 8)
        XCTAssertTrue(security.verifies(parsed, raw: bytes))
        XCTAssertEqual(try XCTUnwrap(security.plaintext(of: parsed)), scoped)
    }

    func testAESPrivacyUsesTheEngineClockInItsIV() throws {
        let security = context(level: .authPriv, priv: .aes128)
        let scoped = scopedPDU()
        let message = SNMPv3Message(
            messageID: 12, scopedPDU: scoped, securityLevel: .authPriv, salt: 77)
        let parsed = try XCTUnwrap(SNMPv3Message.parse(try security.encoded(message)))
        XCTAssertEqual(parsed.message.usm.privacyParameters.count, 8)
        XCTAssertEqual(try XCTUnwrap(security.plaintext(of: parsed)), scoped)
    }

    // MARK: - Scoped PDU and credentials

    func testScopedPDUYieldsTheAgentsBindings() throws {
        let binding = SNMPBER.tlv(
            0x30, (SNMPBER.oid(SNMPOID.systemName) ?? []) + SNMPBER.octetString("switch-1"))
        let response = SNMPBER.tlv(
            0xA2,
            SNMPBER.integer(9) + SNMPBER.integer(0) + SNMPBER.integer(0)
                + SNMPBER.tlv(0x30, binding))
        let scoped = SNMPv3Message.scopedPDU(
            contextEngineID: engineID, contextName: "ctx", pdu: response)

        let decoded = try XCTUnwrap(SNMPv3Message.decodeScopedPDU(scoped))
        XCTAssertEqual(decoded.contextEngineID, engineID)
        XCTAssertEqual(decoded.contextName, "ctx")
        let bindings = SNMPBER.pduBindings(decoded.pdu)
        XCTAssertEqual(bindings.first?.oid, SNMPOID.systemName)
        XCTAssertEqual(bindings.first?.value, .string("switch-1"))
    }

    func testCredentialsRequireAUserAndEightCharacterPasswords() {
        XCTAssertNotNil(
            SNMPv3Credentials(
                userName: " ", securityLevel: .authPriv, authPassword: "12345678",
                privacyPassword: "12345678"
            ).problem)
        XCTAssertNotNil(
            SNMPv3Credentials(
                userName: "lanfi", securityLevel: .authPriv, authPassword: "short",
                privacyPassword: "12345678"
            ).problem)
        XCTAssertNotNil(
            SNMPv3Credentials(
                userName: "lanfi", securityLevel: .authPriv, authPassword: "12345678",
                privacyPassword: "short"
            ).problem)
        XCTAssertNil(SNMPv3Credentials(userName: "lanfi", securityLevel: .noAuthNoPriv).problem)
        XCTAssertNil(
            SNMPv3Credentials(
                userName: "lanfi", securityLevel: .authNoPriv, authPassword: "12345678"
            ).problem)
    }
}
