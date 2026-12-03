import Foundation

/// Texas Instruments Z-Stack Monitor and Test (MT) serial protocol.
///
/// A CC2652 or CC2531 running ZNP firmware answers these frames. LanFi uses the
/// handshake to recognise a Zigbee adapter and read the stack version it runs.
/// It does not drive an 802.15.4 sniffer: capturing Zigbee frames needs sniffer
/// firmware the app neither ships nor flashes.
public enum ZNPProtocol: Sendable {
    /// Every MT serial packet starts with this byte.
    public static let startOfFrame: UInt8 = 0xFE
    /// The MT transport allows at most 250 data bytes after the command.
    public static let maximumPayload = 250

    public enum Subsystem: UInt8, CaseIterable, Sendable {
        case sys = 0x01
        case mac = 0x02
        case util = 0x07
    }

    /// The three command types the transport defines.
    public enum FrameType: UInt8, Sendable {
        case request = 0x20
        case indication = 0x40
        case response = 0x60
    }

    public struct Frame: Equatable, Sendable {
        /// Command type bits plus the subsystem, exactly as on the wire.
        public let typeByte: UInt8
        public let command: UInt8
        public let payload: [UInt8]

        public init(typeByte: UInt8, command: UInt8, payload: [UInt8] = []) {
            self.typeByte = typeByte
            self.command = command
            self.payload = payload
        }

        public init(subsystem: Subsystem, type: FrameType, command: UInt8, payload: [UInt8] = []) {
            self.init(
                typeByte: type.rawValue | subsystem.rawValue, command: command, payload: payload)
        }

        public var subsystem: Subsystem? { Subsystem(rawValue: typeByte & 0x1F) }
        public var isResponse: Bool { typeByte & 0xE0 == FrameType.response.rawValue }

        /// SOF, length, command, payload and the trailing XOR check byte.
        public var bytes: [UInt8] {
            let length = min(payload.count, ZNPProtocol.maximumPayload)
            var body: [UInt8] = [UInt8(length), typeByte, command] + payload.prefix(length)
            body.append(ZNPProtocol.checksum(body))
            return [ZNPProtocol.startOfFrame] + body
        }
    }

    /// XOR over the length, command and data bytes, as the transport defines it.
    public static func checksum(_ body: [UInt8]) -> UInt8 {
        body.reduce(0, ^)
    }

    // MARK: - Commands

    public static func ping() -> Frame {
        Frame(subsystem: .sys, type: .request, command: 0x01)
    }

    public static func version() -> Frame {
        Frame(subsystem: .sys, type: .request, command: 0x02)
    }

    public static func deviceInfo() -> Frame {
        Frame(subsystem: .util, type: .request, command: 0x00)
    }

    // MARK: - Decoding

    public enum DecodeResult: Equatable, Sendable {
        case incomplete
        case frame(Frame)
        case invalid
    }

    /// One frame from the front of `bytes`, plus how many bytes it consumed.
    ///
    /// `invalid` reports a byte that cannot start a frame (or a frame whose
    /// check byte fails); the caller drops it and looks for the next SOF.
    public static func decode(_ bytes: [UInt8]) -> (result: DecodeResult, consumed: Int) {
        guard !bytes.isEmpty else { return (.incomplete, 0) }
        guard bytes[0] == startOfFrame else { return (.invalid, 1) }
        guard bytes.count >= 2 else { return (.incomplete, 0) }
        let payloadLength = Int(bytes[1])
        let total = payloadLength + 5
        guard bytes.count >= total else { return (.incomplete, 0) }
        let body = Array(bytes[1..<(total - 1)])
        guard checksum(body) == bytes[total - 1] else { return (.invalid, 1) }
        let payload = Array(bytes[4..<(4 + payloadLength)])
        return (.frame(Frame(typeByte: bytes[2], command: bytes[3], payload: payload)), total)
    }

    /// Reassembles frames from a byte stream that arrives in arbitrary chunks.
    public struct StreamParser: Sendable {
        private var buffer: [UInt8] = []

        public init() {}

        public mutating func append(_ chunk: [UInt8]) -> [Frame] {
            buffer.append(contentsOf: chunk)
            var frames: [Frame] = []
            while true {
                let (result, consumed) = ZNPProtocol.decode(buffer)
                switch result {
                case .incomplete:
                    // A stream that never frames is noise, not a stalled packet.
                    if buffer.count > 4096 { buffer.removeFirst(buffer.count - 512) }
                    return frames
                case .invalid:
                    buffer.removeFirst(max(consumed, 1))
                case .frame(let frame):
                    buffer.removeFirst(consumed)
                    frames.append(frame)
                }
            }
        }
    }

    // MARK: - Responses

    /// The Z-Stack version a `SYS_VERSION` response reports.
    public struct StackVersion: Equatable, Sendable {
        public let transportRevision: UInt8
        public let product: UInt8
        public let major: Int
        public let minor: Int
        public let maintenance: Int

        public var display: String { "\(major).\(minor).\(maintenance)" }
    }

    /// `SYS_VERSION` response: transport revision, product, the version byte
    /// (major in the high nibble) and the maintenance release.
    public static func parseVersion(_ payload: [UInt8]) -> StackVersion? {
        guard payload.count >= 5 else { return nil }
        return StackVersion(
            transportRevision: payload[0],
            product: payload[1],
            major: Int(payload[2] >> 4),
            minor: Int(payload[2] & 0x0F),
            maintenance: Int(payload[4])
        )
    }

    public struct DeviceInfo: Equatable, Sendable {
        public let ieeeAddress: String
        public let shortAddress: UInt16
        public let deviceType: UInt8
        public let deviceState: UInt8
    }

    /// `UTIL_GET_DEVICE_INFO` response: status, IEEE address, short address,
    /// device type, device state and association count.
    public static func parseDeviceInfo(_ payload: [UInt8]) -> DeviceInfo? {
        guard payload.count >= 13, payload[0] == 0 else { return nil }
        let ieee = payload[1...8].map { String(format: "%02X", $0) }.joined(separator: ":")
        let short = UInt16(payload[9]) | (UInt16(payload[10]) << 8)
        return DeviceInfo(
            ieeeAddress: ieee,
            shortAddress: short,
            deviceType: payload[11],
            deviceState: payload[12]
        )
    }
}
