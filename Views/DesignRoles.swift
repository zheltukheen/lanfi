import LanFiCore
import SwiftUI

// Colour roles that belong to one model enum. They live here, not beside the
// enum, because the app palette is a view-layer type and the model files are
// also compiled into the test target.

extension ReliabilityGrade {
    var color: Color {
        switch self {
        case .good: return AppPalette.ok
        case .fair: return AppPalette.warning
        case .poor: return AppPalette.danger
        case .insufficient: return .secondary
        }
    }
}

extension MonitorEventKind {
    var color: Color {
        switch self {
        case .connected: return AppPalette.ok
        case .disconnected: return AppPalette.danger
        case .roamed: return AppPalette.info
        case .channelChanged: return AppPalette.warning
        case .securityChanged: return AppPalette.danger
        case .weakSignal: return AppPalette.warning
        case .deauthBurst: return AppPalette.danger
        case .roamingFailure: return AppPalette.warning
        case .gatewayChanged: return AppPalette.danger
        case .dnsMismatch: return AppPalette.warning
        case .vpnDropped: return AppPalette.danger
        case .vpnLeak: return AppPalette.warning
        case .newAccessPoint: return AppPalette.info
        case .connectivityCheck: return AppPalette.warning
        }
    }
}

extension CaptureFinding.Severity {
    var color: Color {
        switch self {
        case .critical: return AppPalette.danger
        case .warning: return AppPalette.warning
        case .info: return .secondary
        }
    }
}

extension DeviceRiskFinding.Severity {
    var color: Color {
        switch self {
        case .high: return AppPalette.danger
        case .medium: return AppPalette.warning
        case .low: return AppPalette.warning
        case .info: return .secondary
        }
    }
}

extension VisibilityAdvice.Kind {
    var color: Color {
        switch self {
        case .preferredScanning: return AppPalette.ok
        case .notPreferredScanning: return AppPalette.warning
        case .dfs: return AppPalette.info
        case .hiddenSSID: return AppPalette.warning
        }
    }
}

extension RoamingVerdict.Kind {
    var color: Color {
        switch self {
        case .sticky: return AppPalette.danger
        case .bandSteering: return AppPalette.info
        case .weak: return AppPalette.warning
        }
    }
}

extension DiagnosticStatus {
    var color: Color {
        switch self {
        case .pass: return AppPalette.ok
        case .warning: return AppPalette.warning
        case .fail: return AppPalette.danger
        default: return AppPalette.muted
        }
    }
}

extension NetworkInsights.Tone {
    var color: Color {
        switch self {
        case .good: return AppPalette.ok
        case .info: return AppPalette.info
        case .warning: return AppPalette.warning
        case .critical: return AppPalette.danger
        }
    }
}
