import Foundation

/// The main-run-loop timer every background poller in the app uses.
///
/// Ten services each wrote the same eight lines: build a repeating `Timer`, set
/// its tolerance, add it to `RunLoop.main` with `.common`, hop to the actor for
/// `async` work, and guard against starting twice — a guard two of them simply
/// did not have. One type keeps the cadence identical everywhere and makes a
/// poller start and stop in one call.
@MainActor
final class RepeatingTimer {
    private var timer: Timer?

    var isRunning: Bool { timer != nil }

    /// Starts calling `tick` every `interval` seconds. `tolerance` is the
    /// fraction of the interval the system may drift by; `immediately` samples
    /// once before the first interval, which is how the traffic pollers boot.
    /// Starting an already running poller is a no-op, as it was before.
    func start(
        interval: TimeInterval, tolerance: Double = 0.2, immediately: Bool = false,
        tick: @escaping @MainActor () async -> Void
    ) {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: interval, repeats: true) { _ in
            Task { @MainActor in await tick() }
        }
        timer.tolerance = interval * tolerance
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        if immediately {
            Task { @MainActor in await tick() }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    deinit {
        timer?.invalidate()
    }
}
