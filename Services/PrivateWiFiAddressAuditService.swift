import Foundation

/// Compares the Wi-Fi address in use (`ifconfig`) with the hardware address
/// (`networksetup -getmacaddress <device>`). Read-only and root-free.
enum PrivateWiFiAddressAuditService {
    static func run() async -> PrivateWiFiReport {
        let portsText = await ShellOutput.run("/usr/sbin/networksetup", ["-listallhardwareports"])
        let ports = HardwarePortsParser.parse(portsText)
        guard let wifi = ports.first(where: \.isWiFi) else {
            return PrivateWiFiAnalyzer.report(port: nil, inUseMAC: nil, hardwareMAC: nil)
        }
        async let ifconfigText = ShellOutput.run("/sbin/ifconfig", [wifi.device])
        async let macText = ShellOutput.run(
            "/usr/sbin/networksetup", ["-getmacaddress", wifi.device])
        let ifconfig = await ifconfigText
        let snapshots = IfconfigParser.parseAll("\(wifi.device): \(ifconfig)")
        let inUse =
            snapshots.first?.ether
            ?? IfconfigParser.firstCapture(in: ifconfig, pattern: #"ether\s+([0-9a-fA-F:]{17})"#)
        let hardware = AddressInspector.normalizedMAC(await macText)
        return PrivateWiFiAnalyzer.report(port: wifi, inUseMAC: inUse, hardwareMAC: hardware)
    }
}
