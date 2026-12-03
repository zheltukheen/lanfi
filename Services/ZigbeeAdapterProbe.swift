import Foundation
import LanFiCore

/// A Zigbee adapter that answered the Z-Stack handshake.
struct ZigbeeAdapter: Identifiable, Equatable {
    /// Callout device the adapter is reachable on, e.g. `/dev/cu.usbserial-1420`.
    let path: String
    /// Z-Stack version reported by `SYS_VERSION`, or a dash when it stayed silent.
    let stackVersion: String
    /// IEEE address reported by `UTIL_GET_DEVICE_INFO`, when the stack answered.
    let ieeeAddress: String?

    var id: String { path }
    var name: String { (path as NSString).lastPathComponent }
}

/// Finds 802.15.4 USB adapters on the local serial ports and names them.
///
/// The probe is read-only: `SYS_PING`, `SYS_VERSION` and `UTIL_GET_DEVICE_INFO`
/// only report what the firmware is, so no network is touched and no data is
/// captured. Frame capture would need sniffer firmware, which LanFi does not
/// flash; the hub says so instead of pretending to see Zigbee traffic.
enum ZigbeeAdapterProbe {
    /// ZNP UART configuration: 115200 8N1, the value TI documents.
    static let baudRate: speed_t = 115_200

    /// Serial ports that can carry ZNP traffic: the CP210x, CH34x, FTDI and
    /// CDC callout devices a CC2652 or CC2531 board enumerates as.
    static func serialPorts() -> [String] {
        let prefixes = ["cu.usbserial", "cu.SLAB_USBtoUART", "cu.wchusbserial", "cu.usbmodem"]
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: "/dev") else {
            return []
        }
        return
            names
            .filter { name in prefixes.contains { name.hasPrefix($0) } }
            .sorted()
            .map { "/dev/\($0)" }
    }

    /// Probes every candidate port; only ports that answer become adapters.
    static func probe(_ paths: [String] = serialPorts()) -> [ZigbeeAdapter] {
        paths.compactMap { probe(path: $0) }
    }

    /// One handshake against one port. Returns nil when nothing answers, so a
    /// port belonging to another device (an RF Explorer, a modem) stays out.
    static func probe(path: String, timeout: TimeInterval = 1.5) -> ZigbeeAdapter? {
        let connection = SerialPortConnection()
        defer { connection.close() }
        do {
            try connection.open(path: path, baudRate: baudRate)
        } catch {
            return nil
        }

        let lock = NSLock()
        var buffer: [UInt8] = []
        var parser = ZNPProtocol.StreamParser()
        var pending: [ZNPProtocol.Frame] = []

        connection.startReading { chunk in
            lock.lock()
            buffer.append(contentsOf: chunk)
            lock.unlock()
        }

        func nextFrame(within interval: TimeInterval) -> ZNPProtocol.Frame? {
            if !pending.isEmpty { return pending.removeFirst() }
            let deadline = Date().addingTimeInterval(interval)
            while Date() < deadline {
                lock.lock()
                let chunk = buffer
                buffer.removeAll()
                lock.unlock()
                if !chunk.isEmpty {
                    let frames = parser.append(chunk)
                    if !frames.isEmpty {
                        pending.append(contentsOf: frames.dropFirst())
                        return frames[0]
                    }
                }
                Thread.sleep(forTimeInterval: 0.02)
            }
            return nil
        }

        func exchange(_ request: ZNPProtocol.Frame, deadline: TimeInterval) -> ZNPProtocol.Frame? {
            connection.write(Data(request.bytes))
            let end = Date().addingTimeInterval(deadline)
            while Date() < end {
                guard let frame = nextFrame(within: max(end.timeIntervalSinceNow, 0.02)) else {
                    return nil
                }
                if frame.isResponse, frame.command == request.command,
                    frame.subsystem == request.subsystem
                {
                    return frame
                }
            }
            return nil
        }

        guard exchange(ZNPProtocol.ping(), deadline: timeout) != nil else {
            pending.removeAll()
            return nil
        }
        let version = exchange(ZNPProtocol.version(), deadline: 1).flatMap {
            ZNPProtocol.parseVersion($0.payload)
        }
        let info = exchange(ZNPProtocol.deviceInfo(), deadline: 1).flatMap {
            ZNPProtocol.parseDeviceInfo($0.payload)
        }
        return ZigbeeAdapter(
            path: path,
            stackVersion: version?.display ?? "—",
            ieeeAddress: info?.ieeeAddress
        )
    }
}
