#if canImport(AppIntents)
    import AppIntents
    import CoreWLAN
    import Foundation
    import LanFiCore
    import UniformTypeIdentifiers

    /// App Intents keep LanFi usable from Shortcuts without a visible window.
    /// They only read the radio, exactly like the app; nothing is uploaded.
    @available(macOS 13.0, *)
    struct LanFiScanSummaryIntent: AppIntent {
        static var title: LocalizedStringResource = "Scan Wi-Fi networks"
        static var description = IntentDescription(
            "Counts nearby Wi-Fi networks and names the strongest one.")
        static var openAppWhenRun: Bool = false

        func perform() async throws -> some IntentResult & ProvidesDialog {
            let networks = try await WiFiScanner().scan()
            guard let strongest = networks.max(by: { $0.signal < $1.signal }) else {
                return .result(dialog: IntentDialog(stringLiteral: "No Wi-Fi networks were found."))
            }
            let message =
                "\(networks.count) networks. Strongest: \(strongest.displaySSID), "
                + "\(strongest.signal) dBm on channel \(strongest.channel)."
            return .result(dialog: IntentDialog(stringLiteral: message))
        }
    }

    @available(macOS 13.0, *)
    struct LanFiConnectedNetworkIntent: AppIntent {
        static var title: LocalizedStringResource = "Tell me the connected network"
        static var description = IntentDescription(
            "Reports the SSID, BSSID, signal and channel of the current Wi-Fi link.")
        static var openAppWhenRun: Bool = false

        func perform() async throws -> some IntentResult & ProvidesDialog {
            guard let interface = CWWiFiClient.shared().interface() else {
                return .result(dialog: IntentDialog(stringLiteral: "No Wi-Fi interface is available."))
            }
            let ssid = interface.ssid() ?? "Hidden network"
            let bssid = interface.bssid() ?? "unknown BSSID"
            let message =
                "\(ssid) (\(bssid)) at \(Int(interface.rssiValue())) dBm on channel "
                + "\(interface.wlanChannel()?.channelNumber ?? 0)."
            return .result(dialog: IntentDialog(stringLiteral: message))
        }
    }

    @available(macOS 13.0, *)
    struct LanFiSpeedTestIntent: AppIntent {
        static var title: LocalizedStringResource = "Run a speed test"
        static var description = IntentDescription(
            "Runs networkQuality and reports download, upload and latency.")
        static var openAppWhenRun: Bool = false

        func perform() async throws -> some IntentResult & ProvidesDialog {
            do {
                let report = try await ThroughputTester.run(timeout: 15)
                return .result(dialog: IntentDialog(stringLiteral: report.summary))
            } catch {
                return .result(
                    dialog: IntentDialog(
                        stringLiteral: "Speed test failed: \(error.localizedDescription)"))
            }
        }
    }

    /// P3.3: a Shortcut can branch on the current connectivity state.
    @available(macOS 13.0, *)
    struct LanFiConnectivityStateIntent: AppIntent {
        static var title: LocalizedStringResource = "Check the internet connection"
        static var description = IntentDescription(
            "Probes the internet and reports online, captive portal or offline.")
        static var openAppWhenRun: Bool = false

        func perform() async throws -> some IntentResult & ProvidesDialog {
            let settings = AppSettingsStore.shared.settings.connectivity
            let probe = ConnectivityHTTPProbe()
            var outcome = await probe.probe(urlString: settings.primaryProbeURL)
            if outcome.didFail {
                outcome = await probe.probe(urlString: settings.fallbackProbeURL)
            }
            let verdict = ConnectivityProbeClassifier.classify(outcome)
            let latency = outcome.latencyMilliseconds.map { " \($0) ms" } ?? ""
            return .result(
                dialog: IntentDialog(stringLiteral: verdict.title + latency))
        }
    }

    /// P1.7: a Shortcut can hand the current scan to Files or another app
    /// without opening LanFi. Columns match the app's default scan export.
    @available(macOS 13.0, *)
    struct LanFiExportScanIntent: AppIntent {
        static var title: LocalizedStringResource = "Export the Wi-Fi scan"
        static var description = IntentDescription(
            "Scans nearby networks and returns a CSV file with SSID, BSSID, band, channel, signal, security and vendor."
        )
        static var openAppWhenRun: Bool = false

        func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> & ProvidesDialog {
            let networks = try await WiFiScanner().scan()
            let header = "ssid,bssid,band,channel,width_mhz,signal_dbm,security,vendor"
            let rows = networks.map { network in
                [
                    network.ssid, network.bssid, network.bandLabel, String(network.channel),
                    String(network.channelWidthMHz), String(network.signal), network.security,
                    network.vendor,
                ].map(Self.csvField).joined(separator: ",")
            }
            let csv = ([header] + rows).joined(separator: "\r\n") + "\r\n"
            let file = IntentFile(
                data: Data(csv.utf8),
                filename: "LanFi-scan-\(Self.dateStamp()).csv",
                type: .commaSeparatedText
            )
            return .result(
                value: file,
                dialog: "Exported \(networks.count) networks as CSV.")
        }

        private static func csvField(_ value: String) -> String {
            "\"\(value.replacingOccurrences(of: "\"", with: "\"\""))\""
        }

        private static func dateStamp() -> String {
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd"
            return formatter.string(from: Date())
        }
    }

    /// A Shortcut can save the baseline that the drift card compares against,
    /// so an unattended job can keep one "before" scan per site.
    @available(macOS 13.0, *)
    struct LanFiSaveSnapshotIntent: AppIntent {
        static var title: LocalizedStringResource = "Save a scan snapshot"
        static var description = IntentDescription(
            "Scans nearby networks and saves them as a named snapshot, the baseline for configuration drift."
        )
        static var openAppWhenRun: Bool = false

        @Parameter(title: "Name", description: "Snapshot name, such as Before the swap.")
        var name: String?

        func perform() async throws -> some IntentResult & ProvidesDialog {
            let networks = try await WiFiScanner().scan()
            let trimmed = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let label = trimmed.isEmpty ? "Shortcut snapshot" : trimmed
            let snapshot = ScanSnapshotBuilder.snapshot(label: label, networks: networks)
            try ScanSnapshotStore().add(snapshot)
            let count = snapshot.networks.count
            return .result(
                dialog: IntentDialog(
                    stringLiteral:
                        "Saved \(count) networks as \"\(label)\" for later drift checks."))
        }
    }

    /// A Shortcut can ask whether the access points changed since the newest
    /// saved snapshot, without opening the app.
    @available(macOS 13.0, *)
    struct LanFiDriftCheckIntent: AppIntent {
        static var title: LocalizedStringResource = "Check configuration drift"
        static var description = IntentDescription(
            "Compares nearby access points with the newest saved snapshot: channel, width, security, band and SSID changes. Signal strength is ignored."
        )
        static var openAppWhenRun: Bool = false

        func perform() async throws -> some IntentResult & ProvidesDialog {
            guard
                let baseline = ScanSnapshotStore().load().max(by: { $0.createdAt < $1.createdAt })
            else {
                return .result(
                    dialog: IntentDialog(
                        stringLiteral:
                            "No saved scan yet. Save a snapshot first, then run this again."))
            }
            let networks = try await WiFiScanner().scan()
            let report = ConfigDriftReport.build(baseline: baseline, current: networks)
            return .result(dialog: IntentDialog(stringLiteral: report.shortcutSummary))
        }
    }

    /// A Shortcut can record a bounded capture. macOS asks for administrator
    /// authorization once per run: BPF has no unprivileged access, and the app
    /// installs no helper and stores no credentials.
    @available(macOS 13.0, *)
    struct LanFiCaptureIntent: AppIntent {
        static var title: LocalizedStringResource = "Capture Wi-Fi traffic"
        static var description = IntentDescription(
            "Runs one bounded tcpdump capture and returns the pcap file. macOS asks for administrator authorization; the recording stays on this Mac."
        )
        static var openAppWhenRun: Bool = false

        @Parameter(title: "Seconds", description: "5 to 600 seconds.", default: 15)
        var seconds: Int

        @Parameter(
            title: "Monitor mode",
            description: "Capture 802.11 frames; needs a monitor-capable adapter.", default: false)
        var monitorMode: Bool

        func perform() async throws -> some IntentResult & ReturnsValue<IntentFile>
            & ProvidesDialog
        {
            guard let interface = CWWiFiClient.shared().interface(),
                let name = interface.interfaceName
            else {
                throw LiveCaptureError.captureFailed("No Wi-Fi interface is available.")
            }
            let options = LiveCaptureOptions(
                interfaceName: name,
                duration: seconds,
                outputURL: LiveCaptureService.shortcutOutputURL(),
                monitorMode: monitorMode)
            let url = try await LiveCaptureService.capture(options)
            let data = try Data(contentsOf: url)
            let size = ByteCountFormatter.string(
                fromByteCount: Int64(data.count), countStyle: .file)
            return .result(
                value: IntentFile(data: data, filename: url.lastPathComponent),
                dialog: IntentDialog(
                    stringLiteral:
                        "Captured \(size) on \(name). The file holds network names and addresses, so keep it private."
                ))
        }
    }

    @available(macOS 13.0, *)
    struct LanFiAppShortcuts: AppShortcutsProvider {
        static var appShortcuts: [AppShortcut] {
            AppShortcut(
                intent: LanFiScanSummaryIntent(),
                phrases: ["Scan Wi-Fi in \(.applicationName)"],
                shortTitle: "Scan Wi-Fi",
                systemImageName: "wifi"
            )
            AppShortcut(
                intent: LanFiConnectedNetworkIntent(),
                phrases: ["What network am I on in \(.applicationName)"],
                shortTitle: "Connected network",
                systemImageName: "wifi.circle"
            )
            AppShortcut(
                intent: LanFiConnectivityStateIntent(),
                phrases: ["Check the internet in \(.applicationName)"],
                shortTitle: "Connectivity",
                systemImageName: "network"
            )
            AppShortcut(
                intent: LanFiSpeedTestIntent(),
                phrases: ["Run a speed test in \(.applicationName)"],
                shortTitle: "Speed test",
                systemImageName: "speedometer"
            )
            AppShortcut(
                intent: LanFiExportScanIntent(),
                phrases: ["Export the Wi-Fi scan in \(.applicationName)"],
                shortTitle: "Export scan",
                systemImageName: "square.and.arrow.up"
            )
            AppShortcut(
                intent: LanFiSaveSnapshotIntent(),
                phrases: ["Save a scan snapshot in \(.applicationName)"],
                shortTitle: "Save snapshot",
                systemImageName: "camera"
            )
            AppShortcut(
                intent: LanFiDriftCheckIntent(),
                phrases: ["Check configuration drift in \(.applicationName)"],
                shortTitle: "Check drift",
                systemImageName: "arrow.triangle.2.circlepath"
            )
            AppShortcut(
                intent: LanFiCaptureIntent(),
                phrases: ["Capture Wi-Fi traffic in \(.applicationName)"],
                shortTitle: "Capture traffic",
                systemImageName: "dot.radiowaves.left.and.right"
            )
        }
    }
#endif
