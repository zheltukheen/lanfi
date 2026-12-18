import Foundation

/// One MCP tool the CLI serves: its advertised name, summary and input schema.
///
/// The specs live in this registry rather than inside the CLI handler, so a
/// tool's catalogue entry, view route (`ToolDescriptor.screen`) and MCP surface
/// are described in the same layer and the app, CLI and tests build them from
/// one source. `ToolDescriptor.mcpTools` names the specs a screen exposes; the
/// handler switch in `MCPToolkit.call` maps those names to implementations.
struct MCPToolSpec {
    let name: String
    let summary: String
    let properties: [String: Any]
    let required: [String]

    init(
        _ name: String,
        _ summary: String,
        properties: [String: Any],
        required: [String] = []
    ) {
        self.name = name
        self.summary = summary
        self.properties = properties
        self.required = required
    }

    /// Tools that only read local files or local system state. Every other
    /// non-live tool talks to a LAN or internet peer and is marked open-world.
    private static let localOnlyNames: Set<String> = [
        "lanfi_scan_summary", "lanfi_analyze", "lanfi_protocols", "lanfi_channels",
        "lanfi_capture", "lanfi_har", "lanfi_decoded_fields", "lanfi_report", "lanfi_topology",
        "lanfi_client_analytics", "lanfi_spectrum", "lanfi_devices", "lanfi_survey_plan",
        "lanfi_interfaces", "lanfi_routes", "lanfi_subnet", "lanfi_uptime", "lanfi_diagnostics",
        "lanfi_dhcp_dns", "lanfi_ipv6_reality", "lanfi_open_connections", "lanfi_tcpip_stack",
        "lanfi_neighbors", "lanfi_dhcp_policy", "lanfi_info",
    ]

    /// Tools that change the running app's state. They are not read-only and
    /// not idempotent, so clients keep asking the user before running them.
    private static let liveActionNames: Set<String> = [
        "lanfi_scan_now", "lanfi_start_capture", "lanfi_survey_sample",
    ]

    var definition: [String: Any] {
        var schema: [String: Any] = [
            "type": "object", "properties": properties, "additionalProperties": false,
        ]
        if !required.isEmpty { schema["required"] = required }
        let isLive = Self.liveActionNames.contains(name)
        let isLocalOnly = Self.localOnlyNames.contains(name)
        // Emit all four hints explicitly: omitted hints are read pessimistically
        // by clients (not read-only, destructive, non-idempotent, open-world).
        return [
            "name": name,
            "description": summary,
            "inputSchema": schema,
            "annotations": [
                "readOnlyHint": !isLive,
                "destructiveHint": false,
                "idempotentHint": !isLive,
                "openWorldHint": !isLive && !isLocalOnly,
            ] as [String: Any],
        ]
    }
}

enum MCPToolRegistry {
    // MARK: - Catalogue

    private static var scanTools: [MCPToolSpec] {
        [
            MCPToolSpec(
                "lanfi_scan_summary",
                "Summarise the networks in the latest live scan (or an exported scan JSON): SSID, BSSID, band, channel, signal and security.",
                properties: ["path": pathProperty]),
            MCPToolSpec(
                "lanfi_analyze",
                "Full analysis: quality score and grade per network, issues, channel recommendations per band and security findings.",
                properties: ["path": pathProperty]),
            MCPToolSpec(
                "lanfi_protocols",
                "Protocol profile per network: radio, EHT/MLO, security, spectrum, mobility, format and vendor blocks with warnings.",
                properties: [
                    "path": pathProperty,
                    "ssid": ["type": "string", "description": "Only this SSID."],
                    "bssid": ["type": "string", "description": "Only this BSSID."],
                ]),
            MCPToolSpec(
                "lanfi_channels",
                "Channel occupancy and ranked recommendations for 2.4, 5 and 6 GHz, including overlap, co-channel counts and DFS notes.",
                properties: ["path": pathProperty]),
            MCPToolSpec(
                "lanfi_capture",
                "Parse a pcap/pcapng capture exported by LanFi: beacons, BSSIDs, channels, RSSI and assembled Multi-Link Operation groups.",
                properties: ["path": ["type": "string", "description": "Capture file path."]],
                required: ["path"]),
            MCPToolSpec(
                "lanfi_har",
                "Analyze a HAR archive exported by browser DevTools or a debugging proxy: slowest requests, failures, p95 latency, bytes per host and the dominant timing phase. Credentials are redacted unless `redact` is false.",
                properties: [
                    "path": ["type": "string", "description": "HAR file path."],
                    "redact": [
                        "type": "boolean",
                        "description": "Mask Authorization, cookie and token values. Default true.",
                    ],
                    "limit": ["type": "integer", "description": "Requests to list, default 50, max 500."],
                ],
                required: ["path"]),
            MCPToolSpec(
                "lanfi_decoded_fields",
                "Every decoded 802.11 field for a network — radio, capabilities, security, 6 GHz, Multi-Link and information elements — as stable keys with values. Pass `key` to read one field, or `group` to narrow the list.",
                properties: [
                    "path": pathProperty,
                    "ssid": ["type": "string", "description": "Only this SSID."],
                    "bssid": ["type": "string", "description": "Only this BSSID."],
                    "group": [
                        "type": "string",
                        "description":
                            "radio, capabilities, security, sixGHz, mlo or informationElements.",
                    ],
                    "key": [
                        "type": "string",
                        "description": "One field key, such as radio.frequency or mlo.apmld.",
                    ],
                    "limit": ["type": "integer", "description": "Networks to list, default 20, max 100."],
                ]),
            MCPToolSpec(
                "lanfi_report",
                "The combined handover report as Markdown: scan table, security findings and decoded fields, plus configuration drift against the newest saved scan. Pass `anonymize` to replace SSIDs, BSSIDs and MAC addresses with stable labels. The roaming journal is left out: it needs the app's monitor samples.",
                properties: [
                    "path": pathProperty,
                    "anonymize": [
                        "type": "boolean",
                        "description": "Replace SSIDs, BSSIDs and MACs with stable labels.",
                    ],
                ]),
            MCPToolSpec(
                "lanfi_topology",
                "Wi-Fi 7 topology from the latest scan (or an exported scan JSON): AP MLD link sets with per-link channel and signal, link-ID conflicts, 6 GHz neighbours from the RNR, and configuration drift against the newest saved scan when one exists.",
                properties: ["path": pathProperty]),
            MCPToolSpec(
                "lanfi_client_analytics",
                "Per-access-point advertised client load from the latest scan (or an exported scan JSON): clients, utilization, busiest APs and plain-language insights.",
                properties: ["path": pathProperty]),
            MCPToolSpec(
                "lanfi_spectrum",
                "Analyse a hardware spectrum trace exported as CSV (RF Explorer or Wi-Spy Chanalyzer, one contiguous sweep): span, noise floor, peak, per-band strongest signal and the share of the trace above -70/-60/-50 dBm.",
                properties: [
                    "path": [
                        "type": "string",
                        "description": "CSV path with frequency (MHz), amplitude (dBm) rows.",
                    ]
                ],
                required: ["path"]),
        ]
    }

    private static var deviceTools: [MCPToolSpec] {
        [
            MCPToolSpec(
                "lanfi_devices",
                "Read the Device Shelf: every device the LAN Scanner has inventoried, with name, IP, MAC, vendor, type, online state, open ports, availability, risk findings and score. Filters are optional.",
                properties: [
                    "directory": [
                        "type": "string",
                        "description":
                            "Folder containing device-shelf.json. Omit to use the app's shelf (Application Support/LanFi).",
                    ],
                    "online": ["type": "boolean", "description": "Only devices online now."],
                    "favourite": ["type": "boolean", "description": "Only favourites."],
                    "risky": [
                        "type": "boolean",
                        "description": "Only devices with a medium-or-higher risk finding.",
                    ],
                    "search": [
                        "type": "string",
                        "description": "Match name, hostname, IP, MAC, vendor or type.",
                    ],
                    "limit": ["type": "integer", "description": "Default 200, max 1000."],
                ])
        ]
    }

    private static var probeTools: [MCPToolSpec] {
        let host = ["type": "string", "description": "Host name or IP address."]
        return [
            MCPToolSpec(
                "lanfi_ping",
                "ICMP or TCP ping with loss, jitter and per-probe round-trip times.",
                properties: [
                    "host": host,
                    "count": ["type": "integer", "description": "Probes (1-100, default 4)."],
                    "timeout": ["type": "number", "description": "Seconds per probe (default 1.5)."],
                    "transport": ["type": "string", "description": "icmp or tcp (default icmp)."],
                    "port": ["type": "integer", "description": "TCP port for transport=tcp."],
                ],
                required: ["host"]),
            MCPToolSpec(
                "lanfi_traceroute",
                "Traceroute using the system traceroute binary, with per-hop addresses and timings.",
                properties: [
                    "host": host,
                    "maxHops": ["type": "integer", "description": "Default 20."],
                    "waitSeconds": ["type": "integer", "description": "Default 2."],
                    "resolveNames": ["type": "boolean", "description": "Reverse DNS each hop."],
                ],
                required: ["host"]),
            MCPToolSpec(
                "lanfi_mtr",
                "Multi-round per-hop loss and jitter (MTR).",
                properties: [
                    "host": host,
                    "rounds": ["type": "integer", "description": "Default 5."],
                    "maxHops": ["type": "integer", "description": "Default 15."],
                ],
                required: ["host"]),
            MCPToolSpec(
                "lanfi_port_scan",
                "TCP connect scan of a host and port list (open/closed/filtered).",
                properties: [
                    "host": host,
                    "ports": [
                        "type": "string",
                        "description": "Ports like 22,80,443 or 1-1024. Default 22,80,443,8080.",
                    ],
                    "timeout": ["type": "number", "description": "Seconds per probe (default 1.0)."],
                ],
                required: ["host"]),
            MCPToolSpec(
                "lanfi_path_check",
                "TCP reachability of a host on a few ports, with state and response time.",
                properties: [
                    "host": host,
                    "ports": ["type": "string", "description": "Default 80,443."],
                ],
                required: ["host"]),
            MCPToolSpec(
                "lanfi_dns",
                "Resolve a name over UDP against the system, Cloudflare, Google or a custom resolver.",
                properties: [
                    "name": ["type": "string", "description": "Domain to resolve."],
                    "type": [
                        "type": "string",
                        "description": "A, AAAA, CNAME, MX, TXT, NS, SOA, SRV, CAA or PTR.",
                    ],
                    "resolver": [
                        "type": "string",
                        "description": "system, cloudflare, google or an IPv4 address.",
                    ],
                ],
                required: ["name"]),
            MCPToolSpec(
                "lanfi_dns_propagation",
                "Query the same record against the public resolver set and group the answers.",
                properties: [
                    "name": ["type": "string", "description": "Domain to resolve."],
                    "type": ["type": "string", "description": "Default A."],
                ],
                required: ["name"]),
            MCPToolSpec(
                "lanfi_whois",
                "Domain or IP registration data, including registrar, statuses and nameservers.",
                properties: ["query": ["type": "string", "description": "Domain or IP."]],
                required: ["query"]),
            MCPToolSpec(
                "lanfi_geoip",
                "City, country, ASN and provider for an address, or for this Mac's public address.",
                properties: ["query": ["type": "string", "description": "Optional IP address."]]),
            MCPToolSpec(
                "lanfi_tls",
                "TLS certificate chain, trust and expiry for a host:port.",
                properties: [
                    "host": host,
                    "port": ["type": "integer", "description": "Default 443."],
                ],
                required: ["host"]),
            MCPToolSpec(
                "lanfi_subnet",
                "IPv4 subnet calculator: network, broadcast, mask, host range and usable count.",
                properties: [
                    "input": [
                        "type": "string",
                        "description": "CIDR like 192.168.1.0/24 or an address plus mask.",
                    ]
                ],
                required: ["input"]),
            MCPToolSpec(
                "lanfi_interfaces",
                "This Mac's interfaces: addresses, primary route, DNS and Wi-Fi link details.",
                properties: [:]),
            MCPToolSpec(
                "lanfi_routes",
                "The IPv4 routing table (netstat -rn -f inet).",
                properties: [:]),
            MCPToolSpec(
                "lanfi_lan_scan",
                "ARP, Bonjour and TCP sweep of the local subnet: devices, vendors, open ports.",
                properties: [
                    "ports": ["type": "string", "description": "Ports to probe, default 22,80,443."]
                ]),
            MCPToolSpec(
                "lanfi_isolation",
                "Guest-isolation check from one LAN scan: whether other clients answer this Mac, which send Bonjour and which have open ports. Measured from the client, so an empty ARP table reads as unknown.",
                properties: [
                    "ports": ["type": "string", "description": "Ports to probe, default 22,80,443."]
                ]),
            MCPToolSpec(
                "lanfi_captive_portal",
                "Check the Apple captive-portal endpoint. When a portal intercepts traffic, return the sign-in page URL, redirect chain, page title and local findings (private page, proxy, DNS). Read-only; opens nothing.",
                properties: [:]),
            MCPToolSpec(
                "lanfi_tls_interception",
                "Handshake with three public hosts from this Mac and compare each chain with the system roots alone. Reports a locally trusted CA in the path. Describes only this app's path, not other apps or who intercepts.",
                properties: [:]),
            MCPToolSpec(
                "lanfi_dhcp_dns",
                "Read active DHCPv4 leases and the DNS configuration SystemConfiguration stores for each service: offered DNS, active service resolver, manual overrides, split DNS and plain findings. Read-only; a difference is not called a leak.",
                properties: [:]),
            MCPToolSpec(
                "lanfi_ipv6_reality",
                "Compare stored IPv6 addresses and kernel flags with IPv6 default routes: missing default route, router missing from the route table, several prefixes, deprecated-only addresses, address modes and link-local DNS. Does not measure reachability.",
                properties: [:]),
            MCPToolSpec(
                "lanfi_proxy_audit",
                "Read the system proxy dictionary: HTTP, HTTPS and SOCKS proxies, PAC URL or inline script, WPAD, exceptions, fallback and scoped entries. If a PAC URL is set, fetch its text without executing it and check only for the FindProxyForURL token. Describes configuration, not which proxy an app uses.",
                properties: [:]),
            MCPToolSpec(
                "lanfi_router_services",
                "Read-only LAN probes of the gateway: UPnP IGD discovery and description (LAN addresses only), GetExternalIPAddress, port mapping enumeration, NAT-PMP external address and PCP ANNOUNCE. Never creates or removes a mapping; silence is not proof a service is off.",
                properties: [:]),
            MCPToolSpec(
                "lanfi_bonjour_services",
                "Browse the declared Bonjour service types for a short window and list observed names, types, interfaces and redacted TXT details. Sends active multicast; discovery is self-reported and does not prove reachability or security.",
                properties: [
                    "timeout": [
                        "type": "number", "description": "Browse window in seconds (1-5, default 2.5).",
                    ]
                ]),
            MCPToolSpec(
                "lanfi_tcpip_stack",
                "Sample unprivileged netstat IPv4, IPv6, UDP, ICMPv6, interface and mbuf counters twice and return the deltas with plain findings. Host-wide only; TCP counters are not measured because macOS zeroes them without root.",
                properties: [
                    "interval": [
                        "type": "integer",
                        "description": "Seconds between snapshots (1-15, default 5).",
                    ]
                ]),
            MCPToolSpec(
                "lanfi_neighbors",
                "Read the kernel ARP and NDP tables without root and send no packets. Lists IPv4 and IPv6 neighbor entries and flags duplicate IPs with different link-layer addresses, incomplete entries, locally administered addresses (informational, not spoofing) and unreadable addresses.",
                properties: [:]),
            MCPToolSpec(
                "lanfi_dhcp_policy",
                "Read the accepted DHCP reply with ipconfig getpacket and check it without root: router or server outside the lease subnet, duplicate router or DNS entries, off-link DNS, short/infinite/missing lease time and option 121 shadowing the router. Only the accepted reply is visible; this does not detect other DHCP servers.",
                properties: [
                    "interface": [
                        "type": "string",
                        "description": "Interface name such as en0 (default en0).",
                    ]
                ]),
            MCPToolSpec(
                "lanfi_iperf3",
                "Run the iperf3 client against your own server and return the parsed report.",
                properties: [
                    "host": host,
                    "port": ["type": "integer", "description": "Default 5201."],
                    "duration": ["type": "integer", "description": "Seconds (1-120, default 5)."],
                    "direction": [
                        "type": "string",
                        "description": "upload, download or bidirectional (default upload).",
                    ],
                ],
                required: ["host"]),
            MCPToolSpec(
                "lanfi_speed_test",
                "Apple networkQuality throughput, latency and bufferbloat grade.",
                properties: [
                    "timeout": ["type": "integer", "description": "Seconds (5-60, default 20)."]
                ]),
            MCPToolSpec(
                "lanfi_survey_plan",
                "Plan access-point placement for a rectangular floor: free-space radius from tx power and target RSSI, grid AP positions, spacing, estimated coverage and notes.",
                properties: [
                    "widthMeters": ["type": "number", "description": "Default 20."],
                    "heightMeters": ["type": "number", "description": "Default 12."],
                    "targetRSSI": ["type": "integer", "description": "Default -65 dBm."],
                    "txPowerDbm": ["type": "number", "description": "Default 20 dBm."],
                    "band": ["type": "string", "description": "2.4GHz, 5GHz or 6GHz (default 5GHz)."],
                    "channel": ["type": "integer", "description": "Default 36."],
                ]),
            MCPToolSpec(
                "lanfi_open_connections",
                "TCP connections on this Mac from read-only lsof: process, PID, user, protocol, local/remote endpoint and state. Other users' sockets may be hidden without root.",
                properties: [
                    "listeners": [
                        "type": "boolean", "description": "Include listening sockets. Default false.",
                    ],
                    "limit": ["type": "integer", "description": "Default 500, max 2000."],
                ]),
            MCPToolSpec(
                "lanfi_uptime",
                "Uptime Monitor targets and their last checks from ~/Library/Application Support/LanFi/uptime.json.",
                properties: [:]),
            MCPToolSpec(
                "lanfi_diagnostics",
                "The most recent Internet Check report from the app's diagnostics history, including the layered path verdict (who the evidence points at) and the numbers it was built from.",
                properties: [:]),
        ]
    }

    /// Live actions on the running app. They need Settings → MCP → live actions
    /// enabled; the request travels through `MCPLiveActionStore`.
    private static var liveTools: [MCPToolSpec] {
        [
            MCPToolSpec(
                "lanfi_scan_now",
                "Ask the running LanFi app to scan Wi-Fi now, wait for it and return the network count. Requires live actions in Settings → MCP.",
                properties: [:]),
            MCPToolSpec(
                "lanfi_start_capture",
                "Start one bounded capture in the running app and return the pcap path. macOS asks the user for administrator authorization. Requires live actions in Settings → MCP.",
                properties: [
                    "duration": ["type": "integer", "description": "Seconds (5-120, default 10)."],
                    "interface": [
                        "type": "string",
                        "description": "Interface name; defaults to the current Wi-Fi interface.",
                    ],
                    "monitor": [
                        "type": "boolean",
                        "description": "Monitor mode (needs a monitor-capable adapter).",
                    ],
                    "filter": ["type": "string", "description": "Optional BPF filter."],
                ]),
            MCPToolSpec(
                "lanfi_survey_sample",
                "Tag the newest Site Survey sample with the Mac's current location in the running app. Requires an active survey and live actions in Settings → MCP.",
                properties: [:]),
        ]
    }

    private static var infoTools: [MCPToolSpec] {
        [
            MCPToolSpec(
                "lanfi_info",
                "Where the live snapshot lives, how fresh it is, and how to point LanFi tools at an exported scan.",
                properties: [:])
        ]
    }

    private static func tool(
        _ name: String,
        _ description: String,
        properties: [String: Any],
        required: [String] = []
    ) -> [String: Any] {
        var schema: [String: Any] = ["type": "object", "properties": properties]
        if !required.isEmpty { schema["required"] = required }
        return ["name": name, "description": description, "inputSchema": schema]
    }

    private static let pathProperty: [String: Any] = [
        "type": "string",
        "description":
            "Scan JSON export path. Omit to use the live snapshot written by the running LanFi app.",
    ]

    static var all: [MCPToolSpec] {
        scanTools + deviceTools + probeTools + liveTools + infoTools
    }

    static var names: [String] { all.map(\.name) }
    static var definitions: [[String: Any]] { all.map(\.definition) }
}
