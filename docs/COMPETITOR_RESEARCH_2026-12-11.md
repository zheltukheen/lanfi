# Competitor research, all platforms — 11 December 2026

Goal: find what no tool does well, and make LanFi the best Wi-Fi app on the
market while staying fully free.

## 1. The full field

| Tool | Platform | Price | Free tier | Survey | Plan | Capture | 6 GHz / Wi-Fi 7 / MLO | Reports |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| WiFi Explorer | macOS | $19.99 | trial only | no | no | no | yes / yes / no | CSV |
| WiFi Explorer Pro 3 | macOS | $149.99 | 7-day trial | no | no | pcap import, sensors | yes / yes / AP element | CSV, pcap |
| WiFi Explorer Pro Windows | Windows | $119.99 | trial | no | no | pcap import | yes / yes / yes | CSV |
| NetSpot | macOS, Win, Android, iOS | ~$189/yr | inspector only | PRO | PRO | no | yes / M5+ Macs | PDF PRO |
| iStumbler 2.0 | Apple all | $59.99 | no | no | no | no | yes / labels / no | no |
| WiFi Signal 5 | macOS | ~£9.99 | no | no | no | no | 6 GHz / no | no |
| Airtool 2 | macOS | $39.99 | trial | no | no | yes | via sensor | no |
| AccessAgility WiFi Scanner | Win, macOS | $195–695/yr | 7 days | yes | yes | yes | yes / yes / n/v | PDF, CSV |
| Acrylic Wi-Fi | Windows | ~$45/yr + heatmaps $69/mo | limited | paid | paid | paid | yes / yes / n/v | DOCX, CSV, KMZ |
| inSSIDer (Oscium) | Win, macOS | free + $200/yr | full scanner | no | no | Plus | 6 GHz / labels | no |
| Chanalyzer + Wi-Spy | Windows | $750 + $999 | Lite viewer | no (spectrum) | no | spectrum | 320 MHz energy | PDF |
| Ekahau AI Pro + Sidekick 2 | Windows | $1,495+/yr, $4,995 hw | none | yes | yes | yes | yes / yes / yes | yes |
| Hamina | browser | $590–1,560/yr | 3 simulated APs | yes | yes | via Nomad | yes / yes / partial | web, PDF |
| iBwave | Windows | $513 per 30 days | none | yes | yes | no | yes / yes / n/v | yes |
| eino | browser | quote | none | Wi-Fi 6, 2.4/5 only | yes | no | design yes / survey no | yes |
| SolarWinds NPM | Windows server | $2,829+ | 30 days | controller data | no | no | n/v | yes |
| Cisco Catalyst Center | appliance | per-AP sub | no | no | no | no | yes / yes / yes | yes |
| Aruba Central / NetEdit | cloud | per-device sub | no | no | no | no | yes / yes / yes | yes |
| Ubiquiti WiFiman | iOS, Android, desktop | free | full | survey on mobile | no | no | phone only | minimal |
| UniFi Design Center | browser | free | full | no | yes | no | yes / yes / n/v | docs, BoM |
| WiFi Analyzer (VREM) | Android | free GPL-3 | full | no | no | no | 6 GHz / 320 MHz label | CSV |
| Wireshark / tshark | all | free | full | no | no | monitor mode | yes / yes / partial | pcap, CSV |
| Kismet | Linux, macOS | free | full | no | no | yes | adapter / n/v | Kismetdb, pcap |
| Aircrack-ng | Linux first | free | full | no | no | yes | thin | text |
| LinSSID / wavemon / Horst / iw | Linux | free | full | no | no | no | frozen code | no |
| Wi-Fi Heatmapper (2026) | macOS, Win, Linux | free, MIT | full | yes | no | no | n/v | JSON only |
| OpenSpot (2026) | Windows, pre-release | free, MIT/Apache | full | claimed | claimed | no | n/v | claimed |

## 2. What that means

- No paid tool gives a walk-around heatmap under $189 per year. **We give it
  free, with multi-floor, PDF and comparison.**
- Survey, planning and capture are three different products. Nobody sells one
  simple app that does the survey and explains the result in plain words.
- The free tools stop at data. Kismet, Wireshark, aircrack, wavemon, LinSSID
  and horst show facts, not a verdict.
- Most free projects are frozen: LinSSID 2018, Horst 2017, aircrack-ng 2022,
  farproc's Android app removed in 2024.
- Two 2026 free entrants exist. Wi-Fi Heatmapper has no PDF and "barely tested"
  desktop builds. OpenSpot is a 0.1 pre-release with unsigned binaries.
- MLO is "we see the element" everywhere, never "we tested the link". Nobody
  should promise more.

## 3. Five gaps nobody fills — our plan

Ordered by value, all software-only, all possible with CoreWLAN and local
network APIs.

### G1. "Is it my Wi-Fi or my ISP?"

Every free tool is blind to one side. Ping/MTR tools know nothing about RSSI,
and scanners know nothing about DNS or TLS time.

- One timeline: RSSI, roam events, disconnects, gateway RTT, DNS time, TLS
  handshake, HTTP time.
- One verdict with the layer that failed first, plus the evidence rows.
- Export as a PDF the user can send to the ISP.
- Test: a scripted event list where Wi-Fi drops first must say "Wi-Fi".

### G2. Guest / VLAN isolation check

No product tests this from the client. Everyone tells the user to poke at the
AP settings.

- Read the lease, subnet, gateway and DNS.
- Probe a private host, browse mDNS, send ARP for a same-subnet peer.
- A pass/fail matrix: "guest clients cannot reach the LAN" or the exact leak.
- Test: fixtures for each probe result.

### G3. Mesh and repeater detection

Consumer tools show "signal good" and nothing else.

- Flag one BSSID seen on two channels: half airtime, the classic repeater.
- Count BSSIDs per SSID and the vendor mix, to spot a hidden backhaul radio.
- Flag a second radio of the same AP with a worse SNR: the hop is the weak
  link.
- Say clearly that backhaul rate is not readable from a client.

### G4. Corridor handoff log

Survey apps walk a plan but never print the handoff sequence.

- A timed walk records waypoints, roam events, RSSI at handoff and dwell time.
- Output: "at 12 m the Mac roamed at -76 dBm from AP1 to AP2 after 40 s".
- Note that a Mac roams at -75 dBm and a phone at -70 dBm, so the result is
  Mac behaviour. This honesty is the feature.

### G5. A one-click plain-language report

The report that a paid tool makes you write by hand.

- Findings ranked by effect, each with a "do this" line and a "why" line.
- Before/after from two snapshots, already built.
- No account, no cloud, no upsell.

## 4. Distribution: how a free app becomes the default

- **Three artifacts:** notarized DMG on GitHub Releases, a Homebrew cask that
  points at it, and a free Mac App Store build with no in-app purchase.
- Only 20% of Mac developers ship only on the App Store, and the sandbox is
  the blocker they name. CoreWLAN works in a sandbox when interfaces come from
  `CWWiFiClient`, so scanning fits the store; capture does not.
- Setup friction is the top reason people abandon a tool (34.7%). The path
  install → first scan → verdict must take under a minute.
- The Wi-Fi category's own proof: the free, ad-free, open-source Android
  analyzer is now the default pick in 2026 roundups. Free and private is the
  marketing.
- Say the sustainability story out loud: donations or GitHub Sponsors, no
  paid tier, no data sale. People recommend tools they trust.

## 5. What we will not claim

- Spectrum analysis of non-Wi-Fi interference: hardware (Wi-Spy $999+).
- Predictive RF planning at Ekahau quality: that is calibrated hardware plus
  material models.
- Live MLO link state and true 320 MHz width from CoreWLAN: only the IE.
- Hidden-SSID discovery, backhaul rate, firmware version: not in beacons.

## 6. Order of work

1. G1 timeline and verdict (highest value, uses tools we already have).
2. G3 mesh detection (cheap, pure scan data, no new screens).
3. G2 isolation matrix (medium, new probes, strong for small business).
4. G5 report polish (reuse the existing PDF path).
5. G4 corridor log (needs a walk recorder; ship after the others).
6. Distribution: cask, DMG, README honesty paragraph.

## Sources

- Intuitibits product and docs pages (WiFi Explorer, Pro 3, Airtool).
- NetSpot help pages (free vs PRO, Wi-Fi 7 support).
- Ekahau, Hamina, iBwave, eino, AccessAgility, Acrylic pricing pages.
- Oscium/MetaGeek (inSSIDer, Chanalyzer), UniFi Design Center, WiFiman help.
- Apple: CoreWLAN docs, TN3151, TN3111, notarization, App Sandbox pages.
- Kismet, Wireshark, aircrack-ng, LinSSID, wavemon, Horst project pages.
- Wi-Fi Heatmapper and OpenSpot repositories (2026).
- Setapp Mac developer survey, Homebrew cask docs and analytics,
  Tailscale and Cloudflare writing on free plans, App Store review studies.
