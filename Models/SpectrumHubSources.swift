import Foundation

/// One row of the Spectrum Hub: a source LanFi can drive and what it needs.
///
/// The model carries no wording and no hardware access, so the hub's states can
/// be checked without a device attached.
enum SpectrumSourceKind: String, CaseIterable, Identifiable {
    case rfExplorer
    case wispy
    case zigbee
    case remoteSensor
    case csvTrace

    var id: String { rawValue }
}

/// Whether a source can produce a sweep right now.
enum SpectrumSourceState: Equatable {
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

struct SpectrumSourceDescriptor: Identifiable, Equatable {
    let kind: SpectrumSourceKind
    let state: SpectrumSourceState

    var id: String { kind.rawValue }

    /// True when the source can be started without plugging anything else in.
    var isReady: Bool {
        switch state {
        case .live(let ports): return !ports.isEmpty
        case .detected: return true
        case .adapter: return true
        case .importOnly: return true
        case .absent: return false
        }
    }
}

enum SpectrumHub {
    static func sources(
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
