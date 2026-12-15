# LanFi roadmap: the best free Wi-Fi tool on macOS

Date: December 2026. Basis: a market review of macOS Wi-Fi tools and user
reviews (sources at the end). The goal: the best Wi-Fi analysis and survey app
on macOS, and it stays free. No paid tier. No upsell popup.

Status of each item is checked against the code on 2026-12-11.

## What the market looks like

| Tool | Price | Walk-around heatmap | Notes |
| --- | --- | --- | --- |
| WiFi Explorer Pro 3 | $149.99 | No | No coverage heatmaps at all |
| NetSpot Pro | ~$189/yr | PRO only | Survey, multi-floor, PDF are paywalled |
| iStumbler 2.0 | $59.99 | No | Nine years without a release before 2026 |
| Airtool 2 | $39.99 | No | Capture only |
| WiFi Signal | $4.99–9.99 | No | Monitor only |
| Kismet / Wireshark | Free | No | Monitor capture, no survey |

Two facts decide our position:

1. No paid macOS tool gives a walk-around heatmap under $189 per year.
2. The most repeated complaints about paid tools are paywalls, upgrade popups,
   heatmaps that hide their uncertainty, and no plain-language guidance.

So the free version is not a demo. It is the full product.

## Phase 1 — Honest heatmap

The top complaint: paid heatmaps guess a strong signal in a dead zone.

- Sample dots on the plan. **Done** — filled when the layer measured the point,
  hollow when it did not.
- Fade with distance, and unknown cells stay unknown. **Done** —
  `SurveyHeatConfidence` (5 m) is shared by the plan, the SVG and the PDF.
- Legend states the layer, the unit, the ramp direction and the wall note.
  **Done** — `SurveyHeatPresentation`.
- Empty layer says why it is empty. **Done** — `SurveyHeatAvailability`.
- Per-zone sample count. **Done** — "Cells covered" and "Points" cards.

## Phase 2 — First run and permissions

- First-run sheet explains why macOS asks for Location and what happens
  without it. **Done** — `FirstRunView`.
- Denied state gives the exact System Settings path and a retry.
  **Done** — `LocationAccessPrompt`.
- Without permission the table keeps RSSI, channel and band.
  **Done** — the scanner reads those without the SSID grant.

## Phase 3 — Correct 2026 radio data

CoreWLAN stops at 160 MHz and has no PMF or MLO field. The IE decode is the
source of truth.

- PMF from the RSN element, shown in Security and Annotations. **Done**.
- EHT / Wi-Fi 7 advertisement and the EHT Operation width, including 320 MHz.
  **Done** — `ProtocolAnalyzer`.
- EHT puncturing bitmap. **Done** — `EHTPuncturing`.
- MLO: show the advertised multi-link element and state that the live link set
  is not observable from the scan API. **Done** — the message says to use a
  monitor capture.
- 6 GHz neighbours from the RNR element. **Done** — `PassiveScanEngine`.
- Wi-Fi 7 badge only from a real signal. **Done** — no badge from a hardware
  guess.
- Capabilities and operation are separate. **Done** — the Protocols view has a
  "Radio capabilities" block and a "Channel operation" block; the width comes
  from the operation elements (HT/VHT/HE/EHT), not from a capability IE.
- The 6 GHz Operation Information bits are correct. **Done** — HE Operation
  parameters use bits 14, 15 and 17, as 802.11ax defines them.
- Broadcast TWT schedules from the beacon. **Done** — `TWTSchedule` reads the
  schedule set, and the Protocols view keeps it apart from the TWT Responder
  capability. Membership stays unobservable and is stated so.
- BSS color audit. **Done** — `BssColorAudit` reads HE Operation and lists a
  repeated colour on one channel as a suspect collision, with the limit of
  that claim. Extension 39 and 55 are named correctly, and the colour change
  announcement is decoded.
- AP MLD link set in the live scan. **Done** — `APMLDGraph` joins every beacon
  that names one AP MLD address, marks a link the scan does not see as
  unmeasured, and reports one link ID with two BSSIDs as a conflict.
- 6 GHz neighbours from the RNR. **Done** — `RNRMap` joins each advertised
  neighbour with the scanned BSSID or leaves it unmeasured, and repeats that a
  neighbour report is not coverage and a short SSID is a hash.
- Configuration drift. **Done** — `ConfigDriftReport` compares the live scan
  with the newest saved snapshot, ignores signal strength, and marks weaker
  security, a narrower width and an older generation as regressions.
- Corridor handoff log. **Done** — `CorridorHandoffLog` turns the monitor
  samples into a handoff sequence with dwell time and the RSSI at each handoff,
  counts walk pauses apart from dropouts and repeats the Mac roaming threshold.
- Guest isolation from the client. **Done** — `GuestIsolationAudit` reads one
  LAN scan and states whether other clients answered, which send Bonjour and
  which have open ports; an empty ARP table stays unknown.
- Handoff log and drift in the handover document. **Done** — the combined
  report carries both as optional sections in HTML, Markdown and PDF, and the
  anonymizer labels their addresses like every other row.

## Phase 4 — Free reports and multi-floor

- PDF and PNG report of a walk, with the same legend and confidence as the
  screen. **Done** — `SurveyReportExporter`.
- Multi-floor in one file, free. **Done** — `MultiFloorSurveyView`.
- Snapshot comparison with a plain-language verdict. **Done**.

## Phase 5 — Distribution that stays free (open)

- GitHub Releases: universal build, checksum, a short install note. **Done** —
  release 5.14.0 publishes the DMG, the ZIP, the CLI archive, the checksum and
  the appcast.
- Say in the README that notarized distribution needs the paid Apple Developer
  Program, so the free download is a self-signed build. **Done** — the README
  states the build is ad-hoc signed and not notarized.
- Keep XcodeGen and `build.sh` so anyone can build from source. **Done**.

## Phase 6 — What paid tools cannot copy

- Local only: no account, no cloud, no telemetry. **Done**.
- Automation API for scripts. **Done** — the MCP action wiring exposes live
  scan and survey counts, and `lanfi_topology` and `lanfi_isolation` expose the
  Wi-Fi 7 topology, configuration drift and the guest-isolation verdict.
- Plain-language "what to do next" for each finding. **Done** — insights and
  requirement reasons.
- No upsell, ever. **Policy**, must stay true.

## Truly open work

Full all-platform competitor research and the next five features are in
`docs/COMPETITOR_RESEARCH_2026-12-11.md`.

1. Publish the free release and the honesty paragraph in the README.
2. A second look at translation quality for `es` and `ja` (G25).
3. A manual VoiceOver pass on the survey and monitor screens (D7).
4. `LanFiCore` extraction and `.xcstrings` migration (both planned, neither
   urgent).

## What we will not build

- Spectrum analysis of non-Wi-Fi interference: needs hardware.
- True predictive RF planning with material models: that is the Ekahau moat and
  a false promise without a calibrated radio.
- Hidden-SSID discovery in the active scan: the OS does not allow it.
- Paid tier, trial limits, or feature gates.

## Measures of success

- A user can survey a floor and export a free PDF in under 10 minutes.
- No screen sends the user to a purchase page.
- Every number in the heatmap traces to a sample or is marked unknown.
- Wi-Fi 7 and 6 GHz fields come from the IE, not from a guess.
- A 1000-point walk opens in under one second.

## Sources

- Intuitibits: WiFi Explorer editions, Airtool 2, "Goodbye, airport".
- NetSpot: help pages on free vs PRO, survey, Wi-Fi 7 support.
- Apple Developer Forums 732431, 774397, 818603; CoreWLAN docs (CWChannelWidth,
  CWPHYMode, CWSecurity, CWChannelBand); TN3151.
- Reddit r/networking and r/sysadmin threads on survey cost and free tools.
- Ekahau and Hamina pricing pages.
