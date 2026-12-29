import Foundation

struct DiagnosticTool: Identifiable, Hashable {
    let id: String
    let title: String
    let icon: String
    let category: String
    let description: String
    let candidates: [String]
    let arguments: [String]
    let installHint: String?
    /// Homebrew formula that provides this tool, when one exists.
    var brewPackage: String? = nil

    var command: String { candidates.joined(separator: " / ") }
}

/// Specialised system tools that stay outside the Network Toolkit. General
/// network tools (ping, traceroute, DNS, ports, iperf3…) live in the toolkit
/// so there is one home and one parser for each.
enum ToolCatalog {
    static let all: [DiagnosticTool] = [
        DiagnosticTool(
            id: "wdutil", title: "wdutil", icon: "wifi.diagnostic",
            category: String(localized: "Wi-Fi"),
            description: String(
                localized: "Apple Wi-Fi diagnostics: RSSI, noise, rate and channel."),
            candidates: ["/usr/bin/wdutil"], arguments: ["info"],
            installHint: nil
        ),
        DiagnosticTool(
            id: "airport", title: "airport -I", icon: "airplane",
            category: String(localized: "Wi-Fi"),
            description: String(localized: "Legacy Apple80211 information for older macOS."),
            candidates: [
                "/System/Library/PrivateFrameworks/Apple80211.framework/Versions/Current/Resources/airport",
                "/usr/local/bin/airport",
            ],
            arguments: ["-I"],
            installHint: String(
                localized: "Legacy airport utility is unavailable on this macOS; use wdutil.")
        ),
        DiagnosticTool(
            id: "blueutil", title: "blueutil", icon: "antenna.radiowaves.left.and.right",
            category: String(localized: "Wireless"),
            description: String(localized: "Bluetooth radio state and coexistence inspection."),
            candidates: ["/usr/local/bin/blueutil", "/opt/homebrew/bin/blueutil"], arguments: ["-p"],
            installHint: String(localized: "brew install blueutil"), brewPackage: "blueutil"
        ),
        DiagnosticTool(
            id: "captive", title: String(localized: "Captive portal check"), icon: "lock.shield",
            category: String(localized: "Security"),
            description: String(localized: "Detect captive portal/authentication interception."),
            candidates: ["/usr/bin/curl"],
            arguments: [
                "-sS", "-m", "10", "-o", "/dev/null", "-w", "%{http_code} %{url_effective}\\n",
                "http://captive.apple.com/hotspot-detect.html",
            ],
            installHint: nil
        ),
        DiagnosticTool(
            id: "hostapd_cli", title: "hostapd_cli",
            icon: "antenna.radiowaves.left.and.right", category: String(localized: "AP"),
            description: String(
                localized: "Query hostapd on a local/remote AP (run locally or via SSH)."),
            candidates: ["/usr/local/bin/hostapd_cli", "/opt/homebrew/bin/hostapd_cli"],
            arguments: ["all_sta"],
            installHint: String(localized: "hostapd_cli is normally on the AP, not the Mac.")
        ),
        DiagnosticTool(
            id: "iw_ssh", title: String(localized: "iw phy via SSH"),
            icon: "antenna.radiowaves.left.and.right", category: String(localized: "RF"),
            description: String(
                localized: "Read a remote Linux/OpenWrt AP's supported channels and DFS flags."),
            candidates: ["/usr/bin/ssh"], arguments: ["user@openwrt.local", "iw", "phy"],
            installHint: String(localized: "Replace user@host; key-based SSH required.")
        ),
        DiagnosticTool(
            id: "hostapd_ssh", title: String(localized: "hostapd_cli via SSH"),
            icon: "person.3", category: String(localized: "AP"),
            description: String(localized: "Read associated stations from a remote hostapd AP."),
            candidates: ["/usr/bin/ssh"],
            arguments: ["user@openwrt.local", "hostapd_cli", "all_sta"],
            installHint: String(
                localized: "Replace user@host; hostapd_cli must be installed on the AP.")
        ),
        DiagnosticTool(
            id: "custom", title: String(localized: "Custom command"), icon: "terminal",
            category: String(localized: "Advanced"),
            description: String(localized: "Run a local executable with arguments (no shell)."),
            candidates: ["/usr/bin/env"], arguments: ["iw", "phy"],
            installHint: nil
        ),
    ]

    static func tool(id: String) -> DiagnosticTool? { all.first { $0.id == id } }
}

/// The measured result of one console run. Launch failure, exit status,
/// timeout and cancellation stay separate; partial output is kept for a
/// timeout or a cancelled run.
struct ToolRunResult: Equatable, Sendable {
    enum Outcome: Equatable, Sendable {
        case completed(exitCode: Int32)
        case launchFailed(String)
        case timedOut(TimeInterval)
        case cancelled
    }

    let outcome: Outcome
    let stdout: String
    let stderr: String

    var isSuccess: Bool {
        if case .completed(let code) = outcome { return code == 0 }
        return false
    }
}

/// Shared cancellation/timeout state for the background process.
private final class ToolProcessState: @unchecked Sendable {
    private let lock = NSLock()
    private var process: Process?
    private var cancelled = false

    func install(_ process: Process) {
        lock.lock()
        self.process = process
        lock.unlock()
    }

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func requestCancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }
}

enum ToolRunner {
    static func locate(_ candidates: [String]) -> String? {
        candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Runs a tool without a shell. Stdout and stderr are drained concurrently
    /// while the child runs, so a large output cannot fill a pipe and block the
    /// child. A timeout or task cancellation stops the child, and both keep the
    /// partial output that was already read.
    static func run(
        executable: String, arguments: [String], timeout: TimeInterval = 120
    ) async -> ToolRunResult {
        let state = ToolProcessState()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    let process = Process()
                    process.executableURL = URL(fileURLWithPath: executable)
                    process.arguments = arguments
                    let output = Pipe()
                    let errors = Pipe()
                    process.standardOutput = output
                    process.standardError = errors
                    state.install(process)
                    if state.isCancelled {
                        continuation.resume(
                            returning: ToolRunResult(
                                outcome: .cancelled, stdout: "", stderr: ""))
                        return
                    }
                    do {
                        try process.run()
                    } catch {
                        output.fileHandleForWriting.closeFile()
                        errors.fileHandleForWriting.closeFile()
                        continuation.resume(
                            returning: ToolRunResult(
                                outcome: .launchFailed(error.localizedDescription),
                                stdout: "", stderr: ""))
                        return
                    }

                    let lock = NSLock()
                    var stdoutData = Data()
                    var stderrData = Data()
                    let readers = DispatchGroup()
                    readers.enter()
                    DispatchQueue.global(qos: .utility).async {
                        let data = output.fileHandleForReading.readDataToEndOfFile()
                        lock.lock()
                        stdoutData = data
                        lock.unlock()
                        readers.leave()
                    }
                    readers.enter()
                    DispatchQueue.global(qos: .utility).async {
                        let data = errors.fileHandleForReading.readDataToEndOfFile()
                        lock.lock()
                        stderrData = data
                        lock.unlock()
                        readers.leave()
                    }

                    let deadline = Date().addingTimeInterval(max(timeout, 0.01))
                    var timedOut = false
                    while process.isRunning {
                        if state.isCancelled {
                            stop(process)
                            break
                        }
                        if Date() >= deadline {
                            timedOut = true
                            stop(process)
                            break
                        }
                        Thread.sleep(forTimeInterval: 0.05)
                    }
                    if state.isCancelled || timedOut, process.isRunning {
                        stop(process)
                    }
                    readers.wait()
                    lock.lock()
                    let out = String(decoding: stdoutData, as: UTF8.self)
                    let err = String(decoding: stderrData, as: UTF8.self)
                    lock.unlock()

                    let outcome: ToolRunResult.Outcome
                    if state.isCancelled {
                        outcome = .cancelled
                    } else if timedOut {
                        outcome = .timedOut(timeout)
                    } else {
                        outcome = .completed(exitCode: process.terminationStatus)
                    }
                    continuation.resume(
                        returning: ToolRunResult(outcome: outcome, stdout: out, stderr: err))
                }
            }
        } onCancel: {
            state.requestCancel()
        }
    }

    /// SIGTERM first, then SIGKILL after a short grace period.
    private static func stop(_ process: Process) {
        guard process.isRunning else { return }
        process.terminate()
        let grace = Date().addingTimeInterval(1.5)
        while process.isRunning && Date() < grace {
            Thread.sleep(forTimeInterval: 0.05)
        }
        if process.isRunning {
            kill(process.processIdentifier, SIGKILL)
        }
        if process.isRunning {
            process.waitUntilExit()
        }
    }
}
