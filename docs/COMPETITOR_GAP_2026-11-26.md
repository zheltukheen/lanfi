# Competitor gap analysis — second pass, 26 November 2026

Status: **active backlog**. Baseline: LanFi 5.6.34 (build 117). G1, G2, G4, G4b,
G5, G6, G7, G8, G9, G10, G15 and G3 shipped on 2026-11-26/27 and are marked
below; the last scheduled slice, G11 (spectrum recording and replay), shipped on
2026-11-28. G12 was closed as **not planned** on 2026-12-01 (decision, not a
blocker — see its section), so nothing here is waiting on a helper any more.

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
| 20+ heatmap visualisations (SNR, noise, SIR, AP count, band) | NetSpot, iBwave, NetAlly AirMapper | ✅ signal, noise, SNR, AP count, SIR, band and throughput layers + pass/fail overlay; not the full 20-layer set | partly delivered (G9), latency and issue layers open |
| User-defined pass/fail validation profiles | NetAlly AutoTest, Sidos, Ekahau, iBwave, LanFi | ✅ per-floor profile (RSSI, throughput, latency) with PDF/HTML verdict | delivered |
| Network reliability score and problem history | WiFi Lens Pro | ✅ score, grade and ranked problems over the monitor window, also in the report | delivered (G10) |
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

Not delivered: latency and issue layers are still open, and interference
exists only as a prediction — a walk records the serving level, not the
neighbours. The picker, the coloured dots and the legend were not
viewed in a GUI session here.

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
(G3b) followed. Nothing in this document is now waiting on a hardware-free
slice: the remaining items are G12 (closed as not planned on 2026-12-01 — see
its section above), G13's capacity model (product-sized, and deliberately not
invented), G14 (not scheduled) and the “not delivered” notes under the shipped
gaps, which are depth rather than parity.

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
  <https://github.com/ShiinaLabs/wifi-lens>, release v1.6.0.
