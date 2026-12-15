# Competitor gap analysis — second pass, 26 November 2026

Status: **active backlog**. Baseline: LanFi 5.6.34 (build 117). G1, G2, G4, G4b,
G5, G6, G7, G8, G9, G10, G15 and G3 shipped on 2026-11-26/27 and are marked
below; the last scheduled slice, G11 (spectrum recording and replay), shipped on
2026-11-28. G12 was closed as **not planned** on 2026-12-01 (decision, not a
blocker — see its section), so nothing here is waiting on a helper any more.
The 6 December sweep (G30–G37) is delivered except G32, which needs a Zigbee
adapter; G35 (scheduled checks and delivery) shipped on 2026-12-07. See
[Backlog shape](#backlog-shape--consolidated-6-december-2026).

> **5 December 2026.** A third read — this time of the v2.1.0 product site and
> the public repository — added
> [G20–G29 at the end](#research-update-5-december-2026--wifi-lens-210-site-and-repository)
> and the matching rows in the capability matrix. Baseline for that read is
> LanFi 5.10.0.
>
> **6 December 2026.** A competitor release sweep — WiFi Explorer Pro 3,
> WiFi Lens 1.6/2.x, Airtool 2, NetSpot 6.1, inSSIDer/MetaGeek, WiFi Signal 4.5,
> AirRadar 8.2, PeakHour 6.2, Fing Desktop 4.1, LanScan, Network Radar,
> PingPlotter 5.28, Little Snitch 6.5, TripMode, Link-Live 9.5 — added
> [G30–G37](#research-update-6-december-2026--competitor-release-sweep) and the
> matching matrix rows. Baseline: LanFi 5.10.0 (125). The new entries were
> checked against the code, so two candidates (Wake-on-LAN and BLE proximity
> beacons) turned out to be shipped and are recorded as parity instead. G30,
> G31, G33, G34 and G37 are delivered the same day (see their sections); the
> open remainder was consolidated into three workstreams — G35 absorbed G36
> and shipped on 7 December, and G32 stays a hardware-bound slice of the
> spectrum work.

## Backlog shape — consolidated 6 December 2026

The list grew one finding at a time, and by the third research pass several
letters described two halves of the same workflow. Nothing was deleted: the
sections keep their evidence and delivery notes, but the backlog is now read as
workstreams, and the open remainder is three items instead of five.

| Workstream | Items | State |
| --- | --- | --- |
| Capture pipeline | G1, G2, G3, G3b | done |
| Scan, fields and inventory | G4, G4b, G6, G8, G15, G17, G19 | done |
| Compare and switch context | G5, G28, G30, G31 | done |
| Connection verdicts | G10, G20, G21, G22, G37 | done |
| Survey and evidence | G9, G13, G17, G19, G29, G34 | done (G9 residue delivered 2026-12-07) |
| Spectrum | G11, G32, G33 | G33 done; G32 open (hardware) |
| Unattended monitoring | G16, G35 (+ G36) | done (G35 delivered 2026-12-07) |
| Platform and distribution | G12, G14, G25–G27; P0.1, P1.6, P4.1 | decisions or external |

**Open work after consolidation**

1. ~~**G35 — Unattended monitoring and delivery (P2, M/L).**~~ Delivered
   2026-12-07: `ConnectivityCheckProfile`, one recorded pass/fail run per
   execution, the monitor event and the webhook/email delivery loop with
   batching, retries and Keychain-held secrets.
2. **G32 — Spectrum: Zigbee network inspector (P3, M, hardware).** The only open
   spectrum slice; G33 shipped as the third spectrum view.
3. ~~**G9 residue — latency and issue heat layers (P2, S/M).**~~ Delivered
   2026-12-07; the measured interference source followed on 2026-12-09 as the
   "Co-channel" layer: each point counts the other BSSIDs heard on its own
   channel. G9 is now fully closed.

Outside this document: G13's capacity scope is a product decision, G14 is
scoped out, G12 is not planned, and notarization, the capture helper, the MAS
build and live-capture Shortcuts/widgets live in `GAP_ANALYSIS_2026-11.md`.

**Why these are one item, not two**

- **G35 + G36.** A scheduled check, its pass/fail record and the delivery of a
  failure are one loop. Shipping either half alone leaves the user with a
  scheduler that nobody hears or a webhook with nothing to send. The existing
  scheduled-report timer becomes the same scheduler, so there is one schedule
  model in the app.
- **G30 + G31.** Both answer “show me the differences that matter right now”:
  a diff of decoded fields and a saved set of columns. They share the field
  catalogue and the table, and are reviewed as one analysis-views workstream.
- **G37 with G10/G20/G21/G22.** All are verdicts over the same stored samples.
  A separate workload score would have been a second scoring engine for numbers
  the reliability card already owns.
- **G33 with G11.** The aggregate heatmap is the third spectrum view (trace,
  waterfall, aggregate), not a separate product area.

This is the second pass. [`COMMERCIAL_GAP.md`](COMMERCIAL_GAP.md) asked *"can we
sell this?"*; [`GAP_ANALYSIS_2026-11.md`](GAP_ANALYSIS_2026-11.md) asked *"what
did Netutilus, the menu-bar segment and one GPL app do that we do not?"*. This
document asks a narrower question: **what does the 2026 shipping competitor set
do that LanFi cannot, and which of those gaps are worth closing?**

Everything below comes from public product pages, documentation and release
notes read on 2026-11-26. Nothing was reverse-engineered, and no feature is
listed as a competitor's unless its vendor documents it. Where a claim is
hardware-bound (spectrum analyzers, USB adapters, cloud accounts) that is stated
instead of being folded into a software gap.

## Why a second pass

The first plan is 148 items closed and 5 open, all five external (signing,
helper, MAS). Three of the five "partial" items are large platform bets
(widgets, `LanFiCore`, live Wi-Spy). Meanwhile the paid market moved in the last
six months: WiFi Explorer Pro shipped PCAPNG export and restored passive scan on
the M5 Macs (3.10, June 2026), NetSpot shipped multi-floor planning (6.0, August
2026), Airtool gained Hamina Clip and iOS capture control, and the
validation/assurance segment (NetAlly Link-Live, Hamina, Sidos, eino, 7SIGNAL)
turned site surveys into pass/fail evidence with a cloud trail.

The useful question is therefore not "more features" but **which workflows
still force a LanFi user to open a second app**. Those are the gaps below.

## Segments and sources

| Segment | Products | What they sell |
| --- | --- | --- |
| Desktop analyzers | WiFi Explorer Pro 3.10, WiFi Explorer 3.6, inSSIDer 5, Acrylic Wi-Fi, WiFi Lens 1.6, NetSpot Inspector | Field depth, filtering, interpretation |
| Packet capture | Airtool 2, MetaGeek App, Acrylic Sniffer, `tcpdump` | Capture ergonomics and post-processing |
| Site survey / design | NetSpot 6, Ekahau AI Pro, Hamina, iBwave Design, Sidos, eino | Predictive design, validation, reports |
| Handheld validation | NetAlly AirCheck G3 Pro, EtherScope nXG + Link-Live | AutoTest, discovery, path analysis, cloud |
| Menu bar | WiFi Signal 4.5, NetWorker Pro, PeakHour (covered in the first plan) | Always-on connection telemetry |
| Assurance / AI | 7SIGNAL, Mist, Hamina Live, WiFi Lens Pro | Sensors, reliability scoring, agent access |

Products deliberately left out: Windows-only scanners with no macOS path, iOS
and Android field apps (WiFiman mobile, NetSpot mobile) beyond what they say
about desktop parity, and hardware that LanFi cannot drive (Ekahau Sidekick,
Oscium WiPry, Wi-Spy Lucid) — the hardware blocker is already recorded as P2.1.

## Capability matrix

Legend: ✅ shipped, ◐ partial, — absent. "LanFi today" is verified against the
code and `CHANGELOG.md`, not against the marketing table.

| Capability | Who documents it | LanFi today | Verdict |
| --- | --- | --- | --- |
| Active / passive / directed scan | WiFi Explorer Pro, inSSIDer | ✅ P0.2 | parity |
| Custom column profiles and coloring rules | WiFi Explorer Pro, LanFi | ✅ 48 columns, `ColoringRule` | parity in kind, behind in depth |
| Add any decoded 802.11 field as a column | WiFi Explorer Pro (850–950 fields), LanFi | ✅ decoded-field catalogue, field-backed columns, all-fields CSV | delivered (depth grows per decoder) |
| Import another tool's scan (CSV/JSON) | WiFi Explorer Pro (AirPort Utility, Aruba Utilities, Analiti, Mobile Eye) | ✅ vendor aliases, units, frequency-only files, unmapped-column report | delivered (G4b) |
| PCAP / PCAPNG export and offline analysis | WiFi Explorer Pro 3.10, inSSIDer | ✅ | parity |
| Capture with profiles, BPF, trigger, auto-open Wireshark | Airtool 2, LanFi | ✅ (`CaptureProfile`, BSSID/delay trigger) | parity |
| Capture file rotation, size cap, frame slicing | Airtool 2, LanFi | ✅ size cap, time rotation, ring, post-capture slicing | delivered |
| Channel dwell control during capture, PSC-only 6 GHz | Airtool 2, LanFi | ✅ dwell hopping + PSC filter | delivered |
| Live capture streamed into Wireshark | Airtool 2, LanFi | ✅ tails the file into Wireshark | delivered |
| Multi-sensor / multi-adapter capture merged into one trace | Airtool 2, MetaGeek App, NetAlly | ✅ simultaneous capture across the saved sensors, merged into one pcapng with one interface per sensor | delivered (G3) |
| Remote capture from a WLAN Pi over SSH | Airtool 2, LanFi | ✅ | parity |
| Automatic sensor discovery on the LAN | Airtool 2 | ✅ Bonjour and port-22 discovery pre-fills the sensor editor; manual entry stays | delivered (G3b) |
| Cloud upload of captures | Airtool 2 (CloudShark, Packets) | — | non-goal (privacy stance) |
| Named scan snapshots, diff between two scans | inSSIDer, NetSpot, WiFi Explorer, LanFi | ✅ named snapshots + diff + CSV | delivered |
| "A new AP appeared" indicator / environment baseline | inSSIDer, NetAlly discovery diff, LanFi | ✅ baseline with one-time alert | delivered |
| Per-BSSID airtime attribution ("my network or the neighbours?") | inSSIDer, MetaGeek App, Chanalyzer, LanFi | ✅ transmitter-side airtime per BSSID + insight | delivered |
| Legacy 802.11b presence on a channel | inSSIDer, Chanalyzer, LanFi | ✅ basic-rate flag, legacy data-rate count, column + inspector | delivered |
| Client inventory with capabilities from monitor mode | Acrylic, MetaGeek App, NetAlly | ✅ captured clients + capability card from association IEs | delivered (G8) |
| RSSI "radar" to physically locate one AP or client | WiFi Lens 1.6, Acrylic | ✅ smoothed RSSI locator on the captured BSSID, labelled signal guidance | delivered (G8b, not direction finding) |
| 20+ heatmap visualisations (SNR, noise, SIR, AP count, band) | NetSpot, iBwave, NetAlly AirMapper | ✅ signal, noise, SNR, AP count, SIR, band, throughput, latency and requirement-issue layers + pass/fail overlay; not the full 20-layer set | delivered (G9) |
| User-defined pass/fail validation profiles | NetAlly AutoTest, Sidos, Ekahau, iBwave, LanFi | ✅ per-floor profile (RSSI, throughput, latency) with PDF/HTML verdict | delivered |
| Network reliability score and problem history | WiFi Lens Pro | ✅ score, grade and ranked problems over the monitor window, also in the report | delivered (G10) |
| Per-network reliability with recurrence and coverage | WiFi Lens Pro 2.x | ✅ score, coverage and observation gaps per network, with a problem that spans several days labelled recurring | delivered (G20) |
| Historical gateway-latency baseline | WiFi Lens Pro 2.x | ✅ gateway RTT sampled once a minute, stored with its link, and compared against a quiet-day median band | delivered (G21) |
| Saved problem records with evidence and follow-up | WiFi Lens Pro 2.x | ✅ problem records with evidence and a later-window follow-up | delivered (G22) |
| Structured filter query (`band:5G AND rssi:>-60`) | WiFi Lens 2.x, LanFi | ✅ query field with AND/OR, parentheses, aliases and inline errors; a flat query saves as rows | delivered (G23) |
| AP radar for one access point, with signal audio | WiFi Lens 2.x | ✅ smoothed RSSI locator with an optional pulse whose cadence follows the signal and stops when the reading is stale | delivered (G24) |
| App UI languages | WiFi Lens 7, LanFi 5 | ✅ en/de/fr/ru/zh-Hans/es/ja, 2961 keys each | delivered (G25) |
| Spectrum recording and replay | WiFi Lens Pro, Chanalyzer | ✅ bounded sweep recording, cadence replay with a scrubber, CSV export of the displayed frame | delivered (G11) |
| Continuous observation while the app is closed | WiFi Lens Pro | — (menu-bar app must run; see G12) | **not planned** (decision 2026-12-01) |
| AP placement optimisation, capacity planning, BOM | Ekahau AI Pro, Hamina, iBwave | ◐ wall-aware optimiser + bill of materials; capacity scoped to measured throughput and channel headroom (G13 decision) | partly delivered (G13), no client-count claim |
| Client roaming simulation in a plan | Hamina | ◐ predicted roaming over the walk (warning, not a device simulation) | partly delivered (G13) |
| 3D building model from CAD, auto wall detection | Ekahau, iBwave, Hamina, Sidos | ◐ multi-floor, wall materials, antenna patterns | **G14** (scoped out) |
| Wired+wireless discovery with names, VLAN, switch port path | NetAlly EtherScope nXG | ✅ bridge/VLAN/LLDP port path over SNMP v2c or v3/USM (no wired-side discovery of its own) | delivered (G15) |
| MCP / agent access to live data | 7SIGNAL, WiFi Lens, LanFi | ✅ MCP 2.0 with live actions | **ahead** |
| Menu-bar display pattern over many metrics | WiFi Signal (18 metrics) | ✅ 9-metric pattern | delivered (G16) |
| Automatic heatmap range and grey-out of unmeasured area | NetSpot 6.1 | ✅ measured 10–90th percentile range, grey cells outside every sample's confidence radius | delivered (2026-12-02) |
| AP clustering on the map when zoomed out | NetSpot 6.1 | ✅ nearby placed APs collapse into a count badge and split on zoom | delivered (2026-12-02) |
| AP names in planning mode and in reports | NetSpot 6.1 | ✅ captured AP name/SSID or `AP n`, plus an Alias column in the HTML scan table | delivered (2026-12-02) |
| Plain-language network insights (security, weak signal, overlap, busy channel) | WiFi Explorer Pro 3.11 | ✅ five insight cards per BSSID, busy channel proven from repeated BSS Load samples | delivered (2026-12-02) |
| Per-link Wi-Fi 7 multi-link detail | WiFi Explorer Pro 3.11 | ✅ link IDs and BSSIDs, plus band/channel/signal when the link BSSID is in the scan | delivered (2026-12-02) |
| Interactive browser report with clickable APs | Hamina, Link-Live | ✅ self-contained HTML + PDF; each placed AP opens on click (native `<details>`, no script) | delivered (2026-12-02) |
| BLE proximity beacons (iBeacon/Eddystone) | WiFi Explorer Pro, WiFi Lens | ✅ CoreBluetooth advertisement scan, read-only | parity |
| Zigbee network inspector | WiFi Explorer Pro, Airtool 2 (capture) | ◐ adapter identity only; no frames read | **G32** |
| Side-by-side information-element comparison | WiFi Explorer Pro 3 | ✅ decoded-field diff sheet | delivered |
| Named column profiles | WiFi Explorer Pro 3 | ✅ save, apply and delete named profiles | delivered |
| Aggregate spectrum heatmap (frequency × signal) | WiFi Lens 1.6 | ✅ PNG export from a recording | delivered |
| Markdown / plain-text report export | WiFi Lens Pro 1.6 | ✅ plain and anonymized Markdown | delivered |
| Scheduled pass/fail checks delivered to Slack, Teams, email or a webhook | NetAlly AutoTest + Link-Live, PingPlotter Cloud, Network Radar | ✅ scheduled profiles with one recorded pass/fail row and webhook (generic/Slack/Teams) or email delivery | G35 |
| Workload suitability verdict (calls, gaming, streaming) | PeakHour 6 | ✅ three workload verdicts on the dashboard | delivered |
| Cloud collaboration and shared workspaces | Link-Live, Hamina, Ekahau Cloud | — | non-goal |
| Notarized distribution | WiFi Explorer Pro, NetSpot, WiFi Signal | — | already P0.1 |

## Gaps, in priority order

Effort: S ≤ a day, M ≈ 2–4 days, L ≈ 1–2 weeks of focused work. "Testable" means
the acceptance can be checked without hardware or a GUI session.

### G1 — Capture rotation, size cap and frame slicing (P0, M)

**Evidence.** Airtool 2 documents file-size limits, file rotation and automatic
frame slicing (data-frame payloads dropped), plus a channel dwell setting and
5/6 GHz band selection including PSC-only. MetaGeek App keeps a bounded
temporary capture directory and shows free space.

**LanFi today.** `LiveCaptureView` offers 10/20/30/60 s, one channel or "auto",
BPF, a start delay and a BSSID trigger. `LiveCaptureService` runs one `tcpdump`
for the whole duration and there is no size cap, no rotation and no slicing
(grep for `snaplen`, `-C`, `-G` returns only `PassiveScanEngine`'s `-s 0`).

**Why it matters.** A 60-second full-frame capture on a busy channel is easily
hundreds of megabytes, and every serious capture tool lets the user cap it. The
dwell/`PSC-only` half is what makes a multi-channel capture reproducible instead
of "whatever macOS did".

**What ships.** A `CaptureLimits` value (max MB, rotate every N seconds, keep at
most K files, slice data frames to N bytes), mapped onto `tcpdump -C`, `-G`,
`-W` and `-s`; a channel plan with dwell and PSC-only that drives the monitor
interface through the existing `PassiveScanEngine` channel list; the sheet shows
the estimated file size before starting; the analysis pass reports which files
belong to one session so `PcapPacketIndex` reads them in order.

**Acceptance.** A 10-minute capture with a 50 MB cap produces a numbered file
series, the analysis sees all of them as one capture, and a sliced capture keeps
every management frame while data frames are truncated. Pure tests cover the
argument builder and the session/filename grouping; the run itself needs the
admin prompt and is recorded as not exercised in CI.

**Delivered 2026-11-26.** `CaptureLimits` drives `tcpdump -C` and
`CaptureFiles.mergeParts` folds `<name>1`, `<name>2`… back into the named file
before anything reads it, so the single-output contract holds. Slicing runs
after the capture in `PcapDataFrameSlicer`, which rewrites only data-frame
`incl_len` (radiotap-aware, management frames untouched) and leaves pcapng
alone. Channel dwell is applied by `CaptureChannelPlan` from the app through
`CWInterface.setWLANChannel`, the same unprivileged call the passive scan engine
uses, and `CaptureChannelRef` keeps the band so channel 5 on 6 GHz is not
confused with channel 5 on 2.4 GHz. Duration now ranges 5–600 s.

**Follow-up 2026-11-28.** The file-count ring shipped: `CaptureLimits` gained
`maxFileCount` (2, 4 or 8) and passes `tcpdump -W`, so a long session overwrites
its oldest part instead of filling the disk. A wrapped ring is not in name order,
so `CaptureFiles.orderedPartURLs` orders parts by the timestamp of their first
record and `mergeParts` streams the result into a temporary file before replacing
the named capture — the app still sees one file, in capture order. The capture
screen has the “Ring of N files” picker next to the size cap, and the choice
round-trips through capture profiles. `CapturePlanTests` covers the arguments and
`CaptureFileToolsTests` a ring whose part 0 holds the newest records.

**Time rotation delivered 2026-11-28.** “Rotate every” (1/5/15 min) adds
tcpdump `-G`; paired with the existing `-C` (an implicit 2 GB safety cap when the
user set no size), so a time-rotated capture still ends as one file. The picker
is disabled while Wireshark streams, exactly like the size cap.
`CaptureTimeRotationTests` covers the arguments, the shared size flag and the
no-rotation case. The real ring and the time rotation were not exercised here
(admin prompt and a monitor-capable adapter); tests cover the command builder,
ring ordering, part merging, slicing and the hop schedule.

**Part naming corrected 2026-11-29.** tcpdump names rotated parts differently
than the merge assumed: `-C` alone writes `file`, `file1`, … but `-C -W` writes
`file0`, `file1`, … (zero padded to the count's width, so `-W 100` writes
`file00`), read off tcpdump 4.99.1's `MakeFilename` and its manual on this Mac.
The shipped ring therefore wrote parts the merge and the readiness check never
saw. `CaptureFiles.partURLs` now scans the directory for the named file and its
digit-suffixed siblings, so both schemes are found exactly once; a single `file0`
is renamed to the named path; and `captureHasStarted` looks at every part. The
file-count picker is off while the interval rotates, because tcpdump ignores
`-W`'s count when `-C` and `-G` both rotate.

### G2 — Live capture streamed into Wireshark (P0, S/M)

**Evidence.** Airtool 2 streams packets to Wireshark while capturing (no file on
disk unless asked) and supports remote live captures the same way.

**LanFi today.** Captures are written to a file and the file is opened in
Wireshark after the run (`autoOpenWireshark`).

**Why it matters.** Troubleshooting a roam or a deauth burst is interactive: the
engineer watches frames appear, then stops. Waiting 60 s for a file breaks that
loop, and it is the last reason to keep Airtool installed next to LanFi.

**What ships.** A `mkfifo` pipe as `tcpdump -w` target, `open -a Wireshark <fifo>`
or a `wireshark -k -i <fifo>` hand-off, with the existing supervised process
handling termination. Fall back to the file path when Wireshark is absent, and
say which mode is running in the sheet.

**Acceptance.** With Wireshark installed, frames appear during the capture; on
Stop, no partial file is left behind; without Wireshark the capture still writes
a normal pcap. The pipe hand-off cannot be verified headlessly, so the test
covers the command construction and the fallback decision.

**Delivered 2026-11-26.** `WiresharkLiveStream` launches `wireshark -k -i -` and
tails the growing capture file into its stdin every 250 ms. The privileged side
is unchanged and Wireshark never runs as root. Stop writes `<capture>.stop`,
which the root shell polls once a second, so the capture ends without a second
password prompt. Streaming requires Wireshark in `/Applications` or Homebrew; the
toggle is disabled with an explanation when it is missing, and the size cap is
disabled while streaming because the stream follows one file.

Not exercised here: an actual Wireshark session (needs the admin prompt and a
capture-capable adapter). The command builder, stop path and the
streaming/rotation exclusion are covered by tests.

### G3 — Multi-sensor capture, merged and annotated (P1, L)

**Evidence.** Airtool 2 captures from several adapters or sensors at once and
merges them into one pcapng with per-frame sensor annotation; MetaGeek App
recommends three adapters; NetAlly AirMapper aggregates walk data from handhelds
into Link-Live.

**LanFi today.** `RemoteSensorService` scans one sensor at a time and
`RemoteCaptureService` captures from one sensor at a time. `RemoteSensorsView`
has no "capture on all" action, and the pcapng writer emits a single interface
block.

**Why it matters.** One radio cannot see all channels at once. Multi-channel
capture is the difference between "we missed the roam" and "we caught it", and
LanFi already has the SSH transport, the sensor store and the supervised command
runner.

**What ships.** (a) A multi-interface pcapng writer: one IDB per sensor with an
`if_name`/`if_description` option, packets written with the matching interface
ID; (b) a sequential or parallel capture plan across saved sensors, merged on
completion; (c) the analysis pass surfaces the sensor name per client/deauth
event; (d) failure of one sensor does not discard the others.

**Blocked part.** Five or more simultaneous high-rate captures over one SSH
connection benefit from the privileged helper (P4.1) and are not promised here.

**Acceptance.** Two local pcapng fixtures with different interface blocks merge
into one file that Wireshark and `PcapAnalyzer` both read, with the sensor name
preserved on every packet; a missing sensor is reported as a partial result.

**Delivered 2026-11-27.** `PcapFile` (in `LanFiCore`) reads classic pcap in both
byte orders and both timestamp resolutions, and `PcapMerge` writes one pcapng
section with an interface description block per source — `if_name` is the
sensor name, `if_description` its `user@host` — and enhanced packet blocks that
keep each packet on its own interface id. Packets are sorted by timestamp
across sources, and `MergedCapture` keeps the sensor name per packet index so
later analysis can attribute a frame. `MultiSensorCaptureService` runs the
authorized ssh capture for each saved sensor in turn, parses and merges the
results into one file, and reports a sensor that failed without throwing the
others away; the **Capture on all sensors** sheet exposes the interface,
duration, monitor mode and BPF filter, then names the frames and the sensors in
the merged file.

Attribution followed on the same day: `PcapPacketIndex` reads `if_name` from
every interface block and carries it with each packet, so `PcapAnalyzer` keeps
the sensor set on a beacon, a client and a BSSID's management counters. Beacons
merge by BSSID and keep every sensor that heard them, the Clients sheet and the
Management-frames table show a Sensors column, a deauth finding names the
radio that saw the frame, and CSV/JSON exports include the names. The two
hand-written pcap/pcapng packet readers were replaced by the shared index, which
was also adapted to 27 shared UI strings and a `scripts/localization_audit.py`
report of the strings that still lack a catalogue entry.

**Parallel capture delivered 2026-11-29.** Captures now run at the same time
instead of one after another: `MultiSensorCaptureService` starts every sensor in
its own task inside one task group, so a walk covers all radios in the time of a
single capture. Each sensor has an overall deadline (its duration plus a 120 s
handshake allowance unless the caller passes one); a sensor past it is
cancelled, and `SupervisedCommand` now stops its child when its task is
cancelled, so a stuck ssh does not outlive the deadline. The merge reads the
results in configured sensor order, never in completion order, so interface ids
and packet order stay deterministic, and a failed or timed-out sensor is
reported next to the merged frames from the rest.
`MultiSensorParallelCaptureTests` holds three 0.35 s fake captures under 0.9 s
and checks the deadline path, the reversed-completion merge order, one failing
sensor and the all-failed case; `RemoteCaptureSupervisionTests` covers a
cancelled command stopping its child.

**G3b delivered 2026-11-29 — sensors are discovered, not typed.** The Remote
Sensors sheet has a discovery button: `SensorDiscoveryService` runs the LAN
scanner's ARP/ICMP/Bonjour passes with only port 22 probed, keeps the hosts that
answer SSH or advertise `_ssh._tcp`, and orders them by address, using the name
Bonjour or reverse DNS published. Picking one opens the existing editor
pre-filled with name, host and port — and the `wlanpi` account when the device
names itself so — so the user confirms the sensor rather than retyping its
address. Nothing is saved from the list, and the plus button still adds a sensor
by hand for a host that never answers discovery. `SensorDiscoveryTests` covers
the SSH filter, the Bonjour-only case, the WLAN Pi account hint, the exclusion
of this Mac and the address order.

Not delivered: five or more simultaneous high-rate ssh captures still want the
privileged helper (P4.1); a deauth burst is still counted per BSSID across the
whole merged file, so the sensor column says who saw it but not which radio saw
which individual frame; and the merged trace is not opened automatically after
it is written. No real sensor was captured here — the broadcaster state machine and
the reader/writer are covered by `LanFiCoreTests.PcapMergeTests` and
`Tests/MultiSensorMergeTests`, which merge two synthetic beacon captures and
check that `PcapAnalyzer` reads every BSSID back.

### G4 — Decoded-field catalogue (P1, M)

**Evidence.** WiFi Explorer Pro 3 advertises more than 850 (App Store) to 950
(marketing) fields, all selectable as columns; CSV export includes them.

**LanFi today.** 48 `ColumnId` cases plus an information-element table and
protocol blocks. Many decoded values (RNR neighbours, MLO links, WFA
capabilities, per-IE vendor data) exist in the inspector but cannot become a
column, a CSV field or a report row.

**Why it matters.** This is the most-cited reason to buy the paid scanner, and
LanFi has already done the expensive part: the decoder. The missing piece is a
field catalogue and a column backed by it.

**What ships.** A `DecodedField` model (key, label, group, value, unit) produced
from a `NetworkModel`; a `FieldCatalog` listing every field with a search box;
one dynamic column kind that renders a chosen field and one "export all fields"
CSV mode; the same catalogue feeds the report and MCP.

**Acceptance.** A network with RNR, MLO and vendor IEs exposes those values as
selectable fields; a CSV export contains one column per selected field; the
catalogue is unit-tested for stable keys and empty values.

**G4 delivered 2026-11-26.** `DecodedFieldCatalog` turns a `NetworkModel` into
stable-keyed fields (`radio.frequency`, `cap.basicrates`, `security.pmf`,
`sixghz.powermode`, `mlo.apmld`, `mlo.links`, `ie.element.221.0`, plus IE count,
country IE channels and every vendor IE), and a field exists only when the value
does. The “Decoded Fields” window searches them, shows the key and value, and
promotes one to a real table column (`field:<key>`), which renders through the
same cell path and the normal CSV export. “Export CSV (All Decoded Fields)…”
writes the union of keys with aligned empty cells. Covered by
`Tests/DecodedFieldTests`.

**MCP delivered 2026-11-28.** `lanfi_decoded_fields` serves the same catalogue
over MCP: filter by SSID/BSSID, narrow to a group (`radio`, `capabilities`,
`security`, `sixGHz`, `mlo`, `informationElements`), or ask for one stable key
and get `present` plus the value per network. It reads the live snapshot or an
exported scan, like the other scan tools.

**Report and sorting delivered 2026-11-28.** The combined HTML report now
carries a “Decoded fields” table (strongest 30 networks, capped at 400 rows) with
SSID, BSSID, stable key, label and value. A promoted field column is a first
class sort key: it appears in the sort menu, survives relaunch, and sorts
numerically when the value starts with a number and alphabetically otherwise
(`DecodedFieldOrdering`, covered by `DecodedFieldOrderingTests`).

**Field sort unified 2026-11-29.** A `field:<key>` key now goes through
`NetworkSorter`, the same path as a built-in column: one `ComparisonResult` per
key (`NetworkColumnFormatter.comparison` for columns, `DecodedFieldOrdering` for
fields), one direction flip and one id tie-break. Clicking the header, the sort
menu and a restored sort key therefore behave identically for both kinds, and a
key that no longer resolves leaves the table order alone. `NetworkSorterTests`
covers numeric vs text fields, missing values at one end, id ties, a built-in
column and an unknown key.

Not delivered: field depth still grows only as fast as the decoder — this
closes the mechanism, not WiFi Explorer's 850-field count.

**G4b (S).** Extend `GenericScanImporter` header aliases to the foreign CSV
columns named by WiFi Explorer Pro (Aruba Utilities, AirPort Utility, Analiti,
Mobile Eye) and report unmapped columns instead of silently dropping them.

**G4b delivered 2026-11-26.** Headers are normalised (case, underscores, BOM,
extra spaces) and matched against an alias table for all four vendor exports;
cells may carry units (`-52 dBm`, `80 MHz`, `36 (5 GHz)`); a frequency-only file
derives the channel and band (2412 → ch 1, 5180 → ch 36, 5955 → ch 1 on 6 GHz).
`loadDetailed` returns the imported networks plus the columns or JSON keys that
matched nothing, and both the file and URL import paths show them in an
informational alert instead of a silent drop. Tests cover vendor headers, units,
underscored headers, frequency derivation, unusable files and JSON row keys.

### G5 — Named snapshots and scan diff (P0, S)

**Evidence.** inSSIDer stores snapshots and benchmarks networks over time;
NetSpot keeps up to 50 snapshots per zone; WiFi Explorer supports side-by-side
comparison of two networks.

**LanFi today.** `MonitorViewModel` keeps a rolling 180-sample window with
before/after comparison, and sessions can be saved. There is no *named* scan
snapshot that can be diffed later, and no "what changed since last Tuesday" view.

**Why it matters.** Every real troubleshooting story is comparative: after an AP
firmware update, after a channel change, before/after adding a mesh node. A
snapshot + diff is the cheapest way to make the existing history and analyzer
data answer that.

**What ships.** `ScanSnapshot` (timestamp, label, note, networks with their key
metrics) saved from the Data menu; a diff view listing added/removed BSSIDs and
changed channel/width/security/RSSI; CSV export of the diff.

**Acceptance.** Two snapshots taken around a channel change produce one added
row, one removed row and one changed row, and importing a snapshot restores the
table without a live scan.

**Delivered 2026-11-26.** `ScanSnapshot` keeps BSSID, SSID, band, channel,
width, security, signal, vendor and generation; `ScanSnapshotStore` writes
`scan-snapshots.json` in Application Support (same pattern as GPS trips). The
“Scan Snapshots” window (Data menu → Compare Snapshots…) picks A and B,
shows added/removed/changed with a 10 dBm signal threshold so ±3 dBm scan noise
does not bury real changes, and exports the diff to CSV. Saving from the menu
posts a notification that refreshes an already open window.

**Snapshot restore delivered 2026-11-28.** “Open in table” in the snapshot
window loads A or B through `ScanSnapshotBuilder.networks(from:)` and the normal
session path, filling only the metrics a snapshot stores (band, channel, width,
security, signal, vendor, generation) and leaving undecoded fields empty.
`ScanSnapshotRestoreTests` covers the mapping and the unknown-label fallback.

**Diff verdict delivered 2026-11-29.** The diff no longer just lists rows:
`ScanDiffVerdict` in `LanFiCore` classifies each change as expected, worth a
look, or unexpected, and the snapshot window prints the verdict above the list
with unexpected findings first. A planner's own edits are expected — a channel
move, a wider channel, stronger security, a stronger signal. A bandwidth
narrowing, a radio-generation swap, an SSID rename or a newly appeared radio is
worth a look. Weaker security, an AP that stopped broadcasting and a signal that
fell by the diff's own 10 dBm threshold are unexpected. Security strength is
ranked WPA3 > WPA2 > WPA > WEP > open, and an unknown label counts as open so a
rename can never look like a hardening. The rules carry no user-facing text, so
`ScanDiffVerdictTests` asserts kinds and severities, not wording.

Not delivered: the verdict is a rule set, not a baseline of what the network is
supposed to look like; a change somebody expected but LanFi cannot know about
(for example a planned AP replacement) still reads as a finding. The window was
not opened in a GUI session here; the diff, verdict, store and restore are
covered by `Tests/ScanSnapshotDiffTests`, `ScanDiffVerdictTests` and
`ScanSnapshotRestoreTests`.

### G6 — Environment baseline and "new AP appeared" alert (P0, S)

**Evidence.** inSSIDer flags a new AP entering the environment; NetAlly's
Discovery Difference highlights changes as a security signal; Acrylic keeps a
device inventory with names.

**LanFi today.** Security Watch covers evil twins, downgrades, randomized BSSIDs
and deauth bursts from captures. A *new* BSSID that is not an evil twin is
silent, even though it may be a neighbour's new router or an unauthorized AP.

**Why it matters.** It is a one-line extension of a feature LanFi already owns,
and it turns the security screen into something that notices change rather than
only badness.

**What ships.** A persisted baseline set of BSSIDs (first run seeds it), a
`MonitorEventKind.newAccessPoint` event with a toggle and cooldown, and a
Security Watch card listing "new since baseline" with vendor, channel, signal
and first-seen time.

**Acceptance.** A seeded baseline plus a scan containing one new BSSID produces
exactly one event and one notification; restarting the app does not re-announce
the same BSSID.

**Delivered 2026-11-26.** `NetworkBaselineService` seeds on the first scan
silently, then stores unseen BSSIDs in a persisted `pending` list and posts one
aggregated `MonitorEventKind.newAccessPoint` event per scan — one banner per
scan instead of one per BSSID, because the alert policy allows one per kind per
cooldown. Security Watch gained a “New since baseline” card with known/pending
counts, up to six entries with Show, Accept all as known and Reset baseline.
The alert has its own toggle in Monitor alerts; the baseline lives in
`network-baseline.json`. Covered by `Tests/NetworkBaselineTests` (seed, one-time
report, accept, reset, relaunch, dedupe, hidden SSID).

Limitation: the baseline is not per-location, so a laptop that moves between
sites will report the other site's APs until Reset; the card says so. The banner
itself was not observed in a GUI session here.

### G7 — Airtime attribution and legacy-rate detection (P1, M)

**Evidence.** inSSIDer and the MetaGeek App break channel utilization down into
"my network vs. neighbours", rank BSSIDs and clients by airtime, and flag
`Legacy Present` (an 802.11b device on the channel). Chanalyzer adds non-Wi-Fi
duty cycle from a spectrum adapter.

**LanFi today.** `ClientAnalytics` computes per-client airtime and retries from a
capture; `NetworkModel.beaconAirtime` covers beacon overhead; the live scan
shows reported channel utilization. There is no per-BSSID airtime share from a
capture and no legacy-rate detector at all.

**Why it matters.** "Utilization is 70%" is not actionable; "68% of it is the
neighbour's BSSID, and one 802.11b printer drags the channel to 1 Mbps basic
rates" is. The capture pass already parses every frame, so the data is on hand.

**What ships.** (a) Per-BSSID transmitted airtime and frame counts aggregated in
`PcapAnalyzer`, exposed as a "Channel airtime" table sorted by share; (b) a
legacy detector: a BSSID advertising only 1/2/5.5/11 Mbps basic rates, or a
directed data frame at a 1–11 Mbps rate, flagged in the scan table, the
inspector and the survey report; (c) the two feed one insight in Client
Analytics.

**Acceptance.** A fixture capture with two BSSIDs attributes airtime shares that
sum to 100% (± rounding); a beacon with only 802.11b basic rates raises the
legacy flag, and a mixed-mode beacon does not.

**Delivered 2026-11-26.** `PcapAnalyzer.channelAirtime` attributes every frame to
its transmitting BSSID using Duration/ID and ranks the result; the radiotap Rate
field (now parsed, 500 kbit/s units) marks directed data frames at 1–11 Mbit/s.
`ChannelAirtimeEntry` carries frames, airtime, data frames, legacy frames and a
share; `LegacyWiFiDetector` flags a network whose basic rates are all 802.11b.
Client Analytics gained a Channel airtime table with a legacy marker plus two
insights (busiest BSSID share, legacy frames), the scan table gained a “Legacy
802.11b” column with a sort comparator, and the inspector shows the flag in
Technical Specs. Covered by `Tests/ChannelAirtimeTests`.

**Survey flag delivered 2026-11-28.** A survey point now records whether its
BSSID advertised only 802.11b basic rates at capture time (`legacyOnly`), and
the combined report prints how many of a survey's samples were taken on such a
BSSID even when their RSSI passes. Covered by `CombinedReportTests`.

Not delivered: airtime here is the reserved Duration/ID sum, not measured
time-on-air — it is an estimate that ranks BSSIDs correctly, not a replacement
for a spectrum analyzer.

### G8 — Client inventory and RSSI locator (P1, M)

**Evidence.** Acrylic shows clients with a "radar" view for locating a device;
MetaGeek App lists associated and unassociated clients with capabilities and
follows a client across channels; WiFi Lens 1.6 ships AP Radar with an optional
audio pulse that follows RSSI.

**LanFi today.** Captured clients are listed with retries and airtime, and the
Roaming Test tracks the Mac's own transitions. There is no per-client capability
view and no way to walk toward a device.

**Why it matters.** "Which client is that, and where is it?" is a daily
question in offices, and LanFi is one screen away from it.

**What ships.** (a) A client detail sheet from the capture: PHY capabilities from
the association/beacon IEs, first/last seen, frames, retries, airtime, BSSID;
(b) a locator mode that samples one BSSID or client at 4 Hz and shows a large
RSSI readout with an optional ping tone, explicitly labelled "signal guidance,
not direction finding" (WiFi Lens makes the same disclaimer).

**Acceptance.** The locator's sampler is unit-tested for smoothing and for the
signal-lost state; the client sheet renders from a fixture capture. The audio
and the walk are GUI checks and stay unverified in CI.

**Delivered 2026-11-26.** `ClientCapabilitySummary` (in `LanFiCore`) decodes
the association/reassociation request body — supported rates, HT/VHT presence and
stream counts, HE/EHT extension elements, 802.11r and RSN MFPC — and falls back
to the AP beacon, labelled as a fallback, when the capture has no association
frames. `PcapAnalyzer` attaches the summary and first/last-seen timestamps to
`CapturedClient`; Client Analytics opens `ClientDetailView` from a row or its
info button. `SignalLocator` (also `LanFiCore`) is an EMA plus a windowed
least-squares trend and a signal-lost timer; the sheet feeds it from CoreWLAN
scans of the client's BSSID at up to 4 Hz (a scan decides the real cadence),
draws a sparkline, and offers an optional “Tink” ping when the smoothed value
rises by 3 dBm. Covered by `LanFiCoreTests.ClientSignalCoreTests` and
`Tests/ClientCapabilityCaptureTests`; the walk, the audio and the on-screen card
are GUI checks and remain unverified. The locator follows the AP, not the
client's own transmitter, because macOS only exposes per-client RSSI during a
privileged monitor capture — the sheet says so instead of implying direction
finding.

### G9 — Survey visualisations and pass/fail validation (P1, M)

**Evidence.** NetSpot ships 20+ visualisations (SNR, signal, noise, SIR, AP
count, band coverage, interference, throughput, latency, issues); NetAlly
AutoTest applies profiles and produces pass/fail; Sidos and iBwave validate
against user-defined requirements; Ekahau and Hamina produce compliance reports.

**LanFi today.** Survey points carry RSSI, SNR, noise, download and latency, and
the heatmap/report render a subset. There is no requirement profile, so a report
describes but never judges.

**Why it matters.** A handover document that says "coverage is 78%" invites an
argument; one that says "12 of 340 sampled cells fail the −67 dBm / 25 dB SNR
requirement, all on the east stairwell" ends it. This is also the cheapest way
to look more professional than the paid tools on the one artefact the customer
keeps.

**What ships.** `SurveyRequirement` (min RSSI, min SNR, max noise, min
throughput, max latency, per band), a pass/fail overlay on the measured heatmap
and a per-floor summary (pass %, failing cells, worst area), the same verdicts
in the HTML/PDF report, and a default profile that is off until chosen.

**Acceptance.** Two synthetic sample sets, one above and one below the
thresholds, produce the expected pass percentage and failing-cell list; the
report contains the verdict and the requirement values; no requirement is
invented when the user has not set one.

**Delivered 2026-11-26.** `SurveyRequirement` (min RSSI, optional min download,
optional max latency) is stored in `SurveyProject` so it travels with the floor
and saves with the survey; it decodes as off for older files and is off until
the user enables it. `SurveyValidator` returns a pure report: pass percentage,
failing points with their reasons, the unmeasured count, and the worst 3×3 area
("south-east area"). The survey plan rings failing points in red, the inspector
has a Pass/fail card with the thresholds and the verdict, and both the PDF page
and the combined HTML report print the requirement and the verdict. Covered by
`Tests/SurveyValidationTests`.

**Per-band floors delivered 2026-11-28.** A survey point now records the band it
was taken on (`SurveySample.band`, optional so older files decode), and
`SurveyRequirement` carries optional `minRSSIByBand` floors that fall back to the
general value, print in the requirement summary, and are edited per band in the
Pass/fail card. `SurveyValidator` applies the floor for the point's band; a file
without the new keys still decodes. Covered by `SurveyTests`.

**SNR criterion delivered 2026-11-28.** A point records the noise floor it was
taken at (`SurveySample.noiseDbm`), and `SurveyRequirement.minSNR` judges
RSSI − noise; a point without a noise floor is counted as unmeasured instead of
failing, and the card says how many those are. Covered by `SurveyTests`.

**Extra layers delivered 2026-11-29.** The plan can now paint five readings
instead of one (`SurveyHeatLayer`): signal, noise floor and SNR from the walk,
and AP count and interference (SIR) from the placed APs. Noise and SNR
interpolate the walking points only and deliberately skip wall loss — a noise
floor does not drop behind a wall — and a point without a recorded floor has no
SNR dot instead of an invented one. AP count counts radios at or above −70 dBm;
interference is serving power over the sum of the others, capped at 40 dB, with
one AP meaning a clean 40. The legend prints the layer's own unit, says whether
the layer comes from survey points or placed APs, and builds a measured window
without the dBm clamp for SNR. `SurveyHeatLayerTests` covers the measured
values, the no-wall-loss interpolation, the count threshold, the interference
maths and the grids; `HeatPaletteScaleTests` the unclamped window.

**Band and throughput layers delivered 2026-12-02.** The picker now has seven
readings. Band is categorical: its cells hold a `WiFiBand` raw value and paint
one of four fixed colours (2.4 GHz blue, 5 GHz green, 6 GHz purple, unnamed
grey) with a swatch legend in place of the ramp. Predictive mode paints the
strongest placed AP's band; a measured walk paints the band recorded at the
nearest survey point, picked in plan metres so a stretched plan does not bias
the choice — bands are never interpolated into an invented 5.5 GHz. Throughput
uses only points where the user ran a throughput test and interpolates
`downloadMbps` without wall loss (a rate does not halve behind drywall); in
predictive mode the layer is empty because LanFi does not derive a rate from a
signal level. `SurveyHeatLayerTests` covers the categorical mapping, the
strongest-AP and nearest-point grids and the measured-only throughput grid.

**Latency and issue layers delivered 2026-12-07.** The picker now has nine
readings. Latency is measured-only like throughput and interpolates without
wall loss (a network delay is not an RF level), and it is empty in predictive
mode because an AP placement cannot predict a round trip. Issues is one bit per
point: the nearest survey point is judged against the enabled
`SurveyRequirement` through `SurveyValidator.judge`, the helper the Pass/fail
card and report already use, so the layer and the verdict cannot disagree. It
is painted from the nearest point rather than interpolated, because a blended
pass/fail zone would be an invented "half an issue", and it stays empty with a
legend hint until a requirement is enabled. `SurveyHeatLayerTests` covers the
latency values, the predictive emptiness, the interpolation range and the
requirement mapping.

Still open: interference
exists only as a prediction — a walk records the serving level, not the
neighbours. The picker, the coloured dots and the legend were not viewed in a
GUI session here.

### G10 — Reliability score and problem history (P2, S/M)

**Evidence.** WiFi Lens Pro rates a network's reliability over a chosen period
from recorded evidence and lists detected problems with the time they occurred,
including "insufficient observation" periods.

**LanFi today.** The monitor stores samples and events with statistics and a
comparison; the user still has to read a timeline to answer "was last week bad?".

**What ships.** A pure `ReliabilityAssessment` over stored monitor data: scoring
by disconnects, roams, weak-signal time, retry/airtime warnings and coverage
gaps, with explicit "not enough data" below a sample threshold, plus a
problem list with time ranges. Surfaced as a Monitor card and in the report.

**Acceptance.** Fixtures for a clean day, a flapping day and a sparse day
produce high / low / insufficient verdicts; the score is deterministic.

**Delivered 2026-11-27.** `ReliabilityAssessor` (in `LanFiCore`) turns monitor
samples and the events that cost reliability into a verdict: a score from 100
with every category capped, a grade, the average RSSI, the weak-signal share and
a ranked problem list with counts and first/last timestamps. A successful roam,
reconnecting and a new neighbour cost nothing; nine or fewer samples, or less
than five minutes, report “not enough data” instead of a low score. The Wi-Fi
Monitor shows it as a card above the comparison row, and the combined report
(HTML and therefore PDF) has a Reliability section with the same verdict and
problem table. Covered by `LanFiCoreTests.ReliabilityTests` (clean, flapping,
sparse, empty, deterministic and ordering fixtures) and
`Tests/MonitorReliabilityTests` (event mapping, summary, report HTML).

**Follow-up 2026-11-28.** The window now reports its own holes:
`ReliabilityAssessor` measures gaps longer than both two minutes and five times
the usual sample interval, exposes them as `gaps`, `unobservedSeconds` and
`coverage`, and refuses a verdict below 50 % coverage — a closed app or a
sleeping Mac is “insufficient observation”, not a quiet, healthy day. The
Monitor card says how long LanFi did not observe, the report's reliability line
carries the same note, and `LanFiCoreTests.ReliabilityTests` covers a real gap,
a mostly-empty window and an evenly sampled one.

**Retention delivered 2026-11-28.** A week is now the default retention
(`MonitorRetention.defaultRetention`), with the existing 15-minute sample cadence
for that window, so the score and its gaps cover a week without the user having
to change the picker first. The card was not viewed in a GUI session here.

### G11 — Spectrum recording and replay (P2, S/M)

**Evidence.** WiFi Lens Pro records spectrum changes for a selected AP and
replays them; Chanalyzer keeps waterfall history; WiFi Explorer overlays RF and
Wi-Fi data in one window.

**LanFi today.** RF Explorer sweeps are live, Chanalyzer CSV is imported, remote
sweeps are fetched once. Nothing is recorded over time.

**What ships.** A bounded sweep recording (frequency/dBm frames with timestamps)
written next to the capture folder, a scrubber to replay it against the Wi-Fi
table, and export to the existing CSV format. Same privacy rule as captures:
local file only.

**Acceptance.** A recorded 60 s sweep replays at the recorded cadence and the
waterfall matches the source frames; a truncated recording is rejected with a
message.

**Delivered 2026-11-28.** `SpectrumRecording` stores each RF Explorer sweep with
its offset from the recording start, trimmed to 3600 frames and 1200 seconds
(oldest frames dropped; either limit is a hard stop for a live recording).
Frames are written as one `.lanfispectrum` JSON file in
`~/Library/Application Support/LanFi/spectrum-recordings` by
`SpectrumRecordingStore` — the same local-only rule as captures. The hardware
spectrum window gained Record/Stop, Save Recording… and Open Recording…, and a
replay bar with a scrubber and a play button that advances at the recording's
median frame gap, so a 60 s recording replays in 60 s and the trace, peak marker
and interferer strip follow the frame under the playhead; Live returns to the
analyzer and Export CSV writes the displayed frame in the existing
`frequency,dbm` layout. `SpectrumRecording.decode` rejects an empty or truncated
file, a newer format version and frames without a usable grid, with a message in
the replay bar.

**Waterfall image delivered 2026-11-28.** “Export waterfall…” in the replay bar
writes the whole recording as one PNG, newest sweep at the top, with the
recording's own frequency span and the survey heat ramp scaled to its measured
values; a long capture is sampled down to 600 rows. `SpectrumWaterfallTests`
covers the image dimensions, the row cap and the empty-recording error.

Not delivered: no long-term history (the recording is bounded on purpose), no
A/B of two recordings, and wifi networks are not overlaid on the replayed trace
beyond the existing channel guides. The replay bar was not viewed in a GUI
session here.

### G12 — Observation while the app is closed (not planned — decision 2026-12-01)

WiFi Lens Pro optionally keeps observing after the app quits. **LanFi will not do
this.** It is closed as a decision, not left blocked on the helper, so the
backlog stops implying that work remains.

**Why not.**

- **It needs the thing this app promises not to have.** Observations behind a
  quit process must run outside the app: a `LaunchAgent`/`SMAppService` agent,
  and for monitor-mode capture or any admin-level read, the privileged helper of
  P4.1. LanFi tells users it ships no root helper and installs no packet filter
  (`Views/Toolkit/ConnectionRulesView.swift`, already translated into five
  languages). A root daemon that outlives the UI would make that sentence false.
- **It cannot be shipped or tested from here.** The distribution build is ad-hoc
  signed by default (`build.sh`); a privileged agent wants a Developer ID
  identity, hardened runtime and notarization, and CI has neither the identity
  nor a monitor-capable adapter to prove the agent captures anything.
- **The value is small next to the risk.** LanFi is a menu-bar app: closing the
  window keeps observing, the login item starts it at login, and the reliability
  score already reports the holes it did not see (`coverage`,
  "insufficient observation"). What G12 would add on top is only the case "the
  user quit the app", at the cost of a permanently running root surface and a
  security review the project cannot staff.
- **The competitor's version is not free either.** WiFi Lens Pro's notes say its
  observation pauses when the Mac sleeps, so even there it is an agent with the
  same permission problem, not a magic background counter.

**What covers the need today.** Menu-bar operation with the window closed, the
“Launch LanFi at login” item, monitor retention (a week by default) and the
gap-aware reliability verdict. Nothing in the UI promises observation after a
quit, so no screen needs a retraction.

**Revisit only if both are true:** LanFi ships notarized Developer ID builds
(P0.1), and a paying use case needs evidence from hours when the app was quit.
Even then the first version would be an *unprivileged* scan-only agent — no
monitor-mode capture, no helper, no packet filter — so the privacy statement
survives.

### G13 — Design depth: optimiser, capacity, BOM, roaming simulation (P2, L)

**Evidence.** Ekahau AI Pro auto-places APs and runs a channel planner; iBwave
models capacity, cable and a bill of materials from a 40k-part library; Hamina
simulates client roaming on the plan and commissions APs from inventory.

**LanFi today.** Predictive AP placement, wall materials, antenna patterns,
multi-floor, cutouts and calibration from samples. No optimiser, no capacity or
throughput demand model, no BOM, no roaming simulation.

**Why it is P2.** Each of these is a product of its own, and the current
predictor is honest precisely because it does not pretend to model capacity. The
narrow slice worth taking later is **roaming simulation on the plan** (reusing
`RoamProbeAnalyzer`'s rules against predicted RSSI), which shipped on 2026-11-28,
and a **capacity model** restricted to what LanFi actually measures — see the
decision below, which replaced the earlier “clients × demand vs. airtime per AP”
idea.

**Roaming simulation delivered 2026-11-28.** `RoamingSimulator` walks the
recorded points in time order, predicts every placed AP's level at each one, lets
a virtual client roam only when the better AP wins by a 5 dB margin, and reports
roams, sticky points (a weak AP kept while a strong one exists) and weak points.
The Pass/fail card and the combined report print the line with a “prediction, not
a device simulation” note. `RoamingSimulationTests` covers a one-roam walk, the
no-placed-APs case and a weak point.

**Capacity estimate removed 2026-11-29.** A card that shipped for one day turned
an advertised PHY table into “≈ N clients” through a 55 % airtime factor and a
user-set target — two invented numbers under a result a planner would quote. The
PHY rates themselves are standard, but the efficiency and the per-client target
were not measurable from anything LanFi collects, so the card was deleted rather
than dressed up. The roaming simulation stays because it only replays the
survey's own propagation model and reports prediction counts. A real capacity
model remains product-sized and unscheduled.

**Capacity: which inputs we trust (decision 2026-12-01).** A capacity model is
only worth shipping if every input is either measured here or explicitly marked
as reported by someone else. Audited against the code, the inputs split three
ways:

| Input | Source | Verdict |
| --- | --- | --- |
| RSSI, SNR, noise floor, band per survey point | `SurveySample`, measured by CoreWLAN at a known spot | **measured** — usable inside the walk's own range |
| Achieved download and latency per survey point | one `networkQuality` run attached to the point (`SurveyViewModel.measure`) | **measured** — the only throughput truth LanFi has |
| Speed-test history per SSID | `SpeedTestHistory`, same transport | **measured**, but tied to one Mac's adapter and one WAN |
| Airtime per BSSID and per client, retry counts | capture pass, Duration/ID and the Retry bit | **estimated** — already labelled an estimate; ranks correctly, is not time-on-air |
| Beacon airtime / SSID overhead | beacon interval × rate (`NetworkModel.beaconAirtime`) | **estimated** — arithmetic on advertised values |
| Station count and channel utilisation | BSS Load element, decoded (`InformationElementParser.parseBssLoad`) | **reported by the AP** — often absent, frequently stale, vendor-defined. Shown as a column, never used in arithmetic |
| Advertised PHY rates, width, streams | beacons | **advertised** — a ceiling, not a rate anyone gets |
| Per-client demand, SSID count per AP, clients per AP | nothing | **invented** — this is what the deleted 2026-11-29 card guessed at with a 55 % factor |

So the model that can be defended is not “how many clients fit”, it is two
measurements turned into a plan:

- **Scope A — throughput coverage (recommended).** Build a measured curve of
  achieved Mbps against RSSI per band from the user's own survey points and
  speed tests; predict achievable throughput in every planned cell from the
existing 3D predictor and grade it against the requirement that already exists
  (`SurveyRequirement.minThroughputMbps`). Refusals are part of the feature: no
  curve below 12 measured pairs or 25 dB of measured spread, no prediction
  outside the measured RSSI range, and the report states the range, the band and
  that the numbers come from one adapter on one network.
- **Scope B — channel headroom (optional).** From a capture, report how much of
  the channel is already consumed (per-BSSID airtime, retries, beacon overhead)
  and what is left for more measured traffic — a statement about the channel,
  not about a headcount.

Not planned, whatever the marketing pressure: “≈ N clients per AP”, vendor
capacity ratings without a cited source, and airtime-efficiency factors. A
reviewer can check scope A against a walk they took themselves; nobody can check
the other three.

**AP optimiser and bill of materials delivered 2026-11-29.**
`SurveyPlacementOptimizer` scores candidate mount points with the same 3D
predictor the heatmap uses — walls, obstacles, cutouts, antenna patterns and
transmit power — and greedily adds the spot that brings the most cells to the
target until the floor passes or the AP budget is spent, then reports coverage,
the worst cell and why it stopped. It never mounts an AP inside a cutout or on a
wall: a prediction segment that starts on a wall reads as not crossing it, which
would otherwise hand that AP free penetration. The Survey planning sheet offers
“Optimise placement” next to the free-space grid and applies the layout with each
AP's band, channel, pattern and power. `SurveyBillOfMaterials` turns any layout
into purchase lines grouped by band, channel, pattern and power with a total,
printed under the prediction. `SurveyPlacementOptimizerTests` and
`BillOfMaterialsTests` cover the open room, a 60 dB wall, a cutout, an
impossible target, the AP budget and the grouping.

### G14 — 3D model and CAD import (not scheduled)

Hamina, iBwave, Ekahau and Sidos build 3D models, often with AI wall detection
from a floor plan. LanFi accepts a raster floor plan, draws walls by hand and
models floors with a fixed inter-floor loss. A DWG/DXF/IFC pipeline plus a
3D propagation engine is a different product; the first plan already scoped the
3D view to visualisation, and that is where it stays.

### G15 — Discovery depth: VLAN, switch port path, authorization (P1, M)

**Evidence.** NetAlly EtherScope nXG discovers devices across VLANs and SSIDs,
correlates wired and wireless results, shows the switch/router path to a device,
detects duplicate IPs and congested ports, and supports batch authorization and
discovery-difference audits, enriched from SNMP MIBs.

**LanFi today.** LAN Scanner does ARP/ICMP/TCP, Bonjour/SSDP names, OUI vendors,
open ports and Network Guard; `RouterPollingService` performs one SNMP v2c GET of
standard interface counters. No bridge/port mapping, no VLAN, no device-type
classification, no baseline diff of the device list.

**Why it matters.** "Who is on my network and where is it plugged in?" is the
question that makes an analyzer useful to IT rather than to a Wi-Fi hobbyist,
and LanFi already has the SNMP subset, the ARP table and the Bonjour parser.

**What ships.** (a) SNMP `BRIDGE-MIB` dot1dTpFdbTable / Q-BRIDGE walk to map a
MAC to a bridge port and, where `LLDP-MIB` answers, to the neighbouring switch;
(b) VLAN IDs from the same walk; (c) a device baseline with "new device since"
and an authorization flag, feeding the existing notification rules; (d) a
device-type label from Bonjour service type, OUI and open ports, marked as
inferred.

**Acceptance.** Recorded SNMP responses map a MAC to a port and VLAN; the
baseline diff reports one new and one missing device; the classifier's labels
are stable and marked inferred in the UI.

**Delivered 2026-11-27.** `BridgeMIB` (in `LanFiCore`) decodes a recorded
BRIDGE-MIB/Q-BRIDGE walk into MAC → bridge port → ifIndex/ifDescr → VLAN, using
`dot1dTpFdbPort`, `dot1qTpFdbPort` and `dot1qVlanFdbId`; a VLAN row replaces the
plain row for the same MAC, and a missing VLAN table leaves the VLAN nil instead
of assuming VLAN 1. `LLDP` decodes `lldpRemTable` into one neighbour per local
port. `SNMPClient` gained a bounded GETNEXT walk (`SNMPBER.getNextRequest`,
ordered variable bindings, `endOfMibView`, a row cap, and a mid-table timeout
that returns the rows already received), and the LAN scanner's inspector opens a
**Switch port lookup** sheet that reads those tables and shows the selected
MAC's port, VLAN and uplink. `DeviceRoleClassifier` labels a device from its
advertised role, services, open ports and vendor/hostname, and the inspector
marks a derived kind as inferred. `DeviceInventoryEvaluator` keeps first/last
seen and an authorization flag per device; the scan card reports untrusted and
missing counts, seeds silently on the first guarded scan, and the old key-only
`lan-guard.json` is migrated to trusted entries.

**LLDP depth delivered 2026-11-28.** `LLDPNeighbour` now decodes
`lldpRemPortId`, `lldpRemChassisId` and `lldpRemSysDesc` alongside the existing
name and port description; the far end's own port ID takes precedence over its
paraphrased description in the label, and the sheet shows chassis and advertised
model under the uplink line. `BridgeMIBTests` covers the new bindings and the
precedence rule.

**SNMPv3 delivered 2026-11-29.** The switch lookup now speaks v3/USM as well as
v2c: the sheet picks a version, a user, a security level, MD5/SHA-1/SHA-256/
SHA-512 authentication and DES or AES-128 privacy, and `SwitchInventoryService`
walks the same tables through `SNMPClient.walk(host:credentials:root:)`. The
protocol side is a small USM implementation rather than a dependency:
`SNMPBER.pdu` builds the PDU a scoped PDU carries, `SNMPv3Message` frames and
parses the v3 envelope and its security parameters with byte offsets for the
auth field, `USMCrypto` does password-to-key and key localization, and
`USMPrivacy` encrypts with DES-CBC or AES-128-CFB. A read starts with the
discovery probe (empty engine id, `reportable`), learns the engine id, boots and
time from the Report, and re-discovers once if the switch answers
`notInTimeWindow`; a Report that fails the digest is reported as rejected
credentials. The v2c path is untouched: it still uses the same request builders
and the same 1/2/3-field envelope, and its tests did not change.

`SNMPv3Tests` checks the RFC 3414 A.3 password-to-key and localization vectors
for MD5 and SHA-1, the digest over a whole message, a tampered digest and a
wrong password failing verification, authNoPriv keeping the scoped PDU clear,
authPriv decrypting back to it, DES padding trimmed by the BER length, the
discovery probe's flags, scoped-PDU parsing and the eight-character password
rule. No real switch was queried here, so the discovery exchange and the report
handling are reasoned from RFC 3414/3826 rather than observed.

**Edge port across one downstream switch delivered 2026-11-30.** LLDP now decodes
`lldpRemManAddrTable` (`1.0.8802.1.1.2.1.4.2.1.2`), so a neighbour carries the
IPv4 address it advertises for management; an IPv6 or unknown address family
stays nil instead of being guessed. `SwitchPathResolver` and `SwitchPath` turn
one switch's answer into a step, mark the step as leading onward when a
neighbour sits on that port, and chain the next switch's answer into one path
(`core-sw · Gi1/0/24 · VLAN 20 · office → access-sw · Gi0/7`). The lookup sheet
offers “Read next switch at <addr>” from the advertised address, reuses the same
community or USM credentials for that one read, says plainly when no address was
advertised, and leaves the path unresolved when the next switch never learned the
MAC; the scanner inspector shows the result as a Path row. The twelve table walks
of one read now run concurrently (each `SNMPClient.walk` opens its own socket),
so a slow switch no longer costs one timeout per table.

Not delivered: a path deeper than two switches still needs the operator to follow
the second hop, and that read needs the next switch to answer SNMP with the same
credentials. No real switch was queried here — the decoders and the walk wire
format are covered by `LanFiCoreTests.BridgeMIBTests`,
`LanFiCoreTests.SwitchPathTests`,
`LanFiCoreTests.DeviceInventoryTests` and `Tests/SwitchInventoryTests`; the
sheet, its table and the trust actions were not opened in a GUI session.

### G16 — Menu-bar display template (P2, S)

WiFi Signal exposes 18 metrics through a display-pattern string (`%N | Ch %C@%W
MHz`). LanFi's menu-bar label offered five metric choices in fixed formats.

**Delivered 2026-11-28.** A template field in Menu bar settings accepts
`%N` network, `%C` channel, `%W` width, `%B` band, `%S` signal, `%Q` quality,
`%T` throughput, `%L` latency and `%R` route latency, with `%%` for a literal
percent; an unknown token renders as `?` and is listed under the field. A
non-empty template replaces the metric text while the icon and sparkline keep
following the style picker. `MenuBarTemplateTests` covers substitution, escaping,
unknown tokens and missing values. The field was not viewed in a GUI session.

## What this does not change

- **The first plan's open items stay open.** Signing, the helper, the MAS split,
  live Wi-Spy, the Zigbee adapter and the hands-on VoiceOver pass are unchanged
  and still blocked for the same external reasons.
- **Widgets and `LanFiCore` are still worth doing** (P1.6 and the modularity
  item). Neither appears above because no competitor's feature depends on them;
  they are engineering bets, not parity gaps.
- **Privacy stays a differentiator.** Cloud upload (Airtool), cloud reporting
  (Link-Live, Hamina) and cloud design (Ekahau Online) are all non-goals. LanFi's
  self-contained HTML/PDF report is the local answer, and G9 makes it stronger.
- **MCP is already ahead.** 7SIGNAL and WiFi Lens both advertise agent access;
  LanFi shipped live MCP actions in 5.6.x, so there is no gap to close here.

## Recommended next slice

The three items that remove the most "open another app" moments for the least
risk, in order:

1. ~~**G1 + G2 — capture ergonomics.**~~ Delivered 2026-11-26.
2. ~~**G5 + G6 — snapshots and environment baseline.**~~ Delivered 2026-11-26.
3. ~~**G9 — pass/fail survey requirements.**~~ Delivered 2026-11-26, together
   with G4b (import aliases and the unmapped-column report).

G4 (field catalogue) and G7 (airtime attribution, legacy flag) shipped on
2026-11-26 with G4b, G8 (client detail and signal locator) followed, G15
(SNMP bridge/VLAN path and an authorized device inventory) shipped later the
same day, and G10 (a reliability score over stored monitor data) closed the
hardware-free items on 2026-11-27, and G3 (multi-sensor capture merged into one
trace) followed, and G11 (bounded spectrum recording with cadence replay)
closed the last scheduled slice on 2026-11-28 and the part-naming fix on
2026-11-29; the AP optimiser, the bill of materials (G13) and sensor discovery
(G3b) followed. The reads of 5 and 6 December 2026 added G20–G29 and G30–G37 at the end of this
document. G30, G31, G33, G34, G35 and G37 are delivered, and
the open remainder is the two workstreams in
[Backlog shape](#backlog-shape--consolidated-6-december-2026), in this order:
G32 (Zigbee inspector, hardware-bound). G35 (unattended monitoring and
delivery) shipped on 2026-12-07, and so did the G9 residue (latency and issue
survey layers). G13's capacity model and G14 remain product
decisions, G12 is not planned, and the “not delivered” notes under shipped gaps
are depth rather than parity.

## Research update, 28 November 2026

A second read of the vendors' own release notes and product pages, prompted by
G11 shipping. Sources are listed at the end of this section.

**Confirms what we already recorded.**

- Airtool 2 still advertises “file limits and rotation — limit captures by size,
  time or number”. LanFi has size-based rotation (`-C`); time-based rotation and
  the file-count ring remain the two open pieces of G1.
- WiFi Lens Pro's “Continuous Observation” is exactly G12: it observes after the
  app closes. Their notes say it pauses when the Mac sleeps, which is the same
  permission/agent problem LanFi declines to take on (G12 closed as not planned
  on 2026-12-01).
- WiFi Explorer Pro 3 (3.10, June 2026) added PCAPNG/PCAP export of scan results
  and more remote-sensor work; its 3.6.9/Jun–Sep 2026 notes are decoder fixes for
  Wi-Fi 7 MLD parameters, AKM and cipher suites, and 802.11-2024 regulatory
  fields — depth in the same direction as our decoded-field catalogue.
- NetSpot 6 (August 2026) added multi-floor planning with floor-slab material,
  thickness and attenuation, and 6.1 (November 2026) added a Smart Data Range
  heatmap scale, plus BSSIDs, aliases and AP names in reports.

**New candidates, not yet in the numbered gaps.**

- **G17 — Wi-Fi Calling test (P2, S).** WiFi Lens Pro ships carrier presets with
  MCC/MNC and a custom pair. **Delivered 2026-11-28:** the Diagnostics section has
  a Wi-Fi Calling screen with 24 carrier presets and a custom MCC/MNC pair,
  builds the 3GPP TS 23.003 ePDG names (zero-padded and operator form), resolves
  them with a five-second timeout and reports addresses and latency per name. It
  says plainly that a resolved name only proves the DNS half — IKEv2 on UDP
  500/4500 can still be blocked — and that call quality is not tested.
  `WiFiCallingTests` covers the name form, MNC padding, validation, preset
  uniqueness and a local resolution.
- ~~**G18 — Export scan results as PCAP/PCAPNG.**~~ Already shipped: Data →
  Export PCAP / PCAPNG (Synthetic Beacons) writes radiotap beacon frames from the
  visible scan (`AnalyzerViewModel.exportPCAP`/`exportPCAPNG`). The research note
  that claimed LanFi only reads pcap was wrong; no work is needed here.
- **G19 — Per-floor slab materials and a data-driven heatmap scale (P2, M).**
  NetSpot models floor material/thickness/attenuation and scales the heatmap to
  the measured range; LanFi has one fixed inter-floor loss. **The measured scale
  shipped 2026-11-28:** `HeatPalette.Scale` + `measured()` drop the outer tenth
  of the readings, widen a narrow span, clamp to the readable dBm window and
  drive both the heat cells and the legend, which prints the real endpoints and
  “measured scale”. **Per-floor slabs shipped the same day:** each floor carries
  an optional `slabAttenuationDb` (drywall 3, wood 6, concrete 15, metal deck
  25 dB, or the view's default), the 3D predictor sums every crossed slab and
  every crossed floor height instead of assuming the sender's floor height, and
  the multi-floor sheet has a per-floor slab menu that saves with the survey.
  Covered by `SurveyPredictorTests` (per-floor override, multi-slab sums, floor
  height distance).
- **Depth, not gaps.** NetSpot's M5-only Wi-Fi 7 support is an Apple limitation,
  not a feature difference. The Aruba Utilities header spellings worth adding to
  G4b (`Channel Width (MHz)`, `Security Mode`, `Signal (dBm)`) were added on
  28 November 2026 together with a regression test.

Nothing here changes the priority order: G12 is closed as not planned, and G13
remains the only product-sized slice left.

### Sources for this update

- WiFi Lens (ShiinaLabs) README — <https://github.com/ShiinaLabs/wifi-lens>
- WiFi Explorer release notes — <https://www.intuitibits.com/release-notes/wifiexplorer/>
- WiFi Explorer Pro 3 release notes — <https://www.intuitibits.com/release-notes/wifiexplorerpro3/>
- Airtool 2 product page — <https://www.intuitibits.com/products/airtool2>
- NetSpot 6 multi-floor planning — <https://www.netspotapp.com/help/netspot-6-0-with-multi-floor-planning>
- NetSpot 6.1 update — <https://www.netspotapp.com/help/netspot-6-1-for-windows-and-macos-minor-update>
- Oscium MetaGeek App macOS beta — <https://www.oscium.com/blog/oscium-metageek-macos-app-support/>

Read 28 November 2026.

## Research update, 5 December 2026 — WiFi Lens 2.1.0, site and repository

A third read of WiFi Lens, this time of the v2.1.0 product site **and** the public
repository. Read on 5 December 2026: the site's 86 sitemap pages (home,
`/features/`, `/faq/`, `/compare/`, `/ai-mcp/`, `/codex-claude-wifi-lens/`,
`/changelog/`, the 15 blog posts and the markdown alternates), the
Apache-2.0 repository at `master` (457 files, 296 Swift files, 105 test files,
one 27-file Rust crate), its `docs/` and release notes for v1.0.0–v2.1.0.
Nothing was reverse-engineered, no competitor app was run, and every "LanFi
today" below is the code at HEAD (5.10.0), not the marketing table.

### What the repository adds to the picture

- **The public repo is the OSS edition, not Pro.** `WiFiLensCore` (224 files)
  plus a thin app shell; the Pro tree stays outside and reaches the app through
  an edition-neutral composition contract. `scripts/check-public-project-boundary.py`
  enforces the target/scheme allowlist, source-path shape and package ownership,
  so a public clone builds without the missing edition.
- **A portable Rust core.** One Apache-2.0 crate with no third-party Rust
  dependencies owns channel block geometry, information-element parsing,
  channel-quality scoring, regulatory inference and recommendation reasons,
  link interpretation and diagnostic stage aggregation; Swift keeps acquisition,
  localisation and presentation. `cargo test --locked` runs on macOS, Linux and
  Windows; the Swift/C bridge and CoreWLAN do not.
- **Signal processing beyond a moving average.** `ExponentialMovingAverage`,
  `HysteresisEMA` and `KalmanFilter1D`, and a Metal shader
  (`SpectrumHeatmap.metal`) for the spectrum heatmap.
- **An observation pipeline**, not a single store:
  `Observation/{Adapters,Analyzers,Models,Pipeline,Providers,Runtime,Store}`.
  The OSS app itself still keeps signal history in memory at 20 points (their
  `docs/ISSUES.md`), so persistence is the Pro differentiator.
- **Agent-oriented project scaffolding**: `.agents/references/project/` with
  nine task-scoped references (architecture, testing, accessibility, charts,
  BLE, MCP, regulatory, windowing), collaboration rules, SHA-256 integrity
  hashes for protected assets, and an `i18n-completer` skill with
  `scan_i18n.py`/`apply_i18n.py`. Tracking is `docs/TODO.md` +
  `docs/ISSUES.md` with dated decisions inside the entries.
- **Release discipline**: 18 tagged releases since 2026-05-18, each with prose
  notes, a DMG and an appcast; v2.0.0 restructured the app and added Russian,
  v2.0.1 changed behaviour to show "Unknown" instead of stale values, v2.1.0
  hardened gateway-evidence attribution.
- **Community**: 134 stars, 11 forks, Discord + X, one outside contributor
  merged in v2.0.0.

**Confirmations, nothing to re-open.** G12 is their Pro "Continuous Observation",
still off by default and paused on sleep — the agent/permission decision of
2026-12-01 stands. G17 (Wi-Fi Calling) shipped here on 28 November and remains
Pro-only there. MCP is still not a gap: theirs is deliberately four read-only
tools (`scan_networks`, `get_network_detail`, `get_channel_occupancy`,
`get_scan_metadata`) with the analysis left to the AI client; ours has live
actions. Bluetooth LE scanning, channel heatmaps, chart export and menu-bar
status are parity, not gaps.

**Where LanFi is ahead, recorded so nobody "closes" it.** Their own
`/compare/` table marks site-survey heatmaps and wireless planning "—" and
the same page says outright "WiFi Lens does not provide raw RF spectrum
analysis". There is no capture/PCAP work, no LAN device discovery (their TODO
lists it as out of scope), no MTR/DNS console/iperf3/port scan/HAR, stored
monitor history is capped at 20 in-memory points against our 30-day retention,
and they require macOS 14.6+ against our 13. Their compare page does not
mention LanFi at all — they benchmark against NetSpot and inSSIDer, which is a
distribution question, not a feature gap.

### G20 — Reliability for one selected network, with recurrence (P2, S/M)

**Evidence.** The features page: "Choose a network and time range to review
observed reliability… whether problems recurred, and how much of the period was
observed", over 24 hours, 7 days or 30 days, with insufficient coverage
explicitly *not* treated as a healthy network.

**LanFi today.** The reliability card assesses the whole monitor snapshot
(`MonitorViewModel.reliability` passes `snapshot.samples` unfiltered), and
`MonitorRetention` already offers 1 h/24 h/7 d/30 d. Coverage and gaps are
already modelled (`ReliabilityObservationGap`, `coverage`), and every
`MonitorSample` carries `ssid`, so per-network scoping is a filter and a
grouping, not new acquisition.

**What ships.** A network picker over the stored samples (SSID with the BSSIDs
under it), the same assessment over the chosen retention window, a recurrence
count (the same signal on two or more separate days is labelled "recurring"),
and the coverage caveat kept per network instead of global. The current
all-networks card stays as the default so nothing regresses.

**Delivered 2026-12-05.** `ReliabilityScopeAssessor` turns the stored
`MonitorSnapshot` into per-network scopes (SSID, its BSSIDs, sample count) and
scores one of them with the existing `ReliabilityAssessor`; samples and events
are filtered by SSID first, so coverage, gaps and the weak sample share belong
to the chosen network and the all-networks assessment is unchanged.
`NetworkReliabilityAssessment` adds the recurrence half: a signal recorded on
two or more calendar days inside the window is `recurring`, with the day count
kept for every signal. The Monitor card gained a network picker (all networks
by default, disabled while there is only one network) and a "Recurring · N
days" label on the affected problem rows. `Tests/PerNetworkReliabilityTests`
covers score isolation with a second SSID, a per-network gap and coverage, a
problem recurring across two days versus twice on one day, and an empty
history.

**Acceptance.** The fixture with two SSIDs, one Home gap and two Home
disconnects on separate days scores Home only, reports Home's gap, and marks
disconnected as recurring with two days; Cafe's same-day repeats are not
recurring. Pure tests; the picker was not opened in the app.

### G21 — Historical Baseline: saved gateway-latency reference (P2, M)

**Evidence.** Home page and `/features/`: "Historical Baseline is a view within
Network Experience. It compares saved gateway-latency measurements with a
compatible historical reference for the same network", and "a result within that
reference is not a general network-health verdict". Their Release 2.1.0 goes
further and binds every gateway probe to the selected interface, discarding a
measurement when the interface, network identity, gateway target or connection
state changed mid-probe.

**LanFi today.** Gateway latency exists only as a live value in
`ConnectivityWatchdogService`; `NetworkBaselineService` is an AP-presence
baseline, not a metric, and grepping for a stored latency history finds nothing.
This is the one "assurance" surface we have no half of.

**What ships.** Persist bounded gateway-latency samples (timestamp, interface,
SSID/BSSID, RTT, gateway address) next to `monitor.json`; derive a reference per
network (median plus MAD over a quiet window); compare the current measurement
against it and show the reference's own sample count and age; say "no reference"
or "stale reference" instead of inventing a verdict. Attribution follows their
2026-11-30 lesson: a sample taken across a network change is dropped, not
re-attributed.

**Acceptance.** Fixtures with a reference, an in-range sample and an outlier;
a network change drops attribution; no comparison is shown below N reference
samples. One card, one store, no new network calls.

**Delivered 2026-12-05.** `GatewayLatencyMonitor` samples the default gateway
once a minute (three ICMP echoes through `NativePing`, local only) and stores
`GatewayLatencySample` (at, interface, SSID, BSSID, gateway, RTT) in
`gateway-latency.json` through `GatewayLatencyStore`. A probe is attributed
only when the link identity read before and after it matches
(`GatewayLatencyIdentity.matches`), so a roam, a gateway change or a different
interface drops the reading instead of re-labelling it. `GatewayLatencyBaseline`
builds a reference per identity from the 24 h that end with its newest reading:
median and MAD, so a single spike cannot widen the range, with a 1 ms floor; it
needs twelve readings and declares a reference older than twelve hours stale.
`GatewayLatencyAssessor` returns `noReference`, `stale`, `within` or `outside`,
and the Monitor gained one card showing the reading, the reference range, its
sample count and age, and the sentence that a reading inside the reference is
not a network-health verdict. `Tests/GatewayLatencyTests` covers the reference
maths, the verdicts, the stale cutoff, retention and the sampler's drop rule.

**Acceptance.** Fixtures with a reference, an in-range sample and an outlier
pass; a network change between the two identity reads drops the sample; a link
below twelve readings shows no comparison. The card was not opened in the
running app, so its layout is unverified.

### G22 — Problem records with evidence and follow-up (P2, M)

**Evidence.** Home and `/features/`: Problem History keeps "saved findings, the
evidence attached to each one, bounded diagnostic suggestions, and what was
observed in a later time window"; the FAQ adds that a suggestion "may open an
existing check or show recorded evidence; it does not run checks automatically".

**LanFi today.** Reliability problems are derived on the fly from the current
window; events are persisted and `DiagnosticsHistoryStore` keeps the last 12
runs, but no record ties a finding to both kinds of evidence, and nothing shows
what happened in the following hours.

**What ships.** A finding record (network, signal, first/last seen, count,
evidence: sample ids, event ids, the diagnostic report id when one ran) written
when a reliability problem crosses the threshold; a follow-up comparison over
the next N hours; a "check next" link that opens the Diagnostics or Toolkit
surface without starting it.

**Acceptance.** A synthetic snapshot plus a diagnostic report yields one finding
carrying both evidence kinds; the follow-up window shows only later samples; the
suggestion action opens the check and the check does not run. Pure tests.

**Delivered 2026-12-05.** `ProblemRecordBuilder` folds the monitor snapshot into
`ProblemRecord`s: a signal recorded twice on one SSID becomes a record with its
network and BSSID, first/last sighting, count, and the ids of up to 20 samples
and 20 events that back it. Records keep their identity across rebuilds, so a
third event extends the same record instead of creating another.
`ProblemRecordBuilder.matchingReport` attaches a diagnostics run that started
after the problem and looked at the same SSID, and `DiagnosticsViewModel`
feeds every finished run to `ProblemRecordService.attach`, which also re-runs
the builder. `followUp(for:snapshot:now:)` reports the six hours after the last
sighting — samples observed, weak share, new events, complete or still running
— and never looks earlier, so a record cannot be "explained" by the samples
that produced it. Each signal names the surface `Check next` opens
(`internetCheck` for diagnostics, `wifiAnalyzer` for the workspace); the button
only navigates. Records live in `problem-records.json` and the Monitor shows
the five newest with their evidence counts. `Tests/ProblemRecordTests` covers
the threshold, the evidence ids, report matching by network and time, rebuild
identity, the follow-up cut-off and the suggestion map; `ProblemRecordServiceTests`
covers attaching a report.

**Acceptance.** A synthetic snapshot plus a diagnostics report yields one
record carrying both evidence kinds; the follow-up window counts only samples
and events after the last sighting and inside six hours; `Check next` only
selects a tool. Pure tests; the card was not opened in the app.

### G23 — Structured filter query (P2, S)

**Evidence.** Their `APFilterQueryParser`/`APFilterService` accept
`band:5G AND rssi:>-60`; their TODO records it as shelved pending a product
decision, with the parser and the strict comparators already written.

**LanFi today.** Filters are GUI rows (`CustomFilter`, `FilterProfile`) with
no textual grammar; a search for a query parser or a predicate string finds
nothing.

**What ships.** A text field in the filter bar that parses a bounded grammar
(`field:op value`, AND/OR, parentheses, quoted SSID, numeric comparators) into
the existing filter/predicate model, reports the parse error inline, and
round-trips into the GUI rows so the row editor stays the source of truth.

**Acceptance.** Parser tests for precedence, quoted strings, unknown field and a
bad comparator; the GUI editor and the text produce the same predicate.

**Delivered 2026-12-05.** `FilterQueryParser` (in `Models/FilterQuery.swift`)
turns the text into a `FilterExpression` tree: `predicate := field ":" comparator?
value`, `AND` binding tighter than `OR`, parentheses over either, quoted values
with escapes, and a bare value that runs until whitespace so a BSSID keeps its
colons. Comparators are `=`, `!=`, `>`, `>=`, `<`, `<=`, `~`, `!~` and `=~`; a
missing one means `=` for a numeric field and `~` (contains) for a text field.
Spellings are normalised before the rule is built — `band:5` → `5GHz`,
`connected:yes` → `true` — because a rule compares against the value the table
shows. `NetworkFilterOperator` gained `≥` and `≤`, so the query and the row
picker speak the same seven comparators. The filter bar's query field refines
whatever the chips and the active rule left (it composes rather than replaces),
turns red with the reason and the character position when the text does not
parse, and offers to save a query as a filter: `CustomFilter(query:name:)`
writes the flat row list (`matchAll` true for a conjunction, false for a
disjunction), giving the row editor and the text one predicate. A tree that
mixes `AND` with `OR` has no flat equivalent, so it stays in the field and the
save control says why. Error text and the field's help are translated into all
five locales. `Tests/FilterQueryTests` covers precedence, parentheses, quoting
and escapes, aliases, the comparator defaults, every error case and the
row-bridge parity; the field itself was not opened in a GUI session here.

### G24 — AP Radar: one access point, tracked, with signal-following audio (P3, S)

**Evidence.** Their features page ships AP Radar as "track one access point as
you move… stronger, weaker, stable, or signal-lost states… optional pulse audio
follows signal strength", and the 2.0.1 notes say the pulse stops once the
signal data goes stale.

**LanFi today.** `SignalLocator` in the client detail smooths RSSI and prints
proximity advice; there is no dedicated single-AP screen and no audio (the only
`NSSound` in the project is a click in the client card).

**What ships.** A Radar screen that follows a picked BSSID using the existing
smoothing and proximity bands, a soft pulse whose interval tracks the smoothed
RSSI, silence plus a visible "stale" state when the reading ages out, and a stop
that stops the audio too.

**Acceptance.** Pure tests on the pulse-interval mapping and the stale cut-off;
the audio itself is a manual check.

**Delivered 2026-12-05.** `RadarView` opens from the network inspector's
header for the selected BSSID and scans with `WiFiScanner` at its own cadence,
feeding `SignalLocator` (the same EMA, trend and lost timer the client detail
uses). When the BSSID is missing from a scan the locator is ticked, so the
reading ages out instead of freezing; `RadarPulse.isStale` marks it stale after
three seconds and shows how long the last reading is ago. `RadarPulse.interval`
maps the smoothed RSSI to a cadence between 1.4 s at −90 dBm and 0.18 s at
−45 dBm with exact pinned ends; `RadarPulsePlayer` plays one lowered-volume
system sound on that cadence and stops on stale, on toggle-off, on Stop and on
leaving the sheet. `Tests/RadarPulseTests` covers the mapping, the ends, the
monotonic band and the stale cut-off.

**Acceptance.** The interval mapping and the stale cut-off are unit-tested;
the audio and the sheet layout are a manual check that was not run here.

### G25 — Localisation: Spanish and Japanese (P2, L)

**Evidence.** Their site publishes all six locales as real pages (86 URLs, with
per-page hreflang and og:locale), v2.0.0 added Russian to the app, and the
README additionally carries a zh-Hant translation.

**LanFi today.** Five locales — en, de, fr, ru, zh-Hans — at 2820 keys each,
audited by `scripts/localization_audit.py`.

**What ships.** `es` and `ja` catalogues in `Resources/` plus
`CFBundleLocalizations`, translated against the same key set, with the audit
green for seven locales and a layout spot check on the longer strings.

**Acceptance.** `localization_audit.py --strict` passes with seven locales and
reports no missing, extra or duplicated keys. Effort is one language ≈ 2820
strings; machine translation needs review, so this is budget-dependent.

**Delivered 2026-12-06.** `Resources/es.lproj` and `Resources/ja.lproj` carry
the full catalogue at 2961 keys each, `CFBundleLocalizations` lists seven
locales, and `scripts/localization_audit.py` checks them all: zero missing,
extra or duplicated keys, and the 29 pre-existing source literals are unchanged.
The first pass is machine translation, run in batches from the English values
with format specifiers, `\(…)` interpolations and a technical glossary (SSID,
BSSID, RSSI, SNR, dBm, WPA2/3, RSN, MLO, DNS/DoH/DoT, MCP, OUI, …) masked as
tokens and verified afterwards: every output must still contain each token or
the line keeps its English value, and no catalogue line lost a placeholder.
A curated override layer replaced the short labels where a word out of context
is translated in the wrong sense — `Save` became “Ahorrar”, the verb for
saving money, `Open` the adjective, `History` “Historia”, `Deauth` “muerte”,
`Hop` “Lúpulo”, `TX` “Texas”, `Stations` the train stations — and a small
post-pass fixed systematic
terms (`洞察` → `インサイト`, `基本料金` → `基本レート`, `Tarifa básica` →
`Tasa básica`). What this does not claim: native review. The wording is a
baseline a reviewer can improve, and `docs/LOCALIZATION.md` says so. The two
catalogues were validated by `plutil -lint` and the audit; no UI session was
run in Spanish or Japanese.

### G26 — In-app "What's new" sheet and an open-source licences page (P3, S)

**Evidence.** Their `WhatsNew/` coordinator, state store, sheet and a
`MarkdownRenderer`, and the 2.1.0 "Open Source Licenses" page under
Settings → About built from `OpenSourceLicenseCatalog` (component versions,
licences, notices, repository links, full licence texts).

**LanFi today.** `FirstRunView` exists, `AboutView` shows version and build
only, release notes live in `CHANGELOG.md` and the Sparkle appcast, and there
is no in-app licence surface.

**What ships.** A What's New sheet shown once per build, rendered from a
checked-in markdown excerpt of the release notes, plus an "Open source" page
listing what we actually bundle (OUI database, regulatory table, fonts, any
package) with licence text. Both read local files; no network.

**Acceptance.** The sheet appears once for a new build and not again; the
licence page lists exactly the components in the shipped bundle.

**Delivered 2026-12-05.** `ReleaseNotes` parses the checked-in
`Resources/whats-new.md` into headings, bullets and paragraphs (tiny on
purpose; inline markdown is left to `AttributedString`), `LanFiApp` presents
`WhatsNewView` once per `CFBundleVersion` after the first run finished, and
stores the build it showed in `LanFi.whatsNew.build`. Settings gained
`SettingsSection.openSource` — reachable from the sidebar, from ⌘K with its own
keyword string in all five locales — and `OpenSourceLicensesView` reads
`OpenSourceLicenseCatalog`: LanFi, Sparkle (MIT, full text), the bundled
wireless-regdb table (ISC, full text) and the OUI database (IEEE registry data
plus the Wireshark manuf notice), with Apple frameworks listed separately as
provided by macOS. `OpenSourceLicenseTests` fails when a bundled data file has
no component, when an identifier repeats or when a licence/notice is empty;
`ReleaseNotesTests` covers the parser and the per-build rule.

**Acceptance.** Covered by unit tests for the decision and the listing. The
sheet and the Settings page were not opened in the running app.

### G27 — Single instance and a startup placeholder (P3, S)

**Evidence.** Their `ApplicationInstanceLock` and the 2.1.0 note: launching
again "activates the existing application instance instead of starting another
copy", plus "the main window now appears earlier while application preparation
completes".

**LanFi today.** No instance-lock handling anywhere in the app: a second launch
is not redirected to the already-running copy and opens its own stores.

**What ships.** On launch, activate an already-running copy (same bundle id)
instead of continuing, and draw the window shell before the scanner, stores and
toolkit finish loading.

**Delivered 2026-12-05.** `SingleInstanceGuard.activateExistingInstance()` runs
in `LanFiMain.main()` before `LanFiApp.main()` and before `CrashLogger`: it
looks up the bundle id among `NSRunningApplication`s, skips its own pid, brings
the existing copy forward and exits the new process, so the second launch
never reaches the view models or the stores. `LANFI_ALLOW_MULTIPLE_INSTANCES=1`
keeps several copies alive for UI tests and side-by-side development builds.
The `WindowGroup` renders `StartupShellView` (window background, brand glyph,
"Starting LanFi...") on the first update and swaps in `NetworkToolkitView`
from a `.task`, so the shell is committed before the workspace's view models,
onAppear work and first scan build. `SingleInstanceGuardTests` covers the
escape hatch and the do-nothing paths.

**Acceptance.** Launching twice ends with one window focused and one process
(unit-tested decision; the hand-off itself was not exercised by launching the
app twice). A cold start paints the shell before the first scan completes —
this half is still a visual check and was not run.

### G28 — Smoothing and heatmap rendering depth (P3, M)

**Evidence.** Their `SignalProcessing/` ships EMA, hysteresis EMA and a 1-D
Kalman filter over the RSSI series, and the spectrum heatmap is drawn by a Metal
shader.

**LanFi today.** RSSI already uses a fixed-factor EMA (0.25) with a least-squares
trend and a lost-after timer in `SignalLocator`; throughput has a moving
average. There is no Kalman filter and no hysteresis/adaptive factor, and every
heatmap is Canvas/Core Graphics (no Metal in the project).

**What ships.** An optional Kalman or hysteresis EMA on the RSSI series behind a
setting (the smoothing half alone is S), and a Metal path for the survey or
spectrum heatmap only if profiling shows the Canvas cost.

**Acceptance.** Smoothing tests on synthetic step and noise series; any Metal
work quotes the measured cost before and after in the commit.

**Delivered in part 2026-12-06 — the smoothing half.** `LanFiCore` gained
`HysteresisEMA` and `KalmanFilter1D` and a `SignalSmoothingMode`; `SignalLocator`
takes the mode as an init parameter and defaults to the fixed-factor EMA it
shipped with, so an existing install reads identically. The Kalman filter is a
scalar random-walk model (`q` = 0.8 dBm²/s, `r` = 16 dBm²), its gain falling
from near one towards the 0.2 steady state, and a long gap between samples
widens the prediction so the next reading is trusted more. Hysteresis uses 0.15
inside 6 dBm and 0.5 outside it. Wi-Fi settings gained a **Signal smoothing**
section (`LanFi.signal.smoothing`, five locales); the AP radar and the client
locator build their locator from that key, and `tick`/`reset` clear the filter
with the samples. `Tests/SignalSmoothingTests` covers a step response, the
spread of alternating noise against the input, one spike against the fixed EMA,
the effect of a long gap, small wobble against the EMA's, a real move, the
default-equivalence check for the exponential mode, and the reset after a lost
reading; all nine pass, and the `LanFiCore` package suite stays at 159 passing.

**Not delivered.** The Metal shader for the spectrum or survey heat map is not
started: there is no profile showing the Canvas cost, and the acceptance for
that half requires one. Nothing here claims a rendering speedup. The settings
picker was not opened in the running app either, so the section is verified by
compilation and tests only.

### G29 — Site and SEO parity (P2, M, separate track)

**Evidence.** Their site: sitemap index with 86 pages, 15 blog posts, a
`/compare/` page plus per-product alternative pages, `/changelog/`,
`/ai-mcp/` and `/codex-claude-wifi-lens/`, JSON-LD on every page
(`SoftwareApplication`, `FAQPage`, `BreadcrumbList`), markdown alternates
(`/index.md`) for crawlers and LLMs, RSS, an OG image, and six hreflang locales.
They also ship a third-party analytics script on the site while the app README
advertises "No telemetry" — a positioning point for us, not something to copy.

**LanFi today.** `site/index.html` plus `site/ru`, zero `ld+json` blocks, no
sitemap, no RSS, no blog and two hreflang values.

**What ships.** `sitemap.xml` and `robots.txt`; a JSON-LD block per page
(`SoftwareApplication` on the landing page, `FAQPage` wherever the FAQ is
repeated); markdown alternates under the same paths; a changelog page generated
from `CHANGELOG.md`; and one honest comparison page that includes the rows where
we do less (no continuous observation agent, no 20-point signal session).

**Acceptance.** The sitemap lists every published page, each page has one
canonical URL and JSON-LD that validates, and every markdown alternate returns
200. No analytics script.

**Delivered 2026-12-06.** `scripts/generate_site.py` reads this repository's
`CHANGELOG.md`, takes the twelve newest released sections and writes
`site/changelog/index.html` and `site/changelog/index.md`; the same script
writes `site/sitemap.xml` (four pages: `/`, `/ru/`, `/compare/`, `/changelog/`)
and `site/robots.txt` from one page list, so a new page is either in both or in
neither. `site/compare/` compares LanFi 5.10.0 with WiFi Lens 2.1.0 row by row
from the competitor's public site and repository read on 5 December 2026, and
keeps the three rows where they do more — observation after quit, seven app
languages, hysteresis/Kalman smoothing with a Metal spectrum heat map. Their
column says "not documented" where our research found nothing, instead of
claiming absence. Both landing pages gained a `SoftwareApplication` + `WebSite`
JSON-LD graph, the two new pages a `BreadcrumbList`, every page one canonical
URL and a `text/markdown` alternate (`site/index.md`, `site/ru/index.md`,
`site/compare/index.md`, and the generated changelog markdown), and the footers
link to the new pages. `scripts/site_audit.py` enforces the acceptance: exactly
one canonical per page, a JSON-LD block that parses as schema.org, an alternate
that exists on disk, a sitemap that matches the published pages, and no
analytics markers; the Pages workflow runs the generator and the audit before
uploading. No FAQ page exists, so no `FAQPage` block was invented. The pages
were checked by the audit and by reading the generated markup, not in a
browser, and the live 200s depend on the next Pages deploy.

### Process notes worth copying (no product claim)

- Dated decisions recorded **inside** the TODO/ISSUES entry that they concern,
  and completed items deleted rather than archived — cheap and it survives
  context loss.
- Task-scoped agent references (`.agents/references/project/*.md`) instead of
  one giant guide, plus SHA-256 integrity hashes for files agents must not edit.
- A structural guard script for the public boundary, run in CI, so an edition
  split cannot rot silently.
- String Catalogs (`.xcstrings`) instead of legacy `.strings`; LanFi has no
  `.xcstrings` yet and 2820 keys per locale to migrate.
- Prose release notes per version, and a public changelog page built from them.

### Recommended order

1. ~~**G23** (S)~~ Delivered 2026-12-05. ~~**G27** (S)~~ Delivered 2026-12-05.
   ~~**G26** (S)~~ Delivered 2026-12-05.
2. ~~**G21** (M)~~ Delivered 2026-12-05. ~~**G20** (M)~~ Delivered 2026-12-05.
3. ~~**G22** (M)~~ Delivered 2026-12-05.
4. ~~**G24** (S)~~ Delivered 2026-12-05. ~~**G29** (M)~~ Delivered
   2026-12-06 as its own track. ~~**G28** smoothing half~~ Delivered
   2026-12-06; the Metal path waits for profiling. ~~**G25**~~ Delivered
   2026-12-06 with a machine-translated baseline; native review still open.

Nothing here re-opens G12, and nothing here is blocked on hardware.

### Sources for this update

- WiFi Lens site — <https://wifi-lens.shiinalabs.com/> (home, `/features/`,
  `/faq/`, `/compare/`, `/changelog/`, `/ai-mcp/`, `/codex-claude-wifi-lens/`,
  sitemap index, markdown alternates), read 5 December 2026, v2.1.0.
- WiFi Lens repository — <https://github.com/ShiinaLabs/wifi-lens> (README,
  `docs/`, `.agents/`, `rust-core/`, file tree), releases
  <https://github.com/ShiinaLabs/wifi-lens/releases> v1.0.0–v2.1.0, read
  5 December 2026.

## Research update, 6 December 2026 — competitor release sweep

The consolidated reading of the whole list is in
[Backlog shape](#backlog-shape--consolidated-6-december-2026) at the top;
G30, G31, G33, G34, G35 and G37 are delivered, and G32 remains the only
hardware-bound item.

Same rules as the two earlier reads: a capability is listed only where the
vendor documents it, and every "LanFi today" column was checked against the
code on 6 December 2026, not against this document's own history. Two
candidates from the sweep — Wake-on-LAN and BLE proximity beacons — were
already shipped (`DeviceShelfView`/`WakeOnLANTests`, `BLEScanner`) and are
recorded as parity instead of gaps. The sweep covered desktop analyzers,
capture tools, survey suites, menu-bar monitors and LAN-inventory utilities;
cloud-only, Windows-only and hardware-locked capabilities are marked as such
rather than folded into software work.

What moved since the 5 December read: WiFi Explorer Pro's 3.11 release (seen in
a third-party listing; Intuitibits' own release-notes page still ends at 3.10.2)
and its documented BLE/Zigbee inspectors and IE comparison; WiFi Lens 1.6's
aggregate spectrum heatmap and anonymized Markdown timeline export; PeakHour
6.1–6.2's workload Advisor; Fing Desktop 4.1's cross-network workspaces and the
new read-only Cloud API; PingPlotter 5.28.2's Slack/Teams/email alert delivery;
and Link-Live 9.5's topology comparison and SVG export. NetSpot 6.1 and
inSSIDer 5.6.1 add nothing beyond what G9/G17 already cover.

### G30 — Side-by-side information-element comparison (P2, S/M)

**Evidence.** WiFi Explorer Pro 3 documents a side-by-side comparison of two
networks' information elements next to its 950-field catalogue (vendor docs,
read 2026-12-06). Acrylic and NetSpot present one network at a time.

**LanFi today.** The inspector shows one network's decoded fields at a time.
Snapshots can be diffed (G5) and monitor windows compared, but nothing puts two
networks' IEs next to each other, which is the common question after a firmware
update: what changed on this AP?

**Why it matters.** LanFi already owns the expensive half — a typed field
catalogue (G4) with stable keys — so the comparison is a rendering of data the
app has. It also turns the existing decoded-field catalogue into a
configuration-diff tool instead of a lookup table.

**What ships.** A compare sheet: pick A and B from the scan table (or A from a
snapshot and B live), list every field key with both values, collapse identical
rows behind a toggle, highlight added/removed/changed elements, and export the
diff through the existing decoded-fields CSV writer.

**Acceptance.** A pure `DecodedFieldDiff` is unit-tested with two fixtures: one
changed value, one element present only on A and one only on B produce exactly
three findings with stable keys; equal networks produce an empty diff. No
session YAML is written for the comparison.

**Delivered 2026-12-06.** `DecodedFieldDiff` compares the catalogue's stable
keys — changed values first, then fields only one side carries — and the
`NetworkCompareView` window shows the result from Data → Compare Networks…,
collapsing identical values. `DecodedFieldDiffTests` covers the changed, one-sided and
ordering cases.

### G33 — Aggregate spectrum heatmap (P2, S/M)

**Evidence.** WiFi Lens 1.6 (OSS, changelog 2026-09-09) adds an aggregate
spectrum heatmap that shows where Wi-Fi activity is concentrated across
frequency and signal strength for 2.4, 5 and 6 GHz. Chanalyzer and WiFi
Explorer's spectrum integration show a live trace and a waterfall over time.

**LanFi today.** Live spectrum traces, a recorded waterfall PNG (time ×
frequency, G11), RF Overview spans and channel guides. Nothing aggregates a
recording or a sweep window by signal strength, so "the neighbour is loud but
far" and "an AP is loud and close" look the same on the trace.

**What ships.** An aggregate view of a spectrum recording (or the live window):
x = frequency, y = dBm, colour = share of frames/sweeps in a cell, with band and
channel guides and a measured legend. Export the rendered image to PNG through
the existing waterfall exporter path.

**Acceptance.** A renderer test with synthetic sweeps asserts the cell counts,
the measured range and an empty-recording message; the live window and the
picture are GUI checks and stay unverified in CI.

**Delivered 2026-12-06.** `SpectrumAggregateHeatmapRenderer` bins recorded
samples by frequency and level, clamps a reading outside the measured window to
the nearest edge instead of dropping it, and exports the PNG from the replay
bar. `SpectrumAggregateHeatmapTests` pins the cell counts, the peak cell and the
empty after-recording case.

### G34 — Markdown report export (P2, S)

**Evidence.** WiFi Lens Pro 1.6 (changelog 2026-09-09) exports an anonymized
Markdown report from its timeline; Hamina and Link-Live export documents, but
not as paste-ready plain text.

**LanFi today.** The combined report is HTML and therefore PDF (G17), with CSV
exports for scans, surveys and traffic; there is no Markdown or plain-text
variant and no anonymizer.

**Why it matters.** The artefact that travels furthest is the one that can be
pasted into a ticket, a wiki or a chat. An anonymized Markdown report also lets
a user share evidence without exposing SSIDs, BSSIDs and MAC addresses, which
is the same privacy line the app already draws for captures.

**What ships.** "Export report as Markdown…" next to the existing HTML/PDF
choice, producing headings, tables and verdicts from the same `CombinedReport`
model; an "Anonymize" toggle replaces SSID, BSSID and MAC with stable labels
(`Network 1`, `AP 1`, `Device 1`) that stay consistent within one export.

**Acceptance.** Golden-file tests for a fixed report (containing a failing
requirement, a reliability verdict and a scan table) in both plain and
anonymized modes; the anonymizer maps each identifier to one label and the
mapping never leaks the original value.

**Delivered 2026-12-06.** Data → “Export Combined Report as Markdown…” and
“Export Anonymized Report as Markdown…” render the same `CombinedReport`. The
anonymizer maps SSIDs, BSSIDs and MACs to stable `Network n` / `AP n` /
`Device n` labels across every section, so one AP keeps one label. Covered by
`CombinedReportMarkdownTests`, including the pipe/newline escaping and the
empty report.

### G37 — Workload suitability verdict (P2, S)

**Evidence.** PeakHour 6.1–6.2 (vendor changelog, October 2026) adds an Advisor
that says whether a connection suits video calls, gaming and streaming, next to
its Wi-Fi signal and speed-test cards.

**LanFi today.** Latency, jitter and loss are measured in Ping, MTR and the
diagnostics engine, and throughput tests exist, but the user has to interpret
the numbers. Reliability scores the network overall, not a specific workload.

**What ships.** A pure `WorkloadAssessment` over recent gateway latency, jitter,
loss and measured throughput with three named profiles (video call, gaming,
streaming), each with documented thresholds; shown as a small card on the
Overview dashboard and in the menu bar, and "not enough data" below a sample
floor instead of a green verdict.

**Acceptance.** Fixtures for a clean connection, a high-jitter one and a sparse
one produce pass / fail / insufficient for each profile; thresholds live in one
table and a change to it is covered by the test.

**Delivered 2026-12-06.** `WorkloadAssessor` judges video calls, gaming and
streaming from latency and downlink rate (jitter and loss when measured)
against one threshold table; the Overview dashboard shows the three verdicts
and says “not enough data” instead of guessing. `WorkloadAssessmentTests` pins
the clean, marginal, poor and insufficient cases.

### G31 — Named column profiles (P3, S)

**Evidence.** WiFi Explorer Pro 3 documents custom column profiles built from
more than 950 fields (vendor site and docs, read 2026-12-06).

**LanFi today.** 48 built-in columns plus promoted decoded fields; columns can
be shown and hidden, but there is no saved, named set that can be switched as a
whole for a task (survey, security audit, roaming).

**What ships.** Save the current visible columns, widths and sort as a named
profile, switch profiles from the View menu, and import/export a profile as
JSON beside filters and coloring rules. A profile that names a field this build
no longer decodes keeps its other columns and reports the skipped key.

**Acceptance.** Round-trip and apply tests, plus a stale-field test; the active
profile is restored after relaunch.

**Delivered 2026-12-06.** Named column profiles (save, apply, delete, persisted)
landed with the session/column work in `Models/ColumnProfile.swift` and
`AnalyzerViewModel+Sessions.swift`; `ColumnProfileTests` covers the round trip.

### G35 — Unattended monitoring: scheduled checks and alert delivery (P2, M/L)

**Evidence.** NetAlly AutoTest documents profiles of test targets with
pass/fail thresholds and a Periodic AutoTest mode from 1 minute to 24 hours
that sends results to Link-Live (AirCheck G3/CyberScope guides, 2026).
PingPlotter Cloud delivers alerts to Slack, Teams and email and exposes a REST
API (vendor manual, 2026); Network Radar rules can send email on a device
change; Fing Desktop 4.1 adds cross-network workspaces and a read-only Cloud
API (November 2026). *Formerly G35 + G36.*

**LanFi today.** The connectivity watchdog (P3.3) already probes internet
reachability every 15 s–5 min with a tri-state verdict and notifications; the
Uptime Monitor checks one target per row; Automation settings can write a CSV,
PDF or HTML report file on a timer; monitor events and uptime failures post
local notifications only. There is no named set of checks with thresholds, no
one pass/fail row recorded per run, and no outbound channel.

**Why it matters.** A watchdog that only speaks while someone is looking at the
Mac misses the case it exists for — an outage on a machine left unattended. The
scheduled report already proves the timer; the missing half is the verdict and
the delivery.

**What ships.** (a) A `ConnectivityCheckProfile` (gateway, DNS, one HTTP target,
optional speed) with thresholds, a schedule and a recorded pass/fail row per
run, built on the watchdog's probes and timer and the existing report timer —
one monitoring loop, not a third; (b) results in the monitor timeline, the combined report and,
optionally, the scheduled report; (c) optional, off-by-default delivery per
alert kind to a generic JSON webhook (with Slack and Teams incoming-webhook
shapes) and SMTP email, with a test button, cooldown batching, Keychain storage
and retry backoff. Payloads carry the event, metric and timestamp, never a full
scan.

**Acceptance.** Pure tests for next-run arithmetic and the pass/fail mapping (a
failing target fails the run, a skipped test does not); two simulated runs
produce two records and one trend row; a local HTTP test server receives
exactly one batched payload per burst with the expected shape, a 500 is retried
and surfaced, and the settings screen refuses a non-http(s) URL. Email uses a
transport fake, not a live SMTP run.

**Delivered 2026-12-07.** `ConnectivityCheckProfile` (ordered probes, clamped
5-minute–24-hour interval, optional latency limit), `ConnectivityCheckRun` with
a verdict that fails on any failed probe, passes on a pass with no failure and
is skipped when nothing ran, and `ConnectivityRunTrend` (n runs become n points
in one trend, not n rows). `ConnectivityRunBuilder` orders the probes, fills a
missing one as skipped, treats a silent gateway as skipped when HTTP passed
(ICMP is often blocked), and turns a latency-limit breach into a failed probe.
`UnattendedCheckService` runs due profiles on one 30 s loop, records the row,
posts a monitor event (`MonitorEventKind.connectivityCheck`, neutral for the
reliability score), and delivers a failure/recovery through `AlertBatcher`
(one merged payload per burst, then a cooldown), `DeliveryRetryPolicy`
(exponential backoff) and the injected transports: `URLSessionWebhookTransport`
(generic/Slack/Teams JSON) and `CurlEmailTransport` (the system `curl`, with the
SMTP password in a 0600 config file rather than argv). `UnattendedCheckStore`
keeps 30 days of runs in `unattended-checks.json`; `UnattendedCheckKeychain`
holds the webhook URL and SMTP password. The Automation settings screen edits
profiles, delivery and the recent runs, with a test button. Covered by
`Tests/UnattendedCheckTests` (verdict, schedule, assembly, trend, webhook
shapes and URL refusal, backoff, batching, MIME and curl config, a URL-protocol
stubbed delivery, a retried 500 and store round-trip). Not exercised here: a
real SMTP exchange and the settings screen in a GUI session.

### G36 — merged into G35

G36 (scheduled AutoTest profiles) and G35 (alert delivery) were two halves of
one loop: a check runs, records pass/fail, and tells someone when it fails.
Scheduling without delivery, or delivery without a scheduled check, leaves the
user with half a feature. Both now ship as **G35**, with one schedule model and
one result model; the scheduling evidence and acceptance are folded into G35
above.

### G32 — Zigbee network inspector (P3, M, hardware)

**Evidence.** WiFi Explorer Pro documents a Zigbee inspector; Airtool 2 captures
Zigbee traffic through compatible USB dongles (vendor docs, read 2026-12-06).

**LanFi today.** `ZigbeeAdapterProbe` opens a CC2652/CC2531-class adapter and
reads `SYS_VERSION` and `UTIL_GET_DEVICE_INFO`, so the Spectrum Hub can name the
adapter. It deliberately reads no frames, and the hub says so.

**What ships.** A read-only ZNP network scan through the adapter already listed
in the hub: active scan per channel, then PAN ID, channel, coordinator, device
count and RSSI per network in a small inspector. No sniffer firmware is
flashed, nothing is joined and no frames are stored. Without a compatible
adapter the inspector stays absent, exactly like the hub's other sources.

**Acceptance.** ZNP frame parsing and the scan request/response mapping are
covered by fixture frames; the no-adapter state is a pure test. The hardware
run is recorded as not exercised.

### Considered and not added

- **Wake-on-LAN** — already shipped (`WakeOnLANTests`, Device Shelf), so it is
  parity, not a gap.
- **Per-app data quota and schedule** (TripMode) — per-app/domain accounting and
  block rules already exist; a quota is a policy tool, not a diagnostic, and
  would need a background enforcer.
- **Network topology diagram with SVG export** (Link-Live 9.5) — needs a full L2
  topology; G15 gives one path, not a graph, and the honest version is a
  Link-Live-shaped artefact the project does not host.
- **iCloud sync of labels and ranges** (LanScan) — conflicts with the local-only
  storage rule every other store follows.
- **Cloud workspaces, remote agents, hosted baseline history** (Fing, Link-Live)
  — non-goal, same reason as the existing cloud rows.
- **REST API for scripts** (Fing Cloud API, PingPlotter Cloud API) — MCP 2.0
  already exposes the same data and actions with a local, account-free
  transport; a second HTTP surface would add auth without a new capability.
- **BLE/Zigbee packet capture through USB dongles** (Airtool 2) — hardware and
  sniffer-firmware bound; the BLE advertisement scanner already covers the
  inspector use case, and G32 scopes Zigbee to a read-only network scan.
- **Menu-bar trend histograms** (PeakHour, AirRadar) — the menu bar already
  carries a sparkline, alerts and the recommended channel; a histogram would
  duplicate the Monitor window.
- **"Size All Columns to Fit" shortcut** (WiFi Explorer 3.10.2) — the analyzer
  table already has Auto Size All Columns; only the command shortcut differs.

### Sources for this update

Read 6 December 2026.

- WiFi Explorer Pro 3 — <https://docs.intuitibits.com/wifiexplorerpro3/about>
  (inspectors for BLE proximity beacons, Zigbee, history, channel utilization
  and clients; side-by-side IE comparison), official release notes
  <https://www.intuitibits.com/release-notes/wifiexplorerpro3/> (3.10.2, July
  2026: Aruba CSV fields, Size All Columns to Fit), third-party 3.11 listing
  <https://macbed.com/wifi-explorer-pro> (Network Insights, 25–26 Nov 2026).
- WiFi Lens — <https://wifi-lens.shiinalabs.com/changelog> (v1.6.0 OSS,
  2026-09-09: aggregate spectrum heatmap, AP Radar, switchable panels; Pro
  1.6.0: anonymized Markdown timeline export),
  <https://github.com/ShiinaLabs/wifi-lens> (feature table, continuous
  observation).
- Airtool 2 — <https://www.intuitibits.com/products/airtool2>,
  <https://docs.intuitibits.com/airtool2/about-packet-captures> (BLE/Zigbee
  capture via compatible dongles; Hamina Clip, Oscium Nomad, WiFi Coconut),
  release notes <https://www.intuitibits.com/release-notes/airtool2>.
- NetSpot 6.1 — <https://www.netspotapp.com/help/netspot-6-1-for-windows-and-macos-minor-update>.
- PeakHour 6.2 — <https://peakhour.app/changelog/> (Wi-Fi Advisor, alerts,
  speed-test comparison), <https://peakhour.app/mac-network-monitor>.
- AirRadar 8.2.4 — <https://www.koingosw.com/products/airradar> (channel
  statistics, saved history, PNG graph/room export).
- WiFi Signal 4.5 — <https://www.intuitibits.com/release-notes/wifisignal>
  (AP-name support; menu-bar monitor).
- TripMode — <https://tripmode.ch/> (per-app limits, scheduler, reports).
- Fing Desktop 4.1 — <https://help.fing.com/hc/en-us/articles/4418318615442-Fing-Desktop-Release-Notes>,
  Cloud API <https://help.fing.com/hc/en-us/articles/30982839048220-Use-the-Fing-Cloud-API-with-your-own-scripts-and-tools>.
- LanScan — <https://apps.apple.com/us/app/lanscan/id472226235>,
  <https://iwaxx.com/> (presence, labels, iCloud sync).
- Network Radar — <https://witt-software.com/en/networkradar/> (change rules,
  notifications, email).
- PingPlotter 5.28.2 — <https://www.pingplotter.com/download/release-notes>,
  alert integrations <https://www.pingplotter.com/cloud/manual/alert-integrations/>,
  Cloud API <https://www.pingplotter.com/cloud/manual/api>.
- Little Snitch 6.5 — <https://www.obdev.at/products/littlesnitch/releasenotes.html>.
- NetAlly Link-Live 9.5 — <https://netally.com/user-guides/link-live/Content/RNs/Latest-LL-release-notes.htm>,
  monitoring/topology <https://www.netally.com/user-guides/link-live/Content/monitoring.htm>,
  reports <https://www.netally.com/user-guides/link-live/Content/reports.htm>;
  periodic AutoTest <https://www.netally.com/products/aircheckg3>.

## Sources

Read 2026-11-26.

- WiFi Explorer Pro 3 — <https://www.intuitibits.com/products/wifiexplorerpro3>,
  <https://docs.intuitibits.com/wifiexplorerpro3/about>,
  release notes <https://www.intuitibits.com/release-notes/wifiexplorerpro3/>
  (3.10 added PCAPNG export and restored passive scan on M5 Macs).
- Airtool 2 — <https://www.intuitibits.com/products/airtool2>,
  <https://docs.intuitibits.com/airtool2/about>,
  <https://docs.intuitibits.com/airtool2/advanced-settings> (slicing, dwell,
  5/6 GHz bands, PSC-only), <https://docs.intuitibits.com/airtool2/capture-using-a-sensor>.
- NetSpot 6 — <https://www.netspotapp.com/netspot-mac.html>,
  <https://www.netspotapp.com/help/netspot-wifi-heatmaps>,
  <https://www.netspotapp.com/help/netspot-6-0-with-multi-floor-planning/>.
- inSSIDer 5 / MetaGeek App — <https://support.oscium.com/hc/en-us/articles/360042833434-inSSIDer-5-for-Mac-Beta-User-Guide>,
  <https://support.metageek.com/hc/en-us/articles/16676518627735-MetaGeek-App-User-Guide>,
  <https://www.oscium.com/products/metageek-app>.
- Acrylic Wi-Fi — <https://www.acrylicwifi.com/en/wifi-analyzer>,
  <https://www.acrylicwifi.com/en/wifi-sniffer>.
- NetAlly AirCheck G3 Pro / EtherScope nXG / Link-Live —
  <https://www.netally.com/products/aircheckg3/>, <https://www.netally.com/products/etherscopenxg/>,
  <https://www.netally.com/products/link-live>.
- Ekahau AI Pro — <https://www.ekahau.com/products/ai-pro/>,
  <https://support.ekahau.com/hc/en-us/articles/41570999890833-Ekahau-AI-Pro-Overview>.
- Hamina — <https://hamina.com/product>, <https://www.hamina.com/>.
- iBwave Design — <https://www.ibwave.com/products/ibwave-design/>.
- Sidos — <https://www.sidos.com/sidos-deep-survey>, <https://www.sidos.com/>.
- eino Site Survey — <https://www.eino.ai/blog-posts/eino-launches-site-survey>.
- 7SIGNAL MCP — <https://www.7signal.com/blog/mcp-wi-fi-monitoring-use-your-network-data-inside-any-ai-tool>.
- WiFi Signal — <https://www.intuitibits.com/products/wifisignal>,
  <https://docs.intuitibits.com/wifisignal/about>.
- WiFi Lens — <https://wifi-lens.shiinalabs.com/download>,
  <https://github.com/ShiinaLabs/wifi-lens>, release v1.6.0 (read 2026-11-26).
  v2.1.0, the repository `docs/` and `.agents/` are covered by the research
  update of 5 December 2026.
