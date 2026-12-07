# LanFi — Wi-Fi analyzer for Mac

A native **Wi-Fi analyzer** for Mac on **CoreWLAN**. It scores every network,
recommends a free channel and audits security — no Electron, accounts or
telemetry. On first launch it asks for location access.

- Download: <https://github.com/zheltukheen/lanfi/releases/latest/download/LanFi.dmg>
- Source: <https://github.com/zheltukheen/lanfi>
- Requires macOS 13 or later, Apple Silicon and Intel.

## Analysis

Every network gets a score from 0 to 100 based on signal, noise, airtime and
security. LanFi decides which weights to apply and explains what is pulling the
network down. Missing metrics are dropped and the remaining weights are
recalculated, so the score stays honest.

For every band there is a ranked channel list including 20, 40 and 80 MHz, with
overlap, utilization and DFS taken into account.

## Audit

Open networks, WEP, legacy WPA, WPS and missing management-frame protection get
a severity level and a fix hint. Protocol blocks show PHY, security, roaming and
airtime for each network — no raw frames required.

## Diagnostics

LanFi checks Wi-Fi, addresses, gateway, DNS, captive portal, HTTPS and internet
latency, across every interface on the Mac, not only the wireless one. It also
builds an indoor heat map from your measurements: import a floor plan, mark RSSI
measurements, draw walls, and save the report to PDF.

## More features

- Native Swift: SwiftUI and AppKit, no Electron; scanning never freezes the window.
- Public APIs only: `CWWiFiClient` and `CWNetwork`, no private frameworks.
- No telemetry: no analytics, no accounts, no cloud.
- 58,000 OUI prefixes ship inside the app; randomized MACs are labelled.
- Export to CSV and JSON; a beacon-pcap generator for Wireshark; third-party
  pcap and pcapng files open offline.
- Live PCAP capture while a scan runs.
- Menu-bar status, so a scan can start without the app window.
- Sessions, aliases, tags and notes stay on the Mac.
- Signed Sparkle updates from GitHub Releases.
- `lanfi-cli` reads `scan.json`; the `lanfi://` URL scheme opens a tab.
- Remote sensors: capture a scan from another Mac over SSH.
- Five languages: English, German, French, Russian and Simplified Chinese.
- Dark and light themes follow the system.

## Install

Download the `.dmg`, move LanFi to Applications and allow location access —
without it macOS hides network names. Builds are ad-hoc signed, so the first
launch may need **Open** from the context menu.

```sh
brew tap zheltukheen/lanfi \
  https://github.com/zheltukheen/lanfi
brew trust zheltukheen/lanfi
brew install --cask lanfi
```

Requires macOS 13+ · Apple Silicon and Intel · FSL-1.1-ALv2.

Also on this site: [comparison with WiFi Lens](compare/) ·
[changelog](changelog/) · [по-русски](ru/).
