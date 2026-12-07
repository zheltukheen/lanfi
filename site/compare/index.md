# LanFi and WiFi Lens

Two native macOS Wi-Fi analyzers reading the same CoreWLAN data. This page
compares what each one documents — including the rows where WiFi Lens does more.

The WiFi Lens column is built from its public site and its Apache-2.0
repository, both read on 5 December 2026 at version 2.1.0. Nothing was
reverse-engineered and no WiFi Lens build was run. The LanFi column is the
shipped app at 5.10.0, checked against the code rather than the marketing copy.
Where a claim could not be verified, the row says so instead of guessing.

| What | LanFi 5.10.0 | WiFi Lens 2.1.0 |
| --- | --- | --- |
| Price and source | Free. LanFi's own source is under FSL-1.1-ALv2. | An Apache-2.0 OSS app plus a separate Pro edition built from a private tree. |
| Minimum macOS | macOS 13 | macOS 14.6 |
| App languages | Five: English, German, French, Russian and Simplified Chinese. | Seven: the same set plus Spanish and Japanese. |
| Reliability per network | Score, grade, coverage and observation gaps for one chosen network, with a recurrence count and a 1 h–30 d window. "All networks" stays the default. | A network's reliability review over 24 hours, 7 days or 30 days, with coverage stated and insufficient coverage not treated as a healthy network. |
| Gateway-latency baseline | A median and MAD reference saved per link, with its sample count and age; a reading taken across a network change is dropped. | Historical Baseline compares saved gateway-latency readings with a compatible reference for the same network, and binds each probe to its interface. |
| Problems kept as records | Records on disk with the samples and events behind them, plus what happened in the six hours after the last sighting. | A problem list per network and period on the site's reliability view. Saved records with a follow-up window are not documented. |
| Observation after you quit the app | The menu-bar app keeps observing with the window closed and starts at login, but nothing runs after you quit. | Pro's Continuous Observation keeps observing after quit. It is optional, and the notes say it pauses when the Mac sleeps. |
| AP radar, with signal audio | Follows one BSSID: a smoothed reading, proximity advice, a stale state after three seconds, and a pulse that speeds up as signal rises. | AP Radar tracks one access point with stronger, weaker, stable and signal-lost states, plus optional pulse audio that stops once the data goes stale. |
| Structured filter query | `band:5G AND rssi:>-60`, with parentheses, aliases and the parse error printed inline. A flat query saves as filter rows. | Not documented on the site. Their public TODO describes the parser as shelved pending a product decision. |
| Signal smoothing and heat-map rendering | An exponential moving average at a fixed 0.25, a least-squares trend, and Canvas heat maps. | An EMA, a hysteresis EMA, a 1-D Kalman filter, and a Metal shader for the spectrum heat map. |
| Raw RF spectrum | Sweep recording and cadence replay over the channels the radio can hear — not raw RF. | Their compare page says WiFi Lens does not provide raw RF spectrum analysis. |
| Packet capture | Live capture with profiles, BPF and a BSSID trigger, rotation and slicing, remote sensors over SSH, and several sensors merged into one trace — all opening in Wireshark. | No capture or PCAP work in the public tree. |
| Site-survey heat maps | Multi-floor plans, wall materials and antenna patterns, pass/fail profiles, and a PDF verdict. | Their own compare table marks site-survey heat maps and wireless planning as "—". |
| Network tools | Port scan, path check, DNS lookup, SSL, iperf3, MTR, HAR export and an interface monitor, plus bridge and VLAN port path over SNMP. | Not documented. |
| Stored monitor history | On disk, 30 days by default; the reliability card reads a 1 h to 30 d window. | 20 readings in memory for the live session, per their `docs/ISSUES.md`; persisted history is a Pro difference. |
| Agent access | MCP 2.0 with live actions, so an agent can start a check as well as read one. | Four read-only tools: scan, network detail, channel occupancy and scan metadata. |
| Analytics | None in the app and none on this site. | The app's README advertises no telemetry; the product site loads a third-party analytics script. |

## Where WiFi Lens does more

- **Observation after quit.** LanFi's menu-bar app keeps recording while it
  runs, but a quit stops it. Their Pro edition keeps observing, and says so.
- **Spanish and Japanese.** Seven app languages against our five. Adding a
  language is a translation budget, not a feature argument, but it is a real
  difference.
- **Smoothing and the spectrum heat map.** A hysteresis EMA, a 1-D Kalman filter
  and a Metal shader are more than our fixed-factor EMA and Canvas.

## Where LanFi does more

Capture and Wireshark hand-off, site surveys with pass/fail profiles, the
network toolbox, 30-day stored history and live MCP actions are all in the free
app here. Their public tree has none of the first four, and their comparison
page does not mention LanFi at all.

## Both, honestly

Neither app sees raw RF: both read what CoreWLAN exposes, so both are honest
about adapter limits, channel widths and the difference between airtime
estimates and measurement. If you need a spectrum analyser, neither replaces a
radio with a hardware analyser attached.

Something in a row you think is wrong?
[Open an issue](https://github.com/zheltukheen/lanfi/issues) — the page gets
corrected with the source, not with a marketing claim.
