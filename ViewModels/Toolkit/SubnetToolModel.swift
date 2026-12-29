import Foundation
import SwiftUI
import LanFiCore

// MARK: - Subnet

@MainActor
final class SubnetToolModel: ObservableObject {
    @Published var input = "192.168.1.0/24" {
        didSet {
            guard input != oldValue else { return }
            result = SubnetCalculator.parse(input)
            errorMessage = nil
        }
    }
    @Published private(set) var result: SubnetInfo?
    @Published var errorMessage: String?

    private let interfaceReportProvider: () -> InterfacesReport

    init(interfaceReportProvider: @escaping () -> InterfacesReport = { SystemInterfaceScanner.scan() }) {
        self.interfaceReportProvider = interfaceReportProvider
    }

    func calculate() {
        if let subnet = SubnetCalculator.parse(input) {
            result = subnet
            errorMessage = nil
        } else {
            result = nil
            errorMessage = String(
                localized: "Enter a valid IPv4 CIDR or address + netmask, for example 192.168.1.10/24.")
        }
    }

    func useCurrentNetwork() {
        let report = interfaceReportProvider()
        guard
            let interface = report.interfaces.first(where: \.isPrimary),
            let ipv4 = interface.ipv4.first,
            let prefix = ipv4.prefixLength
        else {
            result = nil
            errorMessage = String(localized: "Could not determine this Mac's IPv4 network.")
            return
        }
        input = "\(ipv4.address)/\(prefix)"
        calculate()
    }
}
