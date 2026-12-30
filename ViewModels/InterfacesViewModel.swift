import Foundation
import SwiftUI
import LanFiCore

@MainActor
final class InterfacesViewModel: ObservableObject {
    @Published private(set) var report: InterfacesReport = .empty
    @Published private(set) var isScanning = false
    @Published var autoRefresh = true
    @Published var errorMessage: String?

    var hasScanned: Bool { report.generatedAt != .distantPast }

    /// Time only: the header's format string already supplies the word
    /// "updated", and returning "Updated …" here printed it twice.
    var lastUpdatedText: String {
        report.generatedAt.formatted(date: .omitted, time: .standard)
    }

    init() {
        #if DEBUG
            if DemoData.isEnabled {
                let wifi = SystemInterface(
                    bsdName: "en0", displayName: "Wi-Fi", kind: .wifi, isUp: true, isRunning: true,
                    isPrimary: true, macAddress: nil, mtu: 1500, linkSpeedMbps: 866,
                    ipv4: [], ipv6: [], rxBytes: 12_000_000, txBytes: 800_000,
                    rxPackets: 9000, txPackets: 1200, rxErrors: 0, txErrors: 0,
                    ssid: "Loft", bssid: nil, rssi: -46, security: "WPA3",
                    dnsServers: ["192.0.2.1"], router: "192.0.2.1")
                report = InterfacesReport(
                    generatedAt: Date(timeIntervalSince1970: 1_700_000_000),
                    interfaces: [wifi], primaryInterface: wifi.id, dnsServers: wifi.dnsServers, router: wifi.router)
            }
        #endif
    }

    func refresh() async {
        guard !isScanning else { return }
        isScanning = true
        defer { isScanning = false }
        let snapshot = await Task.detached(priority: .utility) {
            SystemInterfaceScanner.scan()
        }.value
        report = snapshot
        errorMessage = snapshot.interfaces.isEmpty ? "No network interfaces reported by the system." : nil
    }

    func copyReport() {
        var lines = [
            "LanFi network interfaces",
            "Generated: \(report.generatedAt.formatted(date: .abbreviated, time: .standard))",
            "Primary: \(report.primaryInterface ?? "-")",
            "Router: \(report.router ?? "-")",
            "DNS: \(report.dnsServers.joined(separator: ", "))",
            "",
        ]
        for interface in report.interfaces {
            lines.append(
                "\(interface.bsdName) [\(interface.kind.title)] \(interface.statusLabel) · "
                    + "IPv4 \(interface.ipv4.map(\.address).joined(separator: ", ")) · "
                    + "IPv6 \(interface.ipv6.map(\.address).joined(separator: ", ")) · "
                    + "RX \(interface.rxLabel) TX \(interface.txLabel)"
            )
        }
        Clipboard.copy(lines: lines)
    }
}
