import Foundation
import LanFiCore

struct RouteTableReader {
    func read() async throws -> [NetworkRoute] {
        try await Task.detached(priority: .utility) {
            let executable = "/usr/sbin/netstat"
            guard FileManager.default.isExecutableFile(atPath: executable) else {
                throw RouteTableError.unavailable
            }
            let result = try ChildProcessIO.runCapturingError(executable, ["-rn", "-f", "inet"])
            guard result.status == 0 else {
                throw RouteTableError.failed(result.errorText)
            }
            return RouteTableParser.parse(result.text)
        }.value
    }
}
