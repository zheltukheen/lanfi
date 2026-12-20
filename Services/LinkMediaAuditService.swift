import Foundation

/// Reads link state, negotiated media and MTU from `ifconfig -a`,
/// `networksetup -listallhardwareports`, `-getMedia`, `-getMTU`,
/// `ifconfig -m` and `route -n get default`. Read-only and root-free.
enum LinkMediaAuditService {
    static func run() async -> LinkMediaReport {
        async let ifconfigText = ShellOutput.run("/sbin/ifconfig", ["-a"])
        async let portsText = ShellOutput.run("/usr/sbin/networksetup", ["-listallhardwareports"])
        async let routeText = ShellOutput.run("/sbin/route", ["-n", "get", "default"])
        let allInterfaces = IfconfigParser.parseAll(await ifconfigText)
        let ports = LinkHardwarePortsParser.parse(await portsText)
        let defaultInterface = DefaultRouteParser.interface(await routeText)

        var snapshots: [LinkPortSnapshot] = []
        for port in ports {
            let iface = allInterfaces.first { $0.name == port.device }
            var mediaCurrent: String?
            var mediaActive: String?
            var activeMTU: Int?
            var configuredMTU: Int?
            var supportedSpeeds: [Int] = []
            if iface?.statusActive == true {
                async let mediaText = ShellOutput.run(
                    "/usr/sbin/networksetup", ["-getMedia", port.device])
                async let mtuText = ShellOutput.run(
                    "/usr/sbin/networksetup", ["-getMTU", port.device])
                async let supportedText = ShellOutput.run(
                    "/sbin/ifconfig", ["-m", port.device])
                let media = MediaParser.parseNetworkSetup(await mediaText)
                mediaCurrent = media.current
                mediaActive = media.active
                let mtu = NetworkSetupMTUParser.parse(await mtuText)
                activeMTU = mtu.active
                configuredMTU = mtu.current
                supportedSpeeds = MediaParser.supportedSpeeds(await supportedText)
            }
            snapshots.append(
                LinkPortSnapshot(
                    portName: port.portName, device: port.device, mtu: iface?.mtu,
                    statusActive: iface?.statusActive, mediaCurrent: mediaCurrent,
                    mediaActive: mediaActive, activeMTU: activeMTU, configuredMTU: configuredMTU,
                    supportedSpeeds: supportedSpeeds))
        }

        var mtuByInterface: [String: Int] = [:]
        for iface in allInterfaces {
            if let mtu = iface.mtu { mtuByInterface[iface.name] = mtu }
        }
        return LinkMediaAnalyzer.report(
            defaultInterface: defaultInterface, ports: snapshots, wanMTUs: mtuByInterface)
    }
}
