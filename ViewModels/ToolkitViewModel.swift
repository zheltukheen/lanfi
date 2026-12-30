import LanFiCore
import Foundation
import SwiftUI

@MainActor
final class ToolkitViewModel: ObservableObject {
    var selection: ToolboxTool { history.current.tool }
    var currentSubroute: String? { history.current.subroute }

    @Published private(set) var history = ToolHistory() {
        didSet {
            guard history.current != oldValue.current else { return }
            #if DEBUG
                guard !CommandLine.arguments.contains("--fixture-smoke"), !CommandLine.arguments.contains("--ui-smoke"),
                    !CommandLine.arguments.contains("--demo")
                else {
                    return
                }
            #endif
            UserDefaults.standard.set(Self.encode(history.current), forKey: Self.selectionKey)
        }
    }

    private static let selectionKey = AppSettingsKey.toolkitSelection.rawValue

    let connectionRules = ConnectionRulesModel()
    lazy var gpsRecorder: GPSTripRecorder = {
        #if DEBUG
            if DemoData.isEnabled {
                let directory = FileManager.default.temporaryDirectory
                    .appendingPathComponent("LanFi-Demo-GPS", isDirectory: true)
                return GPSTripRecorder(store: GPSTripStore(url: directory.appendingPathComponent("trips.json")))
            }
        #endif
        return GPSTripRecorder()
    }()
    lazy var gpsLocation = CurrentLocationProvider()
    let ping = PingToolModel()
    let dns = DNSToolModel()
    let dnsPropagation = DNSPropagationToolModel()
    let dnsBenchmark = DNSBenchmarkModel()
    let dnsResolverSwitch = DNSResolverSwitchModel()
    let whois = WhoisToolModel()
    let geoIP = GeoIPToolModel()
    let portScan = PortScanToolModel()
    let traceroute = TracerouteToolModel()
    let mtr = MTRToolModel()
    let visualTraceroute = VisualTracerouteToolModel()
    let ssl = SSLToolModel()
    let subnet = SubnetToolModel()
    let lanScanner = LANScannerToolModel()
    lazy var deviceShelf = DeviceShelfViewModel()
    let iperf3 = Iperf3ToolModel()
    let wifiCalling = WiFiCallingToolModel()
    let speedTest: SpeedTestToolModel = {
        #if DEBUG
            if DemoData.isEnabled { return SpeedTestToolModel(schedulerEnabled: false) }
        #endif
        return SpeedTestToolModel()
    }()
    let httpTraffic = HTTPTrafficToolModel()
    let nat = NATToolModel()
    let networkMonitor = NetworkMonitorModel()

    init() {
        #if DEBUG
            if CommandLine.arguments.contains("--fixture-smoke") || CommandLine.arguments.contains("--demo") { return }
        #endif
        if let raw = UserDefaults.standard.string(forKey: Self.selectionKey) {
            // 5.0.1 removed the duplicate "Wi-Fi Networks" item; it opened the
            // same screen as the analyzer, so old selections map onto it.
            let parts = raw.split(separator: "/", maxSplits: 1).map(String.init)
            let migrated = parts.first == "wifiNetworks" ? ToolboxTool.wifiAnalyzer.rawValue : (parts.first ?? raw)
            if let stored = ToolboxTool(rawValue: migrated), stored.isAvailable {
                history = ToolHistory(stored)
                if parts.count == 2 {
                    history.updateSubroute(parts[1])
                }
            }
        }
    }

    private static func encode(_ visit: ToolVisit) -> String {
        guard let subroute = visit.subroute, !subroute.isEmpty else { return visit.tool.rawValue }
        return "\(visit.tool.rawValue)/\(subroute)"
    }

    func select(_ tool: ToolboxTool, subroute: String? = nil) {
        history.visit(tool, subroute: subroute)
    }

    func setSubroute(_ subroute: String?) {
        let normalized = (subroute?.isEmpty ?? true) ? nil : subroute
        guard normalized != history.current.subroute else { return }
        history.updateSubroute(normalized)
    }

    func goBack() { history.goBack() }
    func goForward() { history.goForward() }
}
