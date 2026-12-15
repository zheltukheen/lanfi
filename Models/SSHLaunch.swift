import Foundation
import LanFiCore

extension SSHLaunchCommand {
    init(sensor: RemoteSensor) {
        self.init(
            host: sensor.host, user: sensor.username, port: sensor.port,
            identityFile: sensor.identityFile)
    }

    /// A LAN device only offers SSH when the scan actually found port 22 open;
    /// the username is unknown, so `ssh` asks for it.
    init?(device: LANDevice) {
        guard device.openPorts.contains(22) else { return nil }
        self.init(host: device.ip)
    }
}
