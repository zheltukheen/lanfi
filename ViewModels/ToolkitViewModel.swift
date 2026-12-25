import LanFiCore
import Foundation
import SwiftUI

@MainActor
final class ToolkitViewModel: ObservableObject {
    var selection: ToolboxTool { history.current }

    @Published private(set) var history = ToolHistory() {
        didSet {
            guard history.current != oldValue.current else { return }
            #if DEBUG
                guard !CommandLine.arguments.contains("--ui-smoke"), !CommandLine.arguments.contains("--demo") else {
                    return
                }
            #endif
            UserDefaults.standard.set(selection.rawValue, forKey: Self.selectionKey)
        }
    }

    private static let selectionKey = AppSettingsKey.toolkitSelection.rawValue

    let ping = PingToolModel()
    let dns = DNSToolModel()
    let dnsPropagation = DNSPropagationToolModel()
    let whois = WhoisToolModel()
    let geoIP = GeoIPToolModel()
    let portScan = PortScanToolModel()
    let traceroute = TracerouteToolModel()
    let mtr = MTRToolModel()
    let visualTraceroute = VisualTracerouteToolModel()
    let ssl = SSLToolModel()
    let subnet = SubnetToolModel()
    let lanScanner = LANScannerToolModel()
    let iperf3 = Iperf3ToolModel()
    let wifiCalling = WiFiCallingToolModel()
    let speedTest = SpeedTestToolModel()
    let httpTraffic = HTTPTrafficToolModel()
    let nat = NATToolModel()

    init() {
        if let raw = UserDefaults.standard.string(forKey: Self.selectionKey) {
            // 5.0.1 removed the duplicate "Wi-Fi Networks" item; it opened the
            // same screen as the analyzer, so old selections map onto it.
            let migrated = raw == "wifiNetworks" ? ToolboxTool.wifiAnalyzer.rawValue : raw
            if let stored = ToolboxTool(rawValue: migrated), stored.isAvailable {
                history = ToolHistory(stored)
            }
        }
    }

    func select(_ tool: ToolboxTool) {
        history.visit(tool)
    }

    func goBack() { history.goBack() }
    func goForward() { history.goForward() }
}
