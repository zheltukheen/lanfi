import CommonCrypto
import CryptoKit
import Foundation

/// G15: SNMPv3 user-based security, client side only.
///
/// Everything here is the wire format and the cryptography: message framing,
/// password-to-key and key localization (RFC 3414), HMAC authentication, and DES
/// or AES-128 privacy (RFC 3414 §8, RFC 3826). The transport lives in
/// `SNMPClient`, so the encoding can be tested without a switch.
enum SNMPv3Error: LocalizedError, Equatable {
    case cryptoFailed

    var errorDescription: String? {
        switch self {
        case .cryptoFailed: return String(localized: "The SNMPv3 message could not be encrypted.")
        }
    }
}

enum SNMPSecurityLevel: String, CaseIterable, Identifiable, Sendable {
    case noAuthNoPriv
    case authNoPriv
    case authPriv

    var id: String { rawValue }

    var title: String {
        switch self {
        case .noAuthNoPriv: return String(localized: "No auth, no privacy")
        case .authNoPriv: return String(localized: "Authentication only")
        case .authPriv: return String(localized: "Authentication and privacy")
        }
    }

    var authenticates: Bool { self != .noAuthNoPriv }
    var encrypts: Bool { self == .authPriv }
}

enum SNMPAuthProtocol: String, CaseIterable, Identifiable, Sendable {
    case md5
    case sha1
    case sha256
    case sha512

    var id: String { rawValue }

    /// Protocol names are the same in every language, so they stay as they are.
    var title: String {
        switch self {
        case .md5: return "MD5"
        case .sha1: return "SHA-1"
        case .sha256: return "SHA-256"
        case .sha512: return "SHA-512"
        }
    }

    /// Octets the password-to-key hash produces, which is also the localized
    /// key length (RFC 3414 §A.2, RFC 7860 §4).
    var keyLength: Int {
        switch self {
        case .md5: return 16
        case .sha1: return 20
        case .sha256: return 32
        case .sha512: return 64
        }
    }
}

enum SNMPPrivProtocol: String, CaseIterable, Identifiable, Sendable {
    case des
    case aes128

    var id: String { rawValue }

    var title: String {
        switch self {
        case .des: return "DES"
        case .aes128: return "AES-128"
        }
    }
}

/// What the sheet collects. Nothing here is persisted: like the v2c community,
/// the passwords live for one read.
struct SNMPv3Credentials: Equatable, Sendable {
    var userName: String
    var securityLevel: SNMPSecurityLevel = .authPriv
    var authProtocol: SNMPAuthProtocol = .sha256
    var authPassword: String = ""
    var privacyProtocol: SNMPPrivProtocol = .aes128
    var privacyPassword: String = ""

    /// RFC 3414 wants at least eight octets in an authentication or privacy
    /// password; a shorter one is refused here instead of at the switch.
    var problem: String? {
        if userName.trimmingCharacters(in: .whitespaces).isEmpty {
            return String(localized: "Enter the SNMPv3 user name.")
        }
        if securityLevel.authenticates, authPassword.utf8.count < 8 {
            return String(localized: "The authentication password needs at least 8 characters.")
        }
        if securityLevel.encrypts, privacyPassword.utf8.count < 8 {
            return String(localized: "The privacy password needs at least 8 characters.")
        }
        return nil
    }

    var isValid: Bool { problem == nil }
}

/// The USM half of SNMPv3 that reads need: hashes, key localization and the
/// truncated HMAC that signs a whole message.
enum USMCrypto {
    /// RFC 3414 §A.2: the passphrase repeated to 1 MiB, hashed once.
    static func key(for password: String, protocol proto: SNMPAuthProtocol) -> [UInt8] {
        let seed = Array(password.utf8)
        guard !seed.isEmpty else { return [] }
        let megabyte = 1_048_576
        var stream: [UInt8] = []
        stream.reserveCapacity(megabyte)
        while stream.count < megabyte {
            stream.append(contentsOf: seed.prefix(megabyte - stream.count))
        }
        return hash(proto, stream)
    }

    /// `Kul = H(Ku ‖ engineID ‖ Ku)`: the key belongs to one engine, so the same
    /// passphrase yields a different key on every switch.
    static func localizedKey(
        _ key: [UInt8], engineID: [UInt8], protocol proto: SNMPAuthProtocol
    ) -> [UInt8] {
        guard !key.isEmpty else { return [] }
        return hash(proto, key + engineID + key)
    }

    /// HMAC over the whole encoded message; callers keep its first 12 octets.
    static func digest(
        protocol proto: SNMPAuthProtocol, key: [UInt8], message: [UInt8]
    ) -> [UInt8] {
        switch proto {
        case .md5: return hmac(Insecure.MD5.self, key: key, message: message)
        case .sha1: return hmac(Insecure.SHA1.self, key: key, message: message)
        case .sha256: return hmac(SHA256.self, key: key, message: message)
        case .sha512: return hmac(SHA512.self, key: key, message: message)
        }
    }

    static func hash(_ proto: SNMPAuthProtocol, _ bytes: [UInt8]) -> [UInt8] {
        switch proto {
        case .md5: return Array(Insecure.MD5.hash(data: Data(bytes)))
        case .sha1: return Array(Insecure.SHA1.hash(data: Data(bytes)))
        case .sha256: return Array(SHA256.hash(data: Data(bytes)))
        case .sha512: return Array(SHA512.hash(data: Data(bytes)))
        }
    }

    private static func hmac<H: HashFunction>(
        _ type: H.Type, key: [UInt8], message: [UInt8]
    ) -> [UInt8] {
        Array(HMAC<H>.authenticationCode(for: Data(message), using: SymmetricKey(data: Data(key))))
    }
}

/// The privacy half: DES-CBC with its salt-derived IV (RFC 3414 §8) and
/// AES-128-CFB with `boots ‖ time ‖ salt` as the IV (RFC 3826).
enum USMPrivacy {
    static func encrypt(
        protocol proto: SNMPPrivProtocol, key: [UInt8], engineBoots: Int, engineTime: Int,
        salt: UInt64, scopedPDU: [UInt8]
    ) -> (ciphertext: [UInt8], parameters: [UInt8])? {
        switch proto {
        case .des:
            guard key.count >= 16 else { return nil }
            let parameters = octets(engineBoots) + octets(UInt32(truncatingIfNeeded: salt))
            let iv = zip(Array(key[8..<16]), parameters).map { $0 ^ $1 }
            var padded = scopedPDU
            while padded.count % 8 != 0 { padded.append(0) }
            guard
                let ciphertext = transform(
                    encrypt: true, mode: CCMode(kCCModeCBC), algorithm: CCAlgorithm(kCCAlgorithmDES),
                    key: Array(key.prefix(8)), iv: iv, data: padded)
            else { return nil }
            return (ciphertext, parameters)
        case .aes128:
            guard key.count >= 16 else { return nil }
            let parameters = octets(salt)
            let iv = octets(engineBoots) + octets(engineTime) + parameters
            guard
                let ciphertext = transform(
                    encrypt: true, mode: CCMode(kCCModeCFB), algorithm: CCAlgorithm(kCCAlgorithmAES),
                    key: Array(key.prefix(16)), iv: iv, data: scopedPDU)
            else { return nil }
            return (ciphertext, parameters)
        }
    }

    static func decrypt(
        protocol proto: SNMPPrivProtocol, key: [UInt8], engineBoots: Int, engineTime: Int,
        parameters: [UInt8], ciphertext: [UInt8]
    ) -> [UInt8]? {
        switch proto {
        case .des:
            guard key.count >= 16, parameters.count == 8 else { return nil }
            let iv = zip(Array(key[8..<16]), parameters).map { $0 ^ $1 }
            guard
                let padded = transform(
                    encrypt: false, mode: CCMode(kCCModeCBC),
                    algorithm: CCAlgorithm(kCCAlgorithmDES), key: Array(key.prefix(8)), iv: iv,
                    data: ciphertext)
            else { return nil }
            // DES pads to an eight-octet boundary and carries no length, so the
            // scoped PDU's own BER length says where the real data ends.
            return trimPadding(padded)
        case .aes128:
            guard key.count >= 16, parameters.count == 8 else { return nil }
            let iv = octets(engineBoots) + octets(engineTime) + parameters
            return transform(
                encrypt: false, mode: CCMode(kCCModeCFB), algorithm: CCAlgorithm(kCCAlgorithmAES),
                key: Array(key.prefix(16)), iv: iv, data: ciphertext)
        }
    }

    static func trimPadding(_ plaintext: [UInt8]) -> [UInt8]? {
        guard let (tlv, end) = SNMPBER.parseTLV(plaintext, at: 0), tlv.tag == 0x30 else {
            return nil
        }
        return Array(plaintext[0..<end])
    }

    private static func transform(
        encrypt: Bool, mode: CCMode, algorithm: CCAlgorithm, key: [UInt8], iv: [UInt8],
        data: [UInt8]
    ) -> [UInt8]? {
        var cryptor: CCCryptorRef?
        let created = key.withUnsafeBytes { keyBytes in
            iv.withUnsafeBytes { ivBytes in
                CCCryptorCreateWithMode(
                    CCOperation(encrypt ? kCCEncrypt : kCCDecrypt), mode, algorithm,
                    CCPadding(ccNoPadding), ivBytes.baseAddress, keyBytes.baseAddress, key.count,
                    nil, 0, 0, 0, &cryptor)
            }
        }
        guard created == kCCSuccess, let cryptor else { return nil }
        defer { CCCryptorRelease(cryptor) }

        var output = [UInt8](repeating: 0, count: data.count + kCCBlockSizeAES128)
        var moved = 0
        let status = data.withUnsafeBytes {
            CCCryptorUpdate(cryptor, $0.baseAddress, data.count, &output, output.count, &moved)
        }
        guard status == kCCSuccess else { return nil }
        return Array(output.prefix(moved))
    }

    private static func octets(_ value: Int) -> [UInt8] {
        octets(UInt32(truncatingIfNeeded: value))
    }

    private static func octets(_ value: UInt32) -> [UInt8] {
        [
            UInt8((value >> 24) & 0xFF), UInt8((value >> 16) & 0xFF), UInt8((value >> 8) & 0xFF),
            UInt8(value & 0xFF),
        ]
    }

    private static func octets(_ value: UInt64) -> [UInt8] {
        (0..<8).map { UInt8((value >> UInt64(56 - 8 * $0)) & 0xFF) }
    }
}

/// One SNMPv3 message: the v3 envelope plus the USM security parameters. The
/// scoped PDU is kept in the clear here; `SNMPv3Security` encrypts it and signs
/// the result.
struct SNMPv3Message: Equatable {
    struct USMParameters: Equatable {
        var engineID: [UInt8] = []
        var engineBoots: Int = 0
        var engineTime: Int = 0
        var userName: String = ""
        var authParameters: [UInt8] = []
        var privacyParameters: [UInt8] = []
    }

    var messageID: Int
    var maxSize: Int = 65_507
    var reportable = true
    var usm = USMParameters()
    /// The plaintext scoped PDU, or its ciphertext once `encrypted` is set.
    var scopedPDU: [UInt8]
    var securityLevel: SNMPSecurityLevel = .noAuthNoPriv
    /// Privacy salt seed; the sender increments it for every message.
    var salt: UInt64 = 0

    var flags: UInt8 {
        var flags: UInt8 = 0
        if securityLevel.authenticates { flags |= 0x01 }
        if securityLevel.encrypts { flags |= 0x02 }
        if reportable { flags |= 0x04 }
        return flags
    }

    static func scopedPDU(
        contextEngineID: [UInt8], contextName: String = "", pdu: [UInt8]
    ) -> [UInt8] {
        SNMPBER.tlv(
            0x30, SNMPBER.tlv(0x04, contextEngineID) + SNMPBER.octetString(contextName) + pdu)
    }

    /// Encodes the message with twelve zero octets in the auth field, and says
    /// where they are, so the HMAC can be spliced in afterwards.
    func berEncoded() -> (bytes: [UInt8], authOffset: Int?) {
        let version = SNMPBER.integer(3)
        let globalData = SNMPBER.tlv(
            0x30,
            SNMPBER.integer(messageID) + SNMPBER.integer(maxSize)
                + SNMPBER.tlv(0x04, [flags]) + SNMPBER.integer(3))

        var securityBody: [UInt8] = []
        securityBody += SNMPBER.tlv(0x04, usm.engineID)
        securityBody += SNMPBER.integer(usm.engineBoots)
        securityBody += SNMPBER.integer(usm.engineTime)
        securityBody += SNMPBER.octetString(usm.userName)
        let authOffsetInSecurity =
            securityBody.count + 1
            + SNMPBER.encodeLength(usm.authParameters.count).count
        securityBody += SNMPBER.tlv(0x04, usm.authParameters)
        securityBody += SNMPBER.tlv(0x04, usm.privacyParameters)
        let securityParameters = SNMPBER.tlv(0x30, securityBody)

        var body = version + globalData + SNMPBER.tlv(0x04, securityParameters)
        body += securityLevel.encrypts ? SNMPBER.tlv(0x04, scopedPDU) : scopedPDU
        let bytes = SNMPBER.tlv(0x30, body)

        guard !usm.authParameters.isEmpty else { return (bytes, nil) }
        let securityFieldStart =
            1 + SNMPBER.encodeLength(body.count).count + version.count + globalData.count
        // The USM sequence sits inside the security OCTET STRING, so both
        // headers have to be counted before the auth offset is absolute.
        let securityBodyStart =
            securityFieldStart + 1 + SNMPBER.encodeLength(securityParameters.count).count
            + 1 + SNMPBER.encodeLength(securityBody.count).count
        return (bytes, securityBodyStart + authOffsetInSecurity)
    }

    struct Parsed {
        let message: SNMPv3Message
        /// Where msgAuthenticationParameters sit in the received bytes.
        let authRange: Range<Int>
        /// The encrypted scoped PDU when privacy is on.
        let ciphertext: [UInt8]?
    }

    static func parse(_ bytes: [UInt8]) -> Parsed? {
        guard let (outer, outerEnd) = SNMPBER.parseTLV(bytes, at: 0), outer.tag == 0x30 else {
            return nil
        }

        func fields(_ body: [UInt8], base: Int) -> [(tlv: SNMPBER.TLV, start: Int, end: Int)] {
            var result: [(SNMPBER.TLV, Int, Int)] = []
            var index = 0
            while index < body.count, let (tlv, next) = SNMPBER.parseTLV(body, at: index) {
                result.append((tlv, base + index, base + next))
                index = next
            }
            return result
        }

        let top = fields(outer.body, base: outerEnd - outer.body.count)
        guard top.count >= 4, top[0].tlv.tag == 0x02, top[1].tlv.tag == 0x30,
            top[2].tlv.tag == 0x04, integer(top[0].tlv) == 3
        else { return nil }

        let globalFields = fields(top[1].tlv.body, base: top[1].end - top[1].tlv.body.count)
        guard globalFields.count >= 4 else { return nil }
        let messageID = integer(globalFields[0].tlv)
        let maxSize = integer(globalFields[1].tlv)
        let flagByte = globalFields[2].tlv.body.first ?? 0
        let level: SNMPSecurityLevel =
            flagByte & 0x02 != 0 ? .authPriv : (flagByte & 0x01 != 0 ? .authNoPriv : .noAuthNoPriv)

        let securityBytes = top[2].tlv.body
        guard let (usmSequence, _) = SNMPBER.parseTLV(securityBytes, at: 0),
            usmSequence.tag == 0x30
        else { return nil }
        let usmBodyStart =
            top[2].end - top[2].tlv.body.count + (securityBytes.count - usmSequence.body.count)
        let usmFields = fields(usmSequence.body, base: usmBodyStart)
        guard usmFields.count >= 6, usmFields[0].tlv.tag == 0x04, usmFields[4].tlv.tag == 0x04,
            usmFields[5].tlv.tag == 0x04
        else { return nil }

        let data = top[3]
        var scopedPDU: [UInt8] = []
        var ciphertext: [UInt8]?
        switch data.tlv.tag {
        case 0x04:
            ciphertext = data.tlv.body
        case 0x30:
            scopedPDU = Array(bytes[data.start..<data.end])
        default:
            return nil
        }

        return Parsed(
            message: SNMPv3Message(
                messageID: messageID,
                maxSize: maxSize,
                reportable: flagByte & 0x04 != 0,
                usm: USMParameters(
                    engineID: usmFields[0].tlv.body,
                    engineBoots: integer(usmFields[1].tlv),
                    engineTime: integer(usmFields[2].tlv),
                    userName: String(decoding: usmFields[3].tlv.body, as: UTF8.self),
                    authParameters: usmFields[4].tlv.body,
                    privacyParameters: usmFields[5].tlv.body),
                scopedPDU: scopedPDU,
                securityLevel: level),
            authRange: (usmFields[4].end - usmFields[4].tlv.body.count)..<usmFields[4].end,
            ciphertext: ciphertext)
    }

    /// Splits a scoped PDU into its context and its BER PDU.
    static func decodeScopedPDU(
        _ bytes: [UInt8]
    ) -> (contextEngineID: [UInt8], contextName: String, pdu: [UInt8])? {
        guard let (outer, outerEnd) = SNMPBER.parseTLV(bytes, at: 0), outer.tag == 0x30 else {
            return nil
        }
        let base = outerEnd - outer.body.count
        var index = 0
        var slices: [(tlv: SNMPBER.TLV, start: Int, end: Int)] = []
        while index < outer.body.count, let (tlv, next) = SNMPBER.parseTLV(outer.body, at: index) {
            slices.append((tlv, base + index, base + next))
            index = next
        }
        guard slices.count >= 3, let pdu = slices.last, (0xA0...0xA8).contains(pdu.tlv.tag) else {
            return nil
        }
        return (
            contextEngineID: slices[0].tlv.body,
            contextName: String(decoding: slices[1].tlv.body, as: UTF8.self),
            pdu: Array(bytes[pdu.start..<pdu.end])
        )
    }

    private static func integer(_ tlv: SNMPBER.TLV) -> Int {
        tlv.body.reduce(0) { $0 << 8 | Int($1) }
    }
}

/// A usable security context for one engine: the localized keys plus the engine
/// clock, so a request can be signed and (optionally) encrypted.
struct SNMPv3Security {
    let credentials: SNMPv3Credentials
    let engineID: [UInt8]
    let engineBoots: Int
    /// The authoritative engine time when the engine answered.
    let engineTime: Int
    /// Local time at which `engineTime` was observed.
    let engineDate: Date

    var level: SNMPSecurityLevel { credentials.securityLevel }

    /// The engine's time now: it ticks with our clock between answers.
    var currentEngineTime: Int {
        engineTime + max(0, Int(Date().timeIntervalSince(engineDate)))
    }

    var authKey: [UInt8] {
        USMCrypto.localizedKey(
            USMCrypto.key(for: credentials.authPassword, protocol: credentials.authProtocol),
            engineID: engineID, protocol: credentials.authProtocol)
    }

    /// RFC 3826 §3.1.2.1: the privacy key uses the *authentication* protocol's
    /// hash, so DES and AES follow the auth choice.
    var privacyKey: [UInt8] {
        USMCrypto.localizedKey(
            USMCrypto.key(for: credentials.privacyPassword, protocol: credentials.authProtocol),
            engineID: engineID, protocol: credentials.authProtocol)
    }

    func encoded(_ message: SNMPv3Message) throws -> [UInt8] {
        var wire = message
        wire.securityLevel = level
        wire.usm.engineID = engineID
        wire.usm.engineBoots = engineBoots
        wire.usm.engineTime = currentEngineTime
        wire.usm.userName = credentials.userName
        wire.usm.authParameters = level.authenticates ? [UInt8](repeating: 0, count: 12) : []

        if level.encrypts {
            guard
                let sealed = USMPrivacy.encrypt(
                    protocol: credentials.privacyProtocol, key: privacyKey,
                    engineBoots: engineBoots, engineTime: currentEngineTime, salt: message.salt,
                    scopedPDU: message.scopedPDU)
            else { throw SNMPv3Error.cryptoFailed }
            wire.scopedPDU = sealed.ciphertext
            wire.usm.privacyParameters = sealed.parameters
        } else {
            wire.usm.privacyParameters = []
        }

        let (bytes, authOffset) = wire.berEncoded()
        guard let authOffset else { return bytes }
        var signed = bytes
        let digest = USMCrypto.digest(
            protocol: credentials.authProtocol, key: authKey, message: bytes)
        signed.replaceSubrange(authOffset..<(authOffset + 12), with: digest.prefix(12))
        return signed
    }

    /// Recomputes the HMAC with the received digest zeroed, which is exactly how
    /// the sender produced it.
    func verifies(_ parsed: SNMPv3Message.Parsed, raw: [UInt8]) -> Bool {
        guard level.authenticates else { return true }
        guard parsed.authRange.count == 12, parsed.authRange.upperBound <= raw.count else {
            return false
        }
        let received = Array(raw[parsed.authRange])
        var copy = raw
        copy.replaceSubrange(parsed.authRange, with: [UInt8](repeating: 0, count: 12))
        let expected = USMCrypto.digest(
            protocol: credentials.authProtocol, key: authKey, message: copy)
        return Array(expected.prefix(12)) == received
    }

    /// The scoped PDU of a reply, decrypting it when privacy is in use.
    func plaintext(of parsed: SNMPv3Message.Parsed) -> [UInt8]? {
        guard let ciphertext = parsed.ciphertext else {
            return parsed.message.scopedPDU.isEmpty ? nil : parsed.message.scopedPDU
        }
        return USMPrivacy.decrypt(
            protocol: credentials.privacyProtocol, key: privacyKey,
            engineBoots: parsed.message.usm.engineBoots,
            engineTime: parsed.message.usm.engineTime,
            parameters: parsed.message.usm.privacyParameters, ciphertext: ciphertext)
    }
}
