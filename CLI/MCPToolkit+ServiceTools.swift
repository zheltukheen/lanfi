import Foundation
import LanFiCore

extension MCPToolkit {
    static func iperf3(_ arguments: [String: Any]) async -> MCPToolOutcome {
        do {
            let host = try hostArgument(arguments)
            let port = UInt16(clamping: max(1, min(int(arguments, "port") ?? 5201, 65_535)))
            let duration = max(1, min(int(arguments, "duration") ?? 5, 120))
            let direction =
                Iperf3Direction(rawValue: (string(arguments, "direction") ?? "upload").lowercased())
                ?? .upload
            let report = try await Iperf3Runner().run(
                host: host, port: port, durationSeconds: duration, direction: direction)
            return .json([
                "host": report.host,
                "port": Int(report.port),
                "direction": report.direction.rawValue,
                "headlineMbps": report.headlineMegabitsPerSecond as Any,
                "sentMbps": report.sentMegabitsPerSecond as Any,
                "receivedMbps": report.receivedMegabitsPerSecond as Any,
                "intervals": report.intervals.map {
                    [
                        "start": $0.start,
                        "end": $0.end,
                        "mbps": $0.megabitsPerSecond,
                    ] as [String: Any]
                },
            ])
        } catch {
            return .error(error.localizedDescription)
        }
    }

    static func speedTest(_ arguments: [String: Any]) async -> MCPToolOutcome {
        do {
            let timeout = max(5, min(int(arguments, "timeout") ?? 20, 60))
            let report = try await ThroughputTester.run(timeout: timeout)
            return .json([
                "downloadMbps": report.downloadMbps as Any,
                "uploadMbps": report.uploadMbps as Any,
                "latencyMs": report.latencyMilliseconds as Any,
                "responsiveness": report.responsiveness as Any,
                "grade": report.bufferbloatGrade as Any,
                "testedAt": ISOTime.string(from: report.testedAt),
            ])
        } catch {
            return .error(error.localizedDescription)
        }
    }

    static func captivePortal() async -> MCPToolOutcome {
        let diagnosis = await CaptivePortalDoctor().diagnose(
            dnsServers: DiagnosticsSystem.snapshot().dnsServers)
        return .json(captivePortalPayload(diagnosis))
    }

    static func captivePortalPayload(_ diagnosis: CaptivePortalDiagnosis) -> [String: Any] {
        let outcome: String
        switch diagnosis.outcome {
        case .portal: outcome = "portal"
        case .notCaptive: outcome = "notCaptive"
        case .unreachable: outcome = "unreachable"
        }
        return [
            "outcome": outcome,
            "summary": diagnosis.summary,
            "portalURL": diagnosis.portalURL ?? NSNull(),
            "portalHost": diagnosis.portalHost ?? NSNull(),
            "pageTitle": diagnosis.pageTitle ?? NSNull(),
            "canOpenPortal": diagnosis.canOpenPortal,
            "hops": diagnosis.hops.map {
                ["url": $0.url, "statusCode": $0.statusCode] as [String: Any]
            },
            "findings": diagnosis.findings.map {
                ["kind": $0.kind.rawValue, "text": $0.text] as [String: Any]
            },
        ]
    }

    static func tlsInterception() async -> MCPToolOutcome {
        let report = await TLSInterceptionAuditor().run()
        return .json(tlsInterceptionPayload(report))
    }

    static func tlsInterceptionPayload(_ report: TLSInterceptionReport) -> [String: Any] {
        let verdict: String
        switch report.verdict {
        case .intercepted: verdict = "intercepted"
        case .notDetected: verdict = "notDetected"
        case .unknown: verdict = "unknown"
        }
        return [
            "verdict": verdict,
            "summary": report.summary,
            "checkedAt": ISOTime.string(from: report.checkedAt),
            "proxyConfigured": report.proxy.isConfigured,
            "proxy": report.proxy.isConfigured ? report.proxy.summary : NSNull(),
            "probes": report.probes.map { probe -> [String: Any] in
                [
                    "host": probe.host,
                    "rootSubject": probe.rootSubject ?? NSNull(),
                    "trustedBySystem": probe.trustedBySystem,
                    "validWithSystemRootsOnly": probe.validWithSystemRootsOnly,
                    "intercepted": probe.wasIntercepted,
                    "error": probe.error ?? NSNull(),
                ]
            },
        ]
    }

    static func dhcpDNS() -> MCPToolOutcome {
        .json(dhcpDNSPayload(DHCPDNSLedgerReader.read()))
    }

    static func dhcpDNSPayload(_ ledger: DHCPDNSLedger) -> [String: Any] {
        [
            "generatedAt": ISOTime.string(from: ledger.generatedAt),
            "primaryServiceID": ledger.primaryServiceID ?? NSNull(),
            "defaultDNSServers": ledger.defaultDNSServers,
            "defaultSearchDomains": ledger.defaultSearchDomains,
            "leases": ledger.leases.map { lease -> [String: Any] in
                [
                    "serviceID": lease.serviceID,
                    "serviceName": lease.serviceName ?? NSNull(),
                    "interfaceName": lease.interfaceName ?? NSNull(),
                    "primaryIPv4": lease.isPrimaryIPv4,
                    "leaseStart": lease.leaseStart.map { ISOTime.string(from: $0) } ?? NSNull(),
                    "leaseExpiry": lease.leaseExpiry.map { ISOTime.string(from: $0) } ?? NSNull(),
                    "leaseSeconds": lease.leaseSeconds as Any,
                    "serverID": lease.serverID ?? NSNull(),
                    "offeredDNSServers": lease.offeredDNSServers,
                    "offeredDomainName": lease.offeredDomainName ?? NSNull(),
                    "offeredSearchDomains": lease.offeredSearchDomains,
                    "stateDNSServers": lease.stateDNSServers,
                    "manualDNSServers": lease.manualDNSServers,
                    "stateSearchDomains": lease.stateSearchDomains,
                    "supplementalMatchDomains": lease.supplementalMatchDomains,
                    "supplementalDNSServers": lease.supplementalDNSServers,
                ]
            },
            "findings": DHCPDNSLedgerAnalyzer.findings(for: ledger).map {
                [
                    "kind": $0.kind.rawValue,
                    "serviceID": $0.serviceID ?? NSNull(),
                    "text": $0.text,
                ] as [String: Any]
            },
        ]
    }

    static func ipv6Reality() async -> MCPToolOutcome {
        let report = await IPv6RealityReader.read()
        return .json(ipv6RealityPayload(report))
    }

    static func ipv6RealityPayload(_ report: IPv6RealityReport) -> [String: Any] {
        [
            "routeTableReadable": report.routeTableReadable,
            "interfacesReadable": report.interfacesReadable,
            "globalAddressCount": report.globalAddressCount,
            "defaultRoutes": report.defaultRoutes.map {
                ["gateway": $0.gateway, "interface": $0.interface] as [String: Any]
            },
            "dnsServers": report.dnsServers,
            "interfaces": report.interfaces.map { snapshot -> [String: Any] in
                [
                    "interface": snapshot.interface,
                    "publishedRouter": snapshot.publishedRouter ?? NSNull(),
                    "addresses": snapshot.addresses.map { item -> [String: Any] in
                        [
                            "address": item.address,
                            "prefixLength": item.prefixLength as Any,
                            "global": item.isGlobal,
                            "deprecated": item.isDeprecated,
                            "temporary": item.isTemporary,
                            "slaac": item.isSLAAC,
                            "dhcpv6": item.isDHCPv6,
                            "tentative": item.isTentative,
                            "duplicated": item.isDuplicated,
                        ]
                    },
                ]
            },
            "findings": report.findings.map {
                ["kind": $0.kind.rawValue, "text": $0.text] as [String: Any]
            },
        ]
    }

    static func proxyAudit() async -> MCPToolOutcome {
        let report = await ProxyAuditService.run()
        return .json(proxyAuditPayload(report))
    }

    static func proxyAuditPayload(_ report: ProxyAuditReport) -> [String: Any] {
        var payload: [String: Any] = [
            "generatedAt": ISOTime.string(from: report.generatedAt),
            "settings": proxySettingsPayload(report.settings),
            "scopedInterfaces": report.scoped.keys.sorted(),
            "supplemental": report.supplemental.map { item -> [String: Any] in
                [
                    "domains": item.domains,
                    "summary": item.settings.summary,
                ]
            },
            "servicesCount": report.servicesCount,
            "findings": report.findings.map {
                ["kind": $0.kind.rawValue, "text": $0.text] as [String: Any]
            },
            "caveat": report.caveat,
        ]
        if let probe = report.pacProbe {
            payload["pacProbe"] =
                [
                    "url": probe.url,
                    "statusCode": probe.statusCode.map { $0 as Any } ?? NSNull(),
                    "contentType": probe.contentType ?? NSNull(),
                    "bytes": probe.byteCount.map { $0 as Any } ?? NSNull(),
                    "truncated": probe.truncated,
                    "containsFindProxyForURL": probe.containsFindProxyForURL.map { $0 as Any }
                        ?? NSNull(),
                    "error": probe.error ?? NSNull(),
                ] as [String: Any]
        } else {
            payload["pacProbe"] = NSNull()
        }
        return payload
    }

    private static func proxySettingsPayload(_ settings: ProxySettings) -> [String: Any] {
        func endpoint(_ endpoint: ProxyEndpoint?) -> Any {
            guard let endpoint else { return NSNull() }
            return ["host": endpoint.host, "port": endpoint.port.map { $0 as Any } ?? NSNull()]
        }
        return [
            "http": endpoint(settings.http),
            "https": endpoint(settings.https),
            "socks": endpoint(settings.socks),
            "pacEnabled": settings.pacEnabled,
            "pacURL": settings.pacURL ?? NSNull(),
            "pacInline": settings.pacInline,
            "autoDiscovery": settings.autoDiscovery,
            "exceptions": settings.exceptions,
            "excludeSimpleHostnames": settings.excludeSimpleHostnames,
            "fallbackAllowed": settings.fallbackAllowed,
            "summary": settings.summary,
        ]
    }

    static func routerServices() async -> MCPToolOutcome {
        let report = await RouterServicesProbe.run()
        return .json(routerServicesPayload(report))
    }

    static func routerServicesPayload(_ report: RouterServicesReport) -> [String: Any] {
        var payload: [String: Any] = [
            "generatedAt": ISOTime.string(from: report.generatedAt),
            "interfaceNames": report.interfaceNames,
            "gateway": report.gateway ?? NSNull(),
            "natPMP": [
                "gateway": report.natPMP.gateway,
                "responded": report.natPMP.responded,
                "externalIPv4": report.natPMP.externalIPv4 ?? NSNull(),
                "resultCode": report.natPMP.resultCode.map { $0 as Any } ?? NSNull(),
                "error": report.natPMP.error ?? NSNull(),
            ] as [String: Any],
            "pcp": [
                "gateway": report.pcp.gateway,
                "responded": report.pcp.responded,
                "epoch": report.pcp.epoch.map { $0 as Any } ?? NSNull(),
                "resultCode": report.pcp.resultCode.map { $0 as Any } ?? NSNull(),
                "error": report.pcp.error ?? NSNull(),
            ] as [String: Any],
            "findings": report.findings.map {
                ["kind": $0.kind.rawValue, "text": $0.text] as [String: Any]
            },
            "caveat": report.caveat,
        ]
        if let igd = report.igd {
            payload["upnpIGD"] =
                [
                    "sourceIP": igd.sourceIP,
                    "location": igd.location,
                    "friendlyName": igd.friendlyName ?? NSNull(),
                    "manufacturer": igd.manufacturer ?? NSNull(),
                    "modelName": igd.modelName ?? NSNull(),
                    "modelNumber": igd.modelNumber ?? NSNull(),
                    "serviceType": igd.serviceType ?? NSNull(),
                    "externalIPAddress": igd.externalIPAddress ?? NSNull(),
                    "mappingErrorCode": igd.mappingErrorCode.map { $0 as Any } ?? NSNull(),
                    "mappingEnumerationComplete": igd.mappingEnumerationComplete,
                    "portMappings": igd.portMappings.map { mapping -> [String: Any] in
                        [
                            "externalPort": mapping.externalPort.map { $0 as Any } ?? NSNull(),
                            "protocol": mapping.protocolName ?? NSNull(),
                            "internalPort": mapping.internalPort.map { $0 as Any } ?? NSNull(),
                            "internalClient": mapping.internalClient ?? NSNull(),
                            "enabled": mapping.enabled.map { $0 as Any } ?? NSNull(),
                            "description": mapping.description ?? NSNull(),
                            "leaseDuration": mapping.leaseDuration.map { $0 as Any } ?? NSNull(),
                        ]
                    },
                ] as [String: Any]
        } else {
            payload["upnpIGD"] = NSNull()
        }
        return payload
    }

    static func bonjourServices(_ arguments: [String: Any]) async -> MCPToolOutcome {
        let timeout = max(1, min(double(arguments, "timeout") ?? 2.5, 5))
        let report = await BonjourServiceAuditService.run(timeout: timeout)
        return .json(bonjourServicesPayload(report))
    }

    static func bonjourServicesPayload(_ report: BonjourServiceAuditReport) -> [String: Any] {
        let status: String
        if report.findings.contains(where: { $0.kind == .permissionDenied }) {
            status = "permission_denied"
        } else if report.findings.contains(where: { $0.kind == .unavailable }) {
            status = "unavailable"
        } else if report.services.isEmpty {
            status = "empty_window"
        } else {
            status = "observed"
        }
        return [
            "status": status,
            "generatedAt": ISOTime.string(from: report.generatedAt),
            "durationSeconds": report.duration,
            "typesObserved": report.typesObserved,
            "services": report.services.map { service -> [String: Any] in
                [
                    "name": service.name,
                    "type": service.type,
                    "domain": service.domain ?? NSNull(),
                    "interfaces": service.interfaces,
                    "txt": redactedTXT(service.txt),
                ]
            },
            "findings": report.findings.map {
                ["kind": $0.kind.rawValue, "text": $0.text] as [String: Any]
            },
            "caveat": report.caveat,
        ]
    }

    private static func redactedTXT(_ txt: [String: String]) -> [String: String] {
        let sensitive = ["token", "secret", "pass", "key", "auth", "serial"]
        var result: [String: String] = [:]
        for (key, value) in txt {
            let lower = key.lowercased()
            if sensitive.contains(where: { lower.contains($0) }) {
                result[key] = "<redacted>"
            } else {
                result[key] = String(value.prefix(256))
            }
        }
        return result
    }

    static func tcpipStack(_ arguments: [String: Any]) async -> MCPToolOutcome {
        let interval = max(1, min(int(arguments, "interval") ?? 5, 15))
        let report = await TCPIPStackAuditService.run(interval: TimeInterval(interval))
        return .json(tcpipStackPayload(report))
    }

    static func tcpipStackPayload(_ report: TCPIPStackAuditReport) -> [String: Any] {
        let delta = report.delta
        return [
            "baselineAt": ISOTime.string(from: report.baselineAt),
            "currentAt": ISOTime.string(from: report.currentAt),
            "durationSeconds": report.duration,
            "interface": report.interfaceName ?? NSNull(),
            "measured": [
                "ipv4": report.ipMeasured,
                "ipv6": report.ip6Measured,
                "udp": report.udpMeasured,
                "icmp6": report.icmp6Measured,
                "tcp": false,
            ],
            "delta": [
                "ipReceived": delta.ipReceived,
                "ipSent": delta.ipSent,
                "ipBadHeaderChecksums": delta.ipBadHeaderChecksums,
                "ipOutputDrops": delta.ipOutputDrops,
                "ipNoRoute": delta.ipNoRoute,
                "ip6Received": delta.ip6Received,
                "ip6Sent": delta.ip6Sent,
                "ip6BadHeaderChecksums": delta.ip6BadHeaderChecksums,
                "udpReceived": delta.udpReceived,
                "udpSent": delta.udpSent,
                "udpBadChecksum": delta.udpBadChecksum,
                "udpNoSocket": delta.udpNoSocket,
                "udpFullBuffer": delta.udpFullBuffer,
                "icmp6BadChecksum": delta.icmp6BadChecksum,
                "icmp6RateLimited": delta.icmp6RateLimited,
                "interfaceInputErrors": delta.interfaceInputErrors,
                "interfaceOutputErrors": delta.interfaceOutputErrors,
                "interfaceCollisions": delta.interfaceCollisions,
                "interfaceDrops": delta.interfaceDrops,
                "mbufDenied": delta.mbufDenied,
                "mbufInUse": delta.mbufInUse.map { $0 as Any } ?? NSNull(),
                "counterResets": delta.counterResets,
            ] as [String: Any],
            "findings": report.findings.map {
                ["kind": $0.kind.rawValue, "text": $0.text] as [String: Any]
            },
            "caveat": report.caveat,
        ]
    }

    static func neighbors() async -> MCPToolOutcome {
        let report = await NeighborTableAuditService.run()
        return .json(neighborsPayload(report))
    }

    static func neighborsPayload(_ report: NeighborTableAuditReport) -> [String: Any] {
        func entryPayload(_ entry: NeighborEntry) -> [String: Any] {
            [
                "family": entry.family.rawValue,
                "ip": entry.ip,
                "mac": entry.mac ?? NSNull(),
                "interface": entry.interface ?? NSNull(),
                "state": entry.state ?? NSNull(),
                "incomplete": entry.isIncomplete,
                "permanent": entry.isPermanent,
                "locallyAdministered": entry.isLocallyAdministered,
                "malformed": entry.isMalformed,
            ]
        }
        return [
            "generatedAt": ISOTime.string(from: report.generatedAt),
            "ipv4": report.ipv4.map(entryPayload),
            "ipv6": report.ipv6.map(entryPayload),
            "incompleteCount": report.incompleteCount,
            "findings": report.findings.map {
                ["kind": $0.kind.rawValue, "text": $0.text] as [String: Any]
            },
            "caveat": report.caveat,
        ]
    }

    static func dhcpPolicy(_ arguments: [String: Any]) async -> MCPToolOutcome {
        let interface = string(arguments, "interface") ?? "en0"
        let report = await DHCPConfigurationAuditService.run(interface: interface)
        return .json(dhcpPolicyPayload(report))
    }

    static func dhcpPolicyPayload(_ report: DHCPConfigurationAuditReport) -> [String: Any] {
        var payload: [String: Any] = [
            "generatedAt": ISOTime.string(from: report.generatedAt),
            "interface": report.interface,
            "findings": report.findings.map {
                ["kind": $0.kind.rawValue, "text": $0.text] as [String: Any]
            },
            "caveat": report.caveat,
        ]
        if let snapshot = report.snapshot {
            payload["lease"] =
                [
                    "assignedIPv4": snapshot.assignedIPv4 ?? NSNull(),
                    "subnetMask": snapshot.subnetMask ?? NSNull(),
                    "routers": snapshot.routers,
                    "dnsServers": snapshot.dnsServers,
                    "serverIdentifier": snapshot.serverIdentifier ?? NSNull(),
                    "leaseSeconds": snapshot.leaseSeconds.map { Int($0) } ?? NSNull(),
                    "infiniteLease": snapshot.isInfiniteLease,
                    "domainName": snapshot.domainName ?? NSNull(),
                    "domainSearch": snapshot.domainSearch,
                    "hasClasslessStaticRoutes": snapshot.hasClasslessStaticRoutes,
                ] as [String: Any]
        } else {
            payload["lease"] = NSNull()
        }
        return payload
    }

    static func uptime() -> MCPToolOutcome {
        let snapshot = UptimeStore().load()
        let checksByTarget = Dictionary(grouping: snapshot.checks, by: \.targetID)
        return .json([
            "targets": snapshot.targets.map { target in
                let checks = checksByTarget[target.id] ?? []
                let up = checks.filter(\.isUp).count
                return [
                    "name": target.name,
                    "address": target.address,
                    "kind": target.kind.rawValue,
                    "enabled": target.enabled,
                    "intervalMinutes": target.intervalMinutes,
                    "checks": checks.count,
                    "upPercent": checks.isEmpty
                        ? NSNull() : Double(up) / Double(checks.count) * 100,
                    "lastCheck": checks.last.map {
                        [
                            "at": ISOTime.string(from: $0.at),
                            "up": $0.isUp,
                            "latencyMs": $0.latencyMilliseconds as Any,
                            "detail": $0.detail as Any,
                        ] as [String: Any]
                    } ?? NSNull(),
                ] as [String: Any]
            }
        ])
    }

    static func diagnostics() -> MCPToolOutcome {
        guard let report = DiagnosticsHistoryStore().load().last else {
            return .error(
                "No diagnostics report yet. Run Internet Check in LanFi once.")
        }
        return .json(diagnosticsPayload(report))
    }

    /// The report as JSON for an agent: the flat check list plus the layered
    /// path verdict, so it can say who the evidence points at, not only which
    /// check failed. A layer that was not measured keeps a null, never a pass.
    static func diagnosticsPayload(_ report: DiagnosticsReport) -> [String: Any] {
        var payload: [String: Any] = [
            "startedAt": ISOTime.string(from: report.startedAt),
            "summary": report.summary,
            "overall": report.overall.rawValue,
            "healthScore": report.healthScore,
            "checks": report.checks.map {
                [
                    "id": $0.id,
                    "title": $0.title,
                    "status": $0.status.rawValue,
                    "value": $0.value,
                    "detail": $0.detail,
                ] as [String: Any]
            },
        ]
        if let diagnosis = report.pathDiagnosis {
            payload["pathDiagnosis"] = pathDiagnosisPayload(diagnosis)
        }
        return payload
    }

    private static func pathDiagnosisPayload(_ diagnosis: PathDiagnosis) -> [String: Any] {
        var result: [String: Any] = [
            "owner": diagnosis.owner.rawValue,
            "ownerTitle": diagnosis.owner.title,
            "layers": diagnosis.checks.map { check -> [String: Any] in
                [
                    "layer": check.layer.rawValue,
                    "title": check.layer.title,
                    "passed": check.passed.map { $0 as Any } ?? NSNull(),
                    "detail": check.detail,
                ]
            },
            "firstFailure": diagnosis.firstFailure?.rawValue ?? NSNull(),
        ]
        if let signals = diagnosis.signals {
            result["signals"] = [
                "rssi": signals.rssi.map { $0 as Any } ?? NSNull(),
                "snr": signals.snr.map { $0 as Any } ?? NSNull(),
                "gatewayMs": signals.gatewayMs.map { $0 as Any } ?? NSNull(),
                "upstreamMs": signals.upstreamMs.map { $0 as Any } ?? NSNull(),
                "lossPercent": signals.lossPercent.map { $0 as Any } ?? NSNull(),
                "dnsMs": signals.dnsMs.map { $0 as Any } ?? NSNull(),
                "tlsMs": signals.tlsMs.map { $0 as Any } ?? NSNull(),
                "firstByteMs": signals.firstByteMs.map { $0 as Any } ?? NSNull(),
            ]
        }
        return result
    }

    static func info() -> MCPToolOutcome {
        let url = MCPPaths.liveSnapshotURL
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        let modified = attributes?[.modificationDate] as? Date
        return .json([
            "liveSnapshot": url.path,
            "liveSnapshotExists": FileManager.default.fileExists(atPath: url.path),
            "liveSnapshotModified": modified.map {
                ISOTime.string(from: $0) as Any
            } ?? NSNull(),
            "note":
                "Keep LanFi running to refresh the live snapshot. Pass `path` to any scan tool to analyse an exported scan JSON instead.",
        ])
    }
}
