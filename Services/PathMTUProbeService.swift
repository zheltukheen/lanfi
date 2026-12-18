import Darwin
import Foundation

/// Runs a small, bounded IPv4 DF probe with /sbin/ping. It stops at the first
/// size that gets a reply, so a normal path needs one packet. It never changes
/// system settings and never asks for administrator rights.
enum PathMTUProbeService {
    static func run(host: String) async -> PathMTUReport {
        await Task.detached(priority: .utility) {
            let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, let address = IPv4Lookup.address(for: trimmed) else {
                return PathMTUAnalyzer.evaluate(
                    environment: PathMTUEnvironment(
                        targetHost: trimmed, targetIPv4: nil, interfaceName: nil, localMTU: nil),
                    probes: [])
            }
            let ip = String(cString: inet_ntoa(address))
            let environment = environment(targetHost: trimmed, ip: ip)
            let plan = PathMTUAnalyzer.probePlan(localMTU: environment.localMTU)
            var probes: [PathMTUProbeResult] = []
            for packetSize in plan {
                let result = probe(packetSize: packetSize, ip: ip)
                probes.append(result)
                if result.kind == .reply || result.kind == .toolFailure { break }
            }
            return PathMTUAnalyzer.evaluate(environment: environment, probes: probes)
        }.value
    }

    private static func environment(targetHost: String, ip: String) -> PathMTUEnvironment {
        var interfaceName: String?
        if let route = try? ChildProcessIO.runCapturingError(
            "/sbin/route", ["-n", "get", ip]), route.status == 0
        {
            for line in route.text.split(whereSeparator: \.isNewline) {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("interface:") {
                    interfaceName = trimmed.replacingOccurrences(of: "interface:", with: "")
                        .trimmingCharacters(in: .whitespaces)
                    break
                }
            }
        }
        var localMTU: Int?
        if let interfaceName, !interfaceName.isEmpty {
            let report = SystemInterfaceScanner.scan()
            localMTU = report.interfaces.first { $0.bsdName == interfaceName }?.mtu
        }
        return PathMTUEnvironment(
            targetHost: targetHost, targetIPv4: ip, interfaceName: interfaceName, localMTU: localMTU)
    }

    private static func probe(packetSize: Int, ip: String) -> PathMTUProbeResult {
        let payload = packetSize - 28
        guard
            let result = try? ChildProcessIO.runCapturingError(
                "/sbin/ping",
                ["-D", "-n", "-c", "1", "-W", "1200", "-t", "3", "-s", String(payload), ip])
        else {
            return PathMTUProbeResult(
                packetSize: packetSize, payloadSize: payload, kind: .toolFailure, routerMTU: nil,
                detail: String(localized: "could not run /sbin/ping"))
        }
        let text = result.text + "\n" + result.errorText
        let lower = text.lowercased()
        if lower.contains("frag needed") || lower.contains("fragmentation needed") {
            let mtu = firstNumber(after: "mtu", in: text)
            return PathMTUProbeResult(
                packetSize: packetSize, payloadSize: payload, kind: .fragmentationNeeded,
                routerMTU: mtu, detail: nil)
        }
        if lower.contains("message too long") {
            return PathMTUProbeResult(
                packetSize: packetSize, payloadSize: payload, kind: .messageTooLong, routerMTU: nil,
                detail: nil)
        }
        let received = receivedPackets(in: text)
        if (received ?? 0) > 0 || lower.contains("bytes from") {
            return PathMTUProbeResult(
                packetSize: packetSize, payloadSize: payload, kind: .reply, routerMTU: nil,
                detail: nil)
        }
        if result.status == 0 || result.status == 2 {
            return PathMTUProbeResult(
                packetSize: packetSize, payloadSize: payload, kind: .noReply, routerMTU: nil,
                detail: nil)
        }
        return PathMTUProbeResult(
            packetSize: packetSize, payloadSize: payload, kind: .toolFailure, routerMTU: nil,
            detail: result.errorText.isEmpty ? nil : result.errorText)
    }

    private static func firstNumber(after marker: String, in text: String) -> Int? {
        guard let range = text.range(of: marker, options: .caseInsensitive) else { return nil }
        let rest = text[range.upperBound...]
        var digits = ""
        for character in rest {
            if character.isNumber {
                digits.append(character)
            } else if !digits.isEmpty {
                break
            }
        }
        return digits.isEmpty ? nil : Int(digits)
    }

    private static func receivedPackets(in text: String) -> Int? {
        guard let range = text.range(of: "packets received", options: .caseInsensitive) else {
            return nil
        }
        let prefix = text[..<range.lowerBound]
        var digits = ""
        for character in prefix.reversed() {
            if character.isNumber {
                digits.insert(character, at: digits.startIndex)
            } else if !digits.isEmpty {
                break
            }
        }
        return digits.isEmpty ? nil : Int(digits)
    }
}
