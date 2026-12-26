import Foundation

/// App-level owner of the Roaming Test walk. The loss probe keeps running
/// when the screen is left, and returning shows the same run and the same
/// Stop control instead of a silently cancelled probe.
@MainActor
final class RoamingTestSession: ObservableObject {
    static let shared = RoamingTestSession()

    /// Nil means "use all history"; a date limits the window to one walk.
    @Published var walkStart: Date?
    let probe: RoamPingProbe

    init(probe: RoamPingProbe? = nil) {
        self.probe = probe ?? RoamPingProbe()
    }

    var isProbing: Bool { probe.isRunning }

    func startWalk(at date: Date = Date()) {
        walkStart = date
    }

    func useAllHistory() {
        walkStart = nil
    }

    func toggleProbe() {
        if probe.isRunning {
            probe.stop()
        } else {
            probe.start()
        }
    }

    func stopProbe() {
        probe.stop()
    }
}
