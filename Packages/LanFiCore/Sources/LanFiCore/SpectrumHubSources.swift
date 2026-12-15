import Foundation

/// A Zigbee adapter that answered the Z-Stack handshake.
public struct ZigbeeAdapter: Identifiable, Equatable, Sendable {
    /// Callout device the adapter is reachable on, e.g. `/dev/cu.usbserial-1420`.
    public let path: String
    /// Z-Stack version reported by `SYS_VERSION`, or a dash when it stayed silent.
    public let stackVersion: String
    /// IEEE address reported by `UTIL_GET_DEVICE_INFO`, when the stack answered.
    public let ieeeAddress: String?

    public init(path: String, stackVersion: String, ieeeAddress: String?) {
        self.path = path
        self.stackVersion = stackVersion
        self.ieeeAddress = ieeeAddress
    }

    public var id: String { path }
    public var name: String { (path as NSString).lastPathComponent }
}

/// One row of the Spectrum Hub: a source LanFi can drive and what it needs.
///
/// The model carries no wording and no hardware access, so the hub's states can
/// be checked without a device attached.
public enum SpectrumSourceKind: String, CaseIterable, Identifiable, Sendable {
    case rfExplorer
    case wispy
    case zigbee
    case remoteSensor
    case csvTrace

    public var id: String { rawValue }
}

/// Whether a source can produce a sweep right now.
public enum SpectrumSourceState: Equatable, Sendable {
    /// Serial ports an RF Explorer enumerated as.
    case live(ports: [String])
    /// Wi-Spy devices present in the I/O Registry.
    case detected(names: [String])
    /// A Zigbee adapter that answered the Z-Stack handshake.
    case adapter(ZigbeeAdapter)
    /// A source that only needs a file or a URL, so it is always usable.
    case importOnly
    /// Nothing attached.
    case absent
}

public struct SpectrumSourceDescriptor: Identifiable, Equatable, Sendable {
    public let kind: SpectrumSourceKind
    public let state: SpectrumSourceState

    public init(kind: SpectrumSourceKind, state: SpectrumSourceState) {
        self.kind = kind
        self.state = state
    }

    public var id: String { kind.rawValue }

    /// True when the source can be started without plugging anything else in.
    public var isReady: Bool {
        switch state {
        case .live(let ports): return !ports.isEmpty
        case .detected: return true
        case .adapter: return true
        case .importOnly: return true
        case .absent: return false
        }
    }
}

public enum SpectrumHub {
    public static func sources(
        rfExplorerPorts: [String],
        wispyNames: [String],
        zigbeeAdapters: [ZigbeeAdapter]
    ) -> [SpectrumSourceDescriptor] {
        SpectrumSourceKind.allCases.map { kind in
            switch kind {
            case .rfExplorer:
                return SpectrumSourceDescriptor(
                    kind: kind,
                    state: rfExplorerPorts.isEmpty ? .absent : .live(ports: rfExplorerPorts))
            case .wispy:
                return SpectrumSourceDescriptor(
                    kind: kind,
                    state: wispyNames.isEmpty ? .absent : .detected(names: wispyNames))
            case .zigbee:
                return SpectrumSourceDescriptor(
                    kind: kind, state: zigbeeAdapters.first.map { .adapter($0) } ?? .absent)
            case .remoteSensor, .csvTrace:
                return SpectrumSourceDescriptor(kind: kind, state: .importOnly)
            }
        }
    }
}
