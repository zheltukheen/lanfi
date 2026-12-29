import Foundation
import LanFiCore
#if DEBUG
    import Foundation

    /// Generated, deterministic neighbourhood for the snapshot harness
    /// (`--demo`). Never compiled into Release and never written to disk:
    /// documentation images must not depend on the reviewer's Wi-Fi. Every
    /// SSID here is an invented site name and every BSSID is rolled from a
    /// seed, so a real network list can never leak into a screenshot.
    enum DemoData {
        /// Fixed by default so screenshots are reproducible; `--demo-seed`
        /// re-rolls the addresses, signals and occupancy.
        static let defaultSeed: UInt64 = 0x4C46_2026

        // MARK: - Wi-Fi

        /// One row of the invented neighbourhood. The generator only jitters
        /// signal, occupancy, addresses and timestamps around these values, so
        /// the table and the channel chart stay believable for any seed.
        private struct AccessPoint {
            let ssid: String
            let band: WiFiBand
            let channel: Int
            let width: Int
            let generation: WiFiStandard
            let security: String
            let vendor: String
            let oui: String
            let signal: Int
            let utilization: Int
            let wps: Bool
        }

        private static let accessPoints: [AccessPoint] = [
            // 2.4 GHz
            AccessPoint(
                ssid: "Harbor-Cafe", band: .band24, channel: 6, width: 20,
                generation: .mode11n, security: "WPA2 Personal", vendor: "TP-Link",
                oui: "50:C7:BF", signal: -47, utilization: 24, wps: true),
            AccessPoint(
                ssid: "Harbor-Cafe-Guest", band: .band24, channel: 1, width: 20,
                generation: .mode11n, security: "Open", vendor: "TP-Link",
                oui: "50:C7:BF", signal: -61, utilization: 38, wps: false),
            AccessPoint(
                ssid: "Loft", band: .band24, channel: 11, width: 20,
                generation: .mode11ax, security: "WPA3 Personal", vendor: "Ubiquiti",
                oui: "74:AC:B9", signal: -50, utilization: 19, wps: false),
            AccessPoint(
                ssid: "Workshop-IoT", band: .band24, channel: 1, width: 20,
                generation: .mode11n, security: "WPA2 Personal", vendor: "Espressif",
                oui: "24:0A:C4", signal: -72, utilization: 12, wps: true),
            AccessPoint(
                ssid: "Printer-LAN", band: .band24, channel: 11, width: 20,
                generation: .mode11n, security: "WPA2 Personal", vendor: "HP",
                oui: "3C:52:82", signal: -76, utilization: 8, wps: true),
            // 5 GHz
            AccessPoint(
                ssid: "Loft", band: .band5, channel: 36, width: 80,
                generation: .mode11ax, security: "WPA3 Personal", vendor: "Ubiquiti",
                oui: "74:AC:B9", signal: -46, utilization: 16, wps: false),
            AccessPoint(
                ssid: "Harbor-Cafe", band: .band5, channel: 44, width: 80,
                generation: .mode11ac, security: "WPA2 Personal", vendor: "TP-Link",
                oui: "50:C7:BF", signal: -58, utilization: 27, wps: false),
            AccessPoint(
                ssid: "Neighbor-5G", band: .band5, channel: 149, width: 80,
                generation: .mode11ax, security: "WPA2 Personal", vendor: "Netgear",
                oui: "A0:40:A0", signal: -66, utilization: 34, wps: false),
            AccessPoint(
                ssid: "Studio-Mesh", band: .band5, channel: 100, width: 80,
                generation: .mode11ax, security: "WPA2 Personal", vendor: "Cisco",
                oui: "00:1B:54", signal: -73, utilization: 52, wps: false),
            AccessPoint(
                ssid: "Rooftop-5G", band: .band5, channel: 116, width: 40,
                generation: .mode11ac, security: "WPA2 Personal", vendor: "MikroTik",
                oui: "74:4D:28", signal: -79, utilization: 21, wps: false),
            AccessPoint(
                ssid: "Guest-WiFi", band: .band5, channel: 44, width: 20,
                generation: .mode11n, security: "Open", vendor: "Huawei",
                oui: "3C:9D:56", signal: -82, utilization: 44, wps: false),
            // 6 GHz
            AccessPoint(
                ssid: "Loft", band: .band6, channel: 37, width: 160,
                generation: .mode11be, security: "WPA3 Personal", vendor: "Ubiquiti",
                oui: "74:AC:B9", signal: -55, utilization: 9, wps: false),
            AccessPoint(
                ssid: "Neighbor-6E", band: .band6, channel: 53, width: 160,
                generation: .mode11ax, security: "WPA3 Personal", vendor: "ASUSTek",
                oui: "2C:56:DC", signal: -75, utilization: 14, wps: false),
            AccessPoint(
                ssid: "Lab-Test", band: .band6, channel: 69, width: 80,
                generation: .mode11ax, security: "WPA3 Enterprise", vendor: "Cisco",
                oui: "00:1B:54", signal: -83, utilization: 6, wps: false),
            AccessPoint(
                ssid: "Workshop-6E", band: .band6, channel: 37, width: 80,
                generation: .mode11ax, security: "WPA3 Personal", vendor: "Espressif",
                oui: "24:0A:C4", signal: -85, utilization: 4, wps: false),
        ]

        static func networks(seed: UInt64 = defaultSeed) -> [NetworkModel] {
            var rng = SplitMix64(seed: seed)
            var usedBSSIDs = Set<String>()
            let now = Date()

            return accessPoints.map { ap in
                let drift = Int.random(in: -2...2, using: &rng)
                let signal = ap.signal + drift
                let noise = -95 - Int.random(in: 0...3, using: &rng)
                let utilization = max(2, ap.utilization + Int.random(in: -3...3, using: &rng))
                let bssid = uniqueBSSID(oui: ap.oui, rng: &rng, used: &usedBSSIDs)

                return network(
                    ssid: ap.ssid, bssid: bssid, band: ap.band, channel: ap.channel,
                    width: ap.width, generation: ap.generation, security: ap.security,
                    signal: signal, noise: noise, utilization: utilization,
                    vendor: ap.vendor, wps: ap.wps,
                    clients: Int.random(in: 0...12, using: &rng),
                    streams: Int.random(in: 2...3, using: &rng),
                    count: Int.random(in: 6...40, using: &rng),
                    firstSeen: now.addingTimeInterval(-Double(Int.random(in: 900...7_200, using: &rng))))
            }
        }

        /// The strongest 5 GHz radio stands in for "the Mac is connected to it".
        static func connectedNetwork(in networks: [NetworkModel]) -> NetworkModel? {
            networks.filter { $0.band == .band5 }.max { $0.signal < $1.signal }
        }

        /// True while the snapshot harness runs. Debug-only services then return
        /// synthetic state instead of reading the reviewer's radio, resolvers or
        /// persisted baseline, so no real network can reach a screenshot.
        static var isEnabled = false

        static let demoRouter = "192.168.1.1"
        static let demoGatewayMAC = "C0:3C:59:6A:23:10"
        static let demoDNS = "1.1.1.1"

        /// The connected link as Internet Check should present it.
        static func interfaceSnapshot() -> LinkSnapshot {
            let connected = connectedNetwork(in: networks())
            return LinkSnapshot(
                interfaceName: "en0",
                ssid: connected?.ssid ?? "Loft",
                bssid: connected?.bssid,
                powerOn: true,
                serviceActive: true,
                rssi: connected?.signal ?? -46,
                noise: connected?.noise,
                snr: connected?.snr,
                transmitRateMbps: 1_200,
                channel: connected?.channel ?? 36,
                band: "5 GHz",
                widthMHz: connected?.channelWidthMHz ?? 80,
                security: connected?.security ?? "WPA3 Personal",
                ipv4Addresses: ["192.168.1.24"],
                ipv6Addresses: ["fe80::1c2b:3cff:fe4d:5e6f"],
                router: demoRouter,
                dnsServers: [demoDNS])
        }

        /// Deterministic Internet Check report: same shape and wording as a real
        /// run, without probing the reviewer's gateway.
        static func diagnosticsReport() -> DiagnosticsReport {
            let snapshot = interfaceSnapshot()
            let gateway = PingResult(
                transmitted: 3, received: 3, packetLossPercent: 0,
                minMilliseconds: 2, averageMilliseconds: 3, maxMilliseconds: 5,
                standardDeviationMilliseconds: 1)
            let dns = DNSResult(
                host: ResolverIntegrity.canaryHost, addresses: ["17.253.15.160"], milliseconds: 2)
            let http = HTTPResult(
                statusCode: 200,
                finalURL: URL(string: "https://captive.apple.com/hotspot-detect.html"),
                bodyPrefix: "Success", milliseconds: 213)
            let latency = PingResult(
                transmitted: 4, received: 4, packetLossPercent: 0,
                minMilliseconds: 238, averageMilliseconds: 245, maxMilliseconds: 252,
                standardDeviationMilliseconds: 5)
            let checks = DiagnosticCheckBuilder.checks(
                snapshot: snapshot, gateway: gateway, dns: dns, http: http, latency: latency,
                elapsedMilliseconds: 245, publicHost: demoDNS)
            let signals = PathSignals(
                rssi: snapshot.rssi, snr: snapshot.snr,
                gatewayMs: gateway.averageMilliseconds,
                upstreamMs: latency.averageMilliseconds,
                lossPercent: latency.packetLossPercent,
                dnsMs: 14, tlsMs: 58, firstByteMs: 132)
            var diagnosis = PathDiagnoser.diagnose(signals)
            diagnosis.signals = signals
            let startedAt = Date()
            return DiagnosticsReport(
                id: UUID().uuidString, startedAt: startedAt,
                finishedAt: startedAt.addingTimeInterval(0.245),
                snapshot: snapshot, checks: checks, pathDiagnosis: diagnosis)
        }

        private static func uniqueBSSID(
            oui: String, rng: inout SplitMix64, used: inout Set<String>
        ) -> String {
            while true {
                let raw = rng.next()
                let suffix = [
                    UInt8(truncatingIfNeeded: raw),
                    UInt8(truncatingIfNeeded: raw >> 16),
                    UInt8(truncatingIfNeeded: raw >> 32),
                ]
                let candidate = oui + ":" + suffix.map { String(format: "%02X", $0) }.joined(separator: ":")
                if used.insert(candidate).inserted { return candidate }
            }
        }

        private static func network(
            ssid: String, bssid: String, band: WiFiBand, channel: Int, width: Int,
            generation: WiFiStandard, security: String, signal: Int, noise: Int,
            utilization: Int, vendor: String, wps: Bool, clients: Int, streams: Int,
            count: Int, firstSeen: Date
        ) -> NetworkModel {
            NetworkModel(
                id: bssid,
                bssid: bssid,
                ssid: ssid,
                band: band,
                channel: channel,
                channelWidthMHz: width,
                generation: generation,
                security: security,
                vendor: vendor,
                apName: nil,
                mode: "Infrastructure",
                signal: signal,
                noise: noise,
                snr: signal - noise,
                basicRates: nil,
                minBasicRate: nil,
                maxBasicRate: nil,
                minRate: nil,
                maxRate: nil,
                centerFrequency: nil,
                channelUtilization: utilization,
                beaconInterval: 100,
                beaconRate: nil,
                beaconAirtime: nil,
                beaconMode: "Infrastructure",
                countryCode: "US",
                fastTransition: true,
                protectionMode: nil,
                stations: nil,
                clients: clients,
                streams: streams,
                type: nil,
                wps: wps ? "Enabled" : "Disabled",
                wpsEnabled: wps,
                pmfRequired: security.hasPrefix("WPA3"),
                ieCount: nil,
                ieTotalLength: nil,
                ratesEstimated: false,
                informationElements: [],
                count: count,
                firstSeen: firstSeen,
                lastSeen: Date()
            )
        }

        // MARK: - Survey

        static func surveyProject() -> SurveyProject {
            let connected = connectedNetwork(in: networks())
            let bssid = connected?.bssid ?? "74:AC:B9:11:20:44"
            let ssid = connected?.ssid ?? "Loft"
            var samples: [SurveySample] = []
            for row in 0..<4 {
                for column in 0..<6 {
                    let x = 0.10 + Double(column) * 0.16
                    let y = 0.14 + Double(row) * 0.24
                    let fade = abs(Double(column) - 1.4) * 7 + abs(Double(row) - 1.2) * 9
                    samples.append(
                        SurveySample(
                            id: UUID(),
                            x: x,
                            y: y,
                            rssi: Int(-44 - fade),
                            ssid: ssid,
                            bssid: bssid,
                            recordedAt: Date(),
                            band: row.isMultiple(of: 2) ? .band24 : .band5
                        ))
                }
            }
            return SurveyProject(
                id: UUID(),
                name: "Demo office",
                imageFileName: nil,
                samples: samples,
                walls: [
                    .new(x1: 0.34, y1: 0.0, x2: 0.34, y2: 0.58),
                    .new(x1: 0.34, y1: 0.58, x2: 1.0, y2: 0.58),
                ],
                obstacles: [
                    .new(points: [
                        SurveyPoint(x: 0.62, y: 0.10), SurveyPoint(x: 0.92, y: 0.10),
                        SurveyPoint(x: 0.92, y: 0.46), SurveyPoint(x: 0.62, y: 0.46),
                    ])
                ],
                accessPoints: [
                    .new(x: 0.24, y: 0.26, band: "5GHz", channel: 36),
                    .new(x: 0.78, y: 0.72, band: "6GHz", channel: 37),
                ],
                floorLevel: 0,
                planWidthMeters: 20,
                planHeightMeters: 12,
                reportTitle: "Demo office survey",
                clientName: "LanFi QA",
                updatedAt: Date()
            )
        }

        // MARK: - Uptime

        static func uptimeSnapshot() -> (targets: [UptimeTarget], checks: [UptimeCheck]) {
            let targets = [
                UptimeTarget(
                    name: "Cloudflare DNS", address: "https://1.1.1.1", kind: .http,
                    intervalMinutes: 5),
                UptimeTarget(
                    name: "GitHub", address: "https://github.com", kind: .http,
                    intervalMinutes: 5),
                UptimeTarget(
                    name: "Office NAS", address: "192.168.1.10:443", kind: .tcp,
                    intervalMinutes: 5),
            ]

            var checks: [UptimeCheck] = []
            let now = Date()
            for (targetIndex, target) in targets.enumerated() {
                for step in 0..<24 {
                    let minutesAgo = Double(24 - step) * 5
                    let failed =
                        targetIndex == 1 && step == 15
                    checks.append(
                        UptimeCheck(
                            targetID: target.id,
                            at: now.addingTimeInterval(-minutesAgo * 60),
                            isUp: !failed,
                            latencyMilliseconds: failed
                                ? nil : 12 + Double((step + targetIndex * 3) % 9) * 3.4,
                            detail: failed ? "HTTP 503" : "HTTP 200"
                        ))
                }
            }
            return (targets, checks)
        }
    }

    /// SplitMix64 keeps the generated neighbourhood reproducible without
    /// depending on the platform's random generator.
    struct SplitMix64: RandomNumberGenerator {
        private var state: UInt64

        init(seed: UInt64) { state = seed }

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }
#endif
