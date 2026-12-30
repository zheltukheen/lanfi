# Changelog

## Unreleased

## 5.21.2 — 2026-12-30

- Combined mail checks and reports in DNS, router and Bonjour checks in Network Monitor, and columns and colors in Table settings.
- Fixed DNS restoration across network services and made failed restores retryable.
- Fixed noise-only charts, overlapping labels and empty Wi-Fi panels. Moved socket and traffic tables above secondary details.
- Preserved monitor and device selection across navigation and improved cancellation and stale-result handling.
- Expanded demo coverage and disabled automatic background checks in demo mode.

## 5.21.1 — 2026-12-29

- Stabilized the Visual Traceroute release test when a location result arrives before the lookup starts. This release includes the changes listed below for 5.21.0.

## 5.21.0 — 2026-12-29

### Wi-Fi and diagnostics

- Switching Wi-Fi interfaces during a scan now queues only the last choice. A cancelled scan cannot replace the current results or consume the next request.
- Back and Forward restore tool tabs. Diagnostics, DNS, Ping, traceroute and speed tests keep results tied to the original request and discard late replies after cancellation.
- Network Monitor distinguishes an empty result from a failed read and preserves the last successful data. Exports use the active tab and filters.
- The analyzer and tool inspectors distinguish unavailable measurements from zeroes. The first-run buttons and empty controller setup are easier to read.

### Site surveys and GPS

- Compare bands on a common scale. Signal and noise use their own readings, with separate messages for missing measurements and empty bands.
- Restore snapshots on the current floor, keep the last saved version after a write failure, and see an explicit warning for missing floor plan images.
- PDF reports include metric grids for blank plans, measurement scope and localized legends. Channel estimates distinguish Wi-Fi bands.
- GPS trips retain the map position during updates. Follow stops when you pan, and Fit Trip restores the full route. Failed saves can be retried.

### Roaming, security and clients

- Walk tests keep the same time window across navigation and copy the stopped interval as text.
- Known Networks reports the last successful read, distinguishes missing data from a failed read and creates guest QR codes using only the password you enter.
- Security Watch groups checks by source and shows partial evidence and failures. Client Analytics separates advertised counts from observed frames.

## 5.20.1 — 2026-12-28

### Fixed
- **Wi-Fi Analyzer layout and inspector stay truthful at any window size.**
  The inspector width and bottom panel height are clamped to the current
  window, so the table, headers and panel workspace remain visible and saved
  sizes no longer overflow. Inspector fields without measured data now read
  "Unknown" instead of "No" or a dash, country is always shown, and a vanished
  selection is stated explicitly. Raw Data now has a decoded-field column and
  a CSV export for the selected network with full raw hex, including unknown
  and malformed information elements. New strings are in all seven locales.
- **Advanced Tools keeps each console and reports real process results.**
  Switching tools no longer resets the console: arguments, output, previous
  result and a running task stay with the tool, and a second Run is rejected
  while one is active. Each form shows the full purpose, tool availability,
  status and time of the previous result, with Stop for an active run, a
  bounded scrolling output pane, and a visible error when Save fails. The
  runner drains stdout and stderr concurrently during the child run, so large
  output no longer blocks on a full pipe. Exit status, launch failure, timeout
  and cancellation are separate results; timeout and cancellation keep partial
  output. Catalog descriptions and hints are localized, and external links
  explain what LinkLiar and Wireshark do. New strings are in all seven locales.
- **HTTP Traffic and iperf3 show their exact scope and state.**
  HTTP Traffic now names the open file, total and visible request counts, and
  what both exports include. Status cells carry words (Success, Client error,
  Server error and so on) beside the code, so they read without colour. The
  inspector follows only visible rows; a filter change cannot leave a foreign
  request behind. Missing timing phases read as "—" and a missing entry time
  is no longer shown as zero or counted as zero in averages; recorded zero
  stays zero. Long URLs, headers and bodies wrap and scroll, and the redaction
  state is visible next to exports and Copy cURL. A cancelled older load can no
  longer change the current error or loading state. iperf3 separates the
  editable endpoint from the last measured one, labels Upload, Download and
  Bidirectional headlines, shows "—" for missing optional metrics, and keeps
  install state apart from measurement state. History rows are selectable and
  Copy follows the selected measurement; failed executables and unavailable
  installs report their own state. New strings are in all seven locales.
- **Port Scan, Subnet Calculator and NAT Test state exactly what they observe.**
  Port Scan rows now keep TCP and UDP apart by a protocol-qualified ID, label
  each state in words, report empty/loading/partial/complete/failed phases, and
  copy only the visible or selected scope. Its controls wrap into rows, the
  inspector follows the selected row and shows the full Detail, and an empty
  selection explains itself. Path Check stays an alias of the same screen.
  Subnet Calculator presents CIDR as the main result, shows the mask, prefix,
  network, broadcast, first/last usable and full address count without
  truncation, uses the special /31 and /32 wording, and marks Network class as
  a historical label. Invalid input clears the old result, and This Mac uses an
  injected interface report. NAT Test separates complete, partial and
  unavailable results, shows the public endpoint or its unknown state, never
  turns a missing answer into a port-preserved "No", notes that filtering was
  not probed, and says the result describes UDP mapping, not network security.
  Probe selection and report/probe/selected copy are scoped. New strings are in
  all seven locales.
- **Connections keeps socket, traffic and rule scope explicit.**
  Sockets and Traffic now share pure table presentations with stable row IDs:
  process groups keep their children through sorting, a filter that hides a
  child also hides its selection, and a reused PID cannot select another
  process. Summaries separate total, visible and selected rows, count unknown
  exposure or unknown process rows with a non-zero rate when they exist, and
  copy only the chosen visible or selected scope. Both tabs show their source,
  timestamp and read-only permission text; Traffic labels opt-in/watcher states
  and explicitly marks history totals as history, not current rates. Domain
  attribution names its source (HAR hint, reverse DNS or unknown) and shows
  uncertainty. Rules roll back on a failed save, keep the error on the same
  rule row, never show a failed enable/update as active, and preview the
  advisory action before an explicit Save; context-menu actions open that
  editor instead of applying immediately. New strings are in all seven locales.
- **LAN Scanner, Device Shelf and Switch Port Lookup show the exact result they hold.**
  The scanner now separates idle, scanning, loaded, empty and failed states,
  shows its interface, subnet and scan time, and keeps a failed scan's error
  apart from the last saved scan on disk. Selection follows the stable device
  ID, a missing row cannot fall back to another device, service details are
  bound to the selected device and cleared on a new scan, and the switch sheet
  keeps the device it was opened for. The Device Shelf reports saved, unsaved
  and failed writes instead of ignoring them, keeps a hidden row out of the
  inspector, moves from a scanned device or asset tag to the exact entry, and
  reports every label/export failure. Switch Port Lookup distinguishes idle,
  reading, unavailable, empty forwarding table, no MAC, not found and found;
  a partial or missing VLAN, port name or uplink is stated explicitly, and a
  read failure never shows the previous port as found. New strings are in all
  seven locales.
- **Uptime Monitor and Route Monitor keep their selection, period and target context.**
  Uptime targets now show pending, up, down, stale and paused states with the
  last check time, and the selected target, period and edit selection live on
  the shared monitor so they survive switching tools. The chosen period filters
  both the latency chart and the metrics; a period with no checks shows no
  values instead of zeroes, and the labels name the period. An empty target list
  has an Add button, and removing targets rolls back and reports the error when
  the store write fails, so no target disappears without being saved. Route
  Monitor names the active target separately from the draft target, shows the
  actual window and duration of the stored samples, and marks missing cells and
  an unknown loss value separately from zero. Its event list is labelled with
  the target whose events it holds, Stop keeps the series, a new run clears it,
  and thresholds and notification policy are saved per app with an injectable
  store for tests. New strings are in all seven locales.
- **Network Monitor keeps every tab's read state, source and scope separate.**
  Each of the eight tabs now has a generation token, so a late refresh cannot
  replace a newer result. A failed read keeps the previous successful data and
  its date next to the error, and an empty list or empty state is shown only
  after a read that succeeded. Every card names its source and last read time;
  Overview shows the traffic ledger date, and Reset warns that every day and
  interface is cleared. DHCP leases show active, renewal-soon, expired,
  infinite and unknown states against the ledger read time, with missing fields
  left explicit; DHCP policy, lease and IPv6 stay separate cards. Proxy and MTU
  are independent, and the MTU result keeps the tested target even if the field
  changes. Router services show responded, partial, none-responded and unknown
  outcomes; Bonjour separates observed, empty, denied and failed, and duplicate
  service IDs no longer collide in the list. The TCP/IP stack marks an unknown
  delta and a counter reset, and neighbors are grouped by interface so the same
  address on two interfaces stays distinct. Copy and Export now cover the active
  tab only, including Overview, with its own title, source and dates. New
  strings are in all seven locales.
- Back and Forward restore the selected tab in Connections, Network Monitor, Speed Test and LAN Scanner.
- Site Survey keeps the selected radio and its recorded samples when the radio disappears. A missing radio cannot silently be replaced by another access point.
- Clean builds of the test target no longer require an existing application module.

## 5.20.0 — 2026-12-28

### Fixed
- Known Networks distinguishes read failures from an empty list and retains the last successful snapshot.
- GPS Map tracks changes to pins, coordinates and the route without resetting the viewport. Fit Trip restores the full route.
- **Whois/GeoIP, SSL Certificate and Wi-Fi Calling name the exact result and its source.**
  Whois and GeoIP share one target and show two separate subresults, each with
  its own status, source and timestamp; a single successful half is marked as
  a partial result instead of a neutral status, and approximate geo data says
  so. My IP is an explicit mode that hides Whois and discards the stored result
  when the shared page is opened from the GeoIP alias. SSL names the real
  endpoint, check date and trust source, lists certificates leaf to root, and
  distinguishes an expired certificate, a not-yet-valid certificate, a hostname
  mismatch, an unknown issuer and transport/timeout failures without hiding
  them behind a trusted leaf; long subject/issuer values can be expanded and
  copied. Wi-Fi Calling keeps the MCC/MNC of the original run, explains invalid
  custom codes and unknown carriers, shows each resolver status with the date,
  marks a result that belongs to another carrier, and says that a resolved
  name is only the DNS half of Wi-Fi Calling. New strings are in all seven
  locales.
- **DNS Lookup and Propagation separate each result, scope and resolver change.**
  The lookup puts the domain, record type and resolver above one primary
  action, shows the benchmark and the system resolver switch as independent
  panels with their own state, and names the macOS system resolver path in
  results and copies instead of a generic "System". A failed or cancelled
  switch never reports success, a no-op plan does not ask for authorization,
  and the servers shown after a change are read back from the system rather
  than inferred from the plan or benchmark. Long TXT/MX/AAAA values and
  transport/failure details stay complete in the table details and in the
  copy; lookup, comparison, mail authentication, mail report and propagation
  copies have separate scopes and line counts, and a report is hidden when the
  domain or resolver changes. Propagation shows the expected value, actual
  answers, transport and resolver, and keeps empty replies and failures apart
  with a progress count from its resolver set; the chosen records tab and panel
  scope survive the Propagation alias and Back. New strings are in all seven
  locales.
- **Speed Test separates the active result, the history and the schedule.**
  One Run/Stop button drives networkQuality, a status line names the running
  stage, and the shown result carries its source (current, saved or previous
  while a new test runs), network/AP details, date and age. Download and upload
  stay equal metrics, latency and responsiveness state their units and meaning,
  a result without upload/grade says so instead of showing zero, and the history
  summary compares only the selected AP group with its own averages and deltas.
  The selected group now lives in the model, so it survives Back/Forward and a
  new run; a removed group falls back to All networks. Schedule Off is visible
  apart from the next-run time, and clearing history names the number of records
  and reports success or the A05 failure.
- **Traceroute and MTR share one active result with honest map and loss data.**
  Visual Traceroute keeps the zoom the user chose (Fit Route is an explicit
  action, and selecting a hop moves the map to that hop), draws legs over
  unmapped hops as dashed estimated paths, keeps the last located hop visible
  while locations resolve and shows the trace date. The Route and MTR tabs share
  one Copy action that reads only the visible tab, and a target follows the tab
  until that tab has its own result. MTR column headers, chart axis and copy
  text carry ms/% units and received/sent counts; unknown loss shows "—"
  instead of 0%, and only the target hop decides the verdict, so intermediate
  router loss leaves a healthy verdict unchanged.
- **Internet Check separates live state from selected history.** The header
  status always comes from the latest run, a history selection shows a
  "Viewing history" pill and its own time, network and Quick/Full mode, and the
  verdict is `unknown` instead of green when no check produced a usable result.
  A missing Wi-Fi/IP check leaves the This Mac path node pending, path check
  marks use palette roles, the captive portal diagnosis is tied to its report,
  and a Full run shows a speed result only when it belongs to that run or an
  explicit unavailable message. Running and speed progress use the shared
  status line. Ping breaks its chart line at probe timeouts instead of joining
  across the gap, and Continuous shows "Until stopped" as the actual plan.
- **Overview reads the live link and the full network set.** The Connection card
  uses only the saved connected network, labels the radio link rate separately
  from measured speed, shows the scan time and the path latency. The Wi-Fi
  landscape reads `allNetworks`, keeps its band/channel drill-down local, shows
  "Showing X of Y networks", gives a clearable breadcrumb and selects the same
  BSSID in the analyzer even when a table filter hid it. Quick actions skip
  unavailable tools, and the Location issue opens the permission prompt.
- **Probe and table screens share one action and status grammar.** Ping, SSL,
  DNS and HTTP Traffic now keep input on its own row, put Run/Stop and the
  secondary actions on the next row, and reserve a stable status zone with a
  progress indicator (`ToolkitProgress` decides between determinate and
  indeterminate). HTTP filters collapse to two rows in a narrow window, the
  request table and inspector stack instead of squeezing, and metrics use an
  adaptive grid. Survey's empty state uses `AppEmptyState` and `AppButton` with
  an adaptive onboarding grid. SSL status labels and the expired-certificate
  verdict are localized in all seven locales, DNS Compare now reports its
  running state, and DNS resolver refresh has an action again.
- **One router owns every jump to a main-window screen.** `AppRouter` now takes
  the destination from the menu bar, ⌘K palette, menu commands, global shortcut,
  deep link and in-app buttons; the request waits if the window is still closed
  and the latest request wins before mount. Unavailable tools and retired panels
  fall back to a safe screen. Roaming Test keeps its walk window and loss probe
  in an app-level session, Advanced Tools keeps one console per tool across
  picker switches, and the MCP live-action poller starts once at app level.
- **Settings pages share one contract and show their real state.** The Settings
  window resizes instead of locking to a fixed frame and restores the saved
  section with a General fallback. The Wi-Fi page treats a saved scan adapter
  that disappeared as unavailable, falls back to the system default with a
  warning and reset action, writes "Scan automatically on launch" through
  `AppSettingsStore`, and shows the real Location permission state. Notification
  sections show the current macOS consent, the schedule card shows off,
  incomplete and active states with save confirmation, unattended checks show
  the next run and save feedback, color rules can move up or down to change
  priority, expression columns preview the real formatter output, hardware and
  controller pages show last read and reachability, MCP copy buttons reset their
  confirmation and show the snapshot file state, Privacy lists the stored folder
  and monitor retention, and the licence list searches locally. Menu-bar
  readings show "—" instead of 0 when no fresh measurement exists, and each
  popover card opens its screen even with the main window closed.
- Validation and capture error messages now come from the localization catalog, and status elements expose text alternatives (`Error`, tone words, port state) for VoiceOver and readers who cannot rely on colour.
- Shared table sorting now has direct coverage for nil-versus-zero ordering, descending order, stable ties and grouped sections; `AppTableGrouping` moved to `Views/TableSorting.swift` so the sorter is tested without a window.
- `WiFiSettingsView` now switches the scan interface through `AnalyzerViewModel.selectScanInterface` instead of writing the preference directly, so changing it in Settings performs the same immediate interface switch as the toolbar.
- `ToolHistory` now stores `ToolVisit` values with an optional subroute, and `ToolkitViewModel.select` can record that subroute without changing the persisted tool selection. The selected subroute is saved as `tool/subroute` and restored for Connections rules, SpeedTest history, Network Monitor tabs and LAN Scanner tabs.
- **One-shot tool models use one cancellation contract.** Traceroute, DNS
  propagation, NAT, DNS benchmark, captive-portal, resolver-health and TLS
  interception models, plus every Security Watch audit model, snapshot their
  inputs at run start, bump a run ID before awaiting, and check it before
  publishing a result, error or cleanup, so a stopped, cleared or replaced run
  cannot overwrite a newer one. Network Monitor's async loaders discard a late
  response when the tab changed, and Security Watch cancels a previous batch
  before starting a new one.
- **First-run and Location permission no longer prompt on launch.** The allow
  button requests access explicitly, “Continue without access” finishes onboarding
  without claiming permission, the banner appears only for Wi-Fi identifier
  dependent tools, and the privacy copy names local storage and on-demand external
  calls.

## 5.19.0 — 2026-12-25

### Changed
- **The retired Homebrew tap says so.** `zheltukheen/homebrew-lanfi` still
  served the 1.6.0 cask with the old `wifa` download URL when users ran the
  short `brew tap zheltukheen/lanfi`. That cask now carries `disable!` with the
  correct tap commands, and the tap README marks it as retired and links to
  the install steps in the main repository. `docs/DISTRIBUTION.md` describes
  the current state of the old repository.
- Overview groups link, internet and throughput together. Selecting a band or
  channel filters the adjacent network list. Open a radio in the analyzer
  and return to the same selection with Back. Channels with the same number
  on different bands now have separate counts.
- Tool navigation supports Back and Forward with Command-[ and Command-].
  Search can open MTR, DNS Propagation and Traffic directly.
- Workload estimates use speed tests from the connected Wi-Fi network.
  Attributed speed results link to that network’s history.
- DNS resolver benchmarking opens on demand. Whois and GeoIP wait for an
  explicit lookup. Edited subnet addresses immediately replace stale results.
  Empty tables distinguish loading from a filter with no matches.
- The sidebar and command palette share search ranking. Wi-Fi panels use the
  same names, icons and saved identifiers across menus, tabs and the palette.
  Tab strips drop icons or switch to a picker when space is tight.
- The Wi-Fi toolbar adapts to long labels and shows a single-line signal.
  Survey zoom controls and the legend occupy separate space. Speed test
  results and history use the shared tab strip.
- **Design tokens now cover the last hand-written surface and type values.**
  `Theme.Surface` names the window, panel and card fills plus the text drawn
  on an accent fill (`onAccent`, `onAccentMuted`); `Theme.Typography` gains
  `bodyText` (callout) and `captionEmphasis` (semibold caption);
  `Theme.Layout` names the sheet-header glyph slot, the disclosure chevron,
  the menu-bar popover and sparkline sizes, and the ⌘K palette frame. The
  views use these roles instead of `Color(nsColor:)` and literal `.white`,
  and `DesignTokenLintTests` fails on a new literal system fill, callout
  font or semibold caption.
- **The toolkit detail header is no longer clipped by a 28 pt frame.**
  `ToolkitHeaderBar` set a fixed height, but its two-line title block (the
  tool title and its section) needs about 36 pt, so the heading spilled over
  the divider. It now sets a minimum height and leaves single-line strips at
  the toolbar size.
- **Shared controls stop truncating long localized labels.** `AppButton` and
  `AppBadge` scale a one-line label slightly instead of cutting it off, and
  `AppListRow` wraps its title to two lines, so German, French and Russian
  tool names stay readable in a narrow sidebar.
- **Shared controls speak the UI language to VoiceOver.** `AppIconButton`,
  `AppChip` and `BandChip` passed `"On"`, `"Off"` and `"Band …"` as plain
  English strings, and the menu-bar label announced Throughput, Signal,
  Quality, Latency and Sparkline shown in English; all of them go through
  `String(localized:)` now, with the new keys in all seven locales.

### Fixed
- **Recent targets contain only normalized addresses that were actually run.** Typing updates a draft without touching history; a submitted target is recorded after validation as a lowercased `host[:port]`, invalid input is ignored, and “My IP” is never stored. The shared target field no longer overwrites a running tool's host or records values on Enter before validation.
- **Visual Traceroute keeps each route's hops, locations and copy text tied to that route.** A new run, Stop or Clear invalidates old geo lookups and stream events; locations are applied by hop address and generation, deduplicated and cached by address. Tracing and location lookup are separate phases, progress follows streamed hops, partial hops survive a timeout, UDP fallback runs when ICMP is silent, and the map labels locations as approximate. `isPublic` now handles IPv6, and copy text uses the traced host and TTL order.
- **Speed Test has one owner for manual, scheduled and Internet Check runs.** A second caller gets an explicit busy result instead of starting another `networkQuality`; Cancel stops the active process and keeps the previous report, Clear drops late results, and history is cleared only after the run finishes. Results are timestamped at start, attributed only when the Wi-Fi AP did not change, and a failed scheduled attempt waits for the next interval instead of retrying every minute.
- **TLS, Whois, GeoIP and iperf3 run against the endpoint they display, and Stop cancels the real work.** A port embedded in the address is used for the probe; a conflicting Port field is corrected in place and the run waits for confirmation. The recent list records only the normalized target that was accepted, GeoIP keeps “My IP” as a separate mode, and a late success or failure from a stopped or cleared run cannot overwrite a newer run. The TLS inspector stops its URLSession task on cancellation, and iperf3 terminates and reaps its child process.
- **Wi-Fi Calling results stay tied to the carrier that was checked, and iperf3 records history only for completed runs.** A check captures the selected carrier and labels its result with that carrier, so changing the picker cannot present the old carrier's answer as the new one. The iperf3 Run snapshots the server, port, direction and duration for the worker, locks the controls while measuring, and appends to history only from the active completed run; installation keeps its own lifecycle.
- **Network comparison rows no longer stress type inference.** `NetworkComparisonTable.rowText` computes each optional column as a `String` first, then joins an explicit `[String]` array, so the Release build compiles it reliably.
- **HTTP Traffic drops old data and uses one filter scope.**
  Loading a new file clears the previous capture and all filters before parsing,
  so a failed load cannot leave old exports active. Insights, the Markdown
  report and CSV now read the same filtered rows as the table, and export write
  errors are shown instead of silently keeping the old file.
- **DNS Lookup keeps results and comparison tied to the current question.**
  A new lookup clears the previous resolver comparison. Editing the name or
  record type hides an old answer or comparison instead of letting Copy use it,
  and a late answer after Clear cannot overwrite a new lookup.
- **Ping keeps samples and statistics tied to the host that was pinged.**
  Stopping or starting a new ping invalidates the old run, so a late reply cannot
  appear in the new series or finish its state. Statistics keep the submitted
  host when the field is edited, and `PingService` drops a sample that arrives
  after cancellation.
- **Speed history, workload verdicts and survey points keep the measurement context.**
  History now separates the network key from the access-point key (BSSID,
  interface, band, channel), so two radios with the same SSID no longer share
  one latest result. The dashboard labels the test time and shows a stale
  measurement instead of a confident workload verdict. A survey point is
  updated only when its network, interface and gateway are the same before and
  after the run.
- **Internet Check separates viewing history from the live menu status.**
  Opening the screen no longer starts a check or a captive-portal probe. A
  selected history report is shown only on that screen; the menu bar and live
  status always read the latest completed run, and a “Follow latest” action
  returns to it. Running a check uses a generation token and can be cancelled.
- **Channel advice respects router limits or says why it cannot.** The advisor
  now scores all candidates before applying generation, regional, controller
  and Country IE limits, returns an explicit no-advice state on an empty
  intersection instead of silently ignoring a plan, and marks unknown region
  or current-width scores as preliminary. Scoring, regulation, overlap and the
  RF overview now share one channel span geometry.
- **Table filters no longer hide the live link or shrink the environment.** The
  analyzer keeps a full measurement set apart from the filtered table and
  stores the connected network from the last successful scan. Menu bar facts,
  alerts, GPS pins, security/mesh/6 GHz audits, Known in-range, protocol
  coverage and default exports use the full set; an archive keeps its own data
  and does not replace the system link.
- **Channel rankings and per-AP advice now name their scope.** Band-wide quiet
  channels in Insights and RF Overview are labelled separately from advice for
  one access point. The advice shows generation, region and which restriction
  shaped it, and a small score gain below the 10-point threshold is no longer
  described as “already the best”.
- **A stale scan can no longer change another workspace mode.** Each scan is
  tied to a generation, interface and mode token, and every publication
  (rows, errors, BSSID, timestamp, health and `isScanning`) checks it. Loading
  an archive, returning to live, switching radio/mode or seeding demo data
  invalidates in-flight work; a radio change during a scan waits for the old
  scan to finish before starting the next one. Interface, BSSID and time come
  from the same measurement.
- **Paused or archived Wi-Fi data no longer looks stalled.** The workspace
  distinguishes the first running scan, a successful empty result, pause,
  passive/directed mode, archive, stale active data, permission, hardware,
  filters and failure. Pause and archive show the saved time and a Continue
  or Refresh action instead of the stalled warning, duplicate banners are
  suppressed, and the stale banner text is localized in all seven languages.
- **Archive sessions no longer overwrite live annotations.** Opening a saved
  session kept a working copy in the live `AnnotationStore`, and the next
  debounced save wrote it to `annotations.json`. Sessions now edit their own
  copy, save to the session file explicitly, and ask Save / Discard / Cancel
  when an archive with unsaved edits is left. `AnnotationStore` has one queue
  owner, single-writer revisions and a throwing `flush()`.
- **A floor plan image and its survey JSON are published together.** A new
  floor plan is written under a fresh name first, and `survey.json` points at
  it only after that write succeeds; a failure keeps the previous pair and a
  retry commits the new one. Point edits no longer touch the PNG, missing and
  absent images are distinct, and replacing a plan with existing points warns
  that normalized coordinates and the stored plan width stay, while the survey
  offset is recalculated and the width may need a new calibration.
- **Survey saves stop re-reading every floor.** The catalog updates only the
  saved floor by id, keeps the newest-first order, and the initial load reads
  the directory once. A failed save stays dirty, and the app delegate and main
  window close guard call the exit gate: a pending failed write offers Retry or
  Cancel, and Cancel stops the close or quit.
- **Local data errors are no longer swallowed.** User JSON stores distinguish a
  missing file, a refused read, malformed JSON, an unsupported version, a
  refused write and a refused delete, keep old flat files readable, and refuse
  to overwrite a damaged history with the next autosave. History lists and the
  session picker show valid entries next to the count of unread files and
  explain failed saves, clears and deletes.
- **Channel recommendations follow the local regulatory domain.** The channel
  list ignored `regulatory-db.txt`, so in Russia a clean channel 100 could be
  suggested even though channels 100–128 (5480–5650 MHz) are prohibited there.
  Recommendations now take the country code advertised by the scan, check the
  whole channel width against the allowed ranges (80 MHz at channel 100 does
  not fit, 80 MHz at channel 132 does) and only fall back to a DFS channel
  when every non-DFS channel is too crowded. The bundled database parser also
  reads fractional bounds such as 2483.5 MHz now, so the 2.4 GHz rules for
  Russia are no longer skipped, and the channel advisor no longer uses a
  prohibited channel from a Country IE or controller list over local rules.
- The inspector only samples the connected access point. Selecting a nearby
  radio, loading a session or previewing demo data no longer shows the Mac’s
  live transfer rate as if it belonged to the selected network.
- General settings changes survive reopening the window without rolling back
  other preferences. The scan timer, menus and settings share interval choices
  and accept decimal seconds from 0.5 through 60.
- Opening a Wi-Fi panel or searching networks from another tool now routes to
  the analyzer. Interface discovery shows progress before its first result.
- Corrected 20 reordered format strings in Russian, Japanese and Simplified
  Chinese. The localization audit now checks argument positions and types.
- The menu bar shows numeric quality, latency and route latency values again.
- Survey edits are saved before changing floors, leaving the survey or quitting.
  Failed saves, report exports and CSV reads now show an error. Editing points
  no longer rewrites the floor plan image.
- The live survey, PDF and PNG share one fitted plan rectangle. PNG and SVG
  preserve wide plans and bound the height of tall exports to 3200 pixels.

- **Error banners name the action that failed.** Screens that put
  `error.localizedDescription` straight into a banner, status line or file
  alert now wrap it in a localized message (export, capture, remote scan,
  comparison, route and discovery failures), so a reader sees what failed,
  not only the system text. The new format keys are in all seven locales.
- **Sheet and footer buttons use the shared `AppButton`.** The remote capture
  sheet, sensor discovery, blank plan and report sheets, survey planning,
  live capture, hardware spectrum, monitor and tool console had their own
  `.bordered`/`.borderedProminent` buttons with separate busy spinners; they
  now use `AppButton`, which also keeps the busy state disabled.
- **Insights no longer claims a clean drift or security result it cannot
  know.** A baseline scan that was deleted out of the saved list is reported
  as no longer available instead of showing an empty picker, and an empty
  security audit reads “No security data in this scan, so nothing was
  audited.” instead of a green all-clear.
- **More destructive actions ask first.** Deleting a remote sensor, a custom
  filter, the active filter, a coloring rule and a connection rule, plus
  “Clear history” in the speed test and iperf3 screens, now open a confirmation
  dialog with what will be removed.
- **Rigid grids and fixed fields adapt to the window.** The overview tiles and
  actions, the Insights summary, Wi-Fi 7, security and channel rows, and the
  survey legend bar use adaptive grids instead of fixed columns; the
  multi-floor cards size themselves to the view and stay on screen; fixed
  300/260 pt fields in live capture, the blank-plan sheet and the sensor
  editor use minimum and maximum widths; the device shelf inspector can
  widen.
- **The device shelf does not invent asset dates.** “Purchased” and
  “Warranty ends” show “Not set” with a Set date button instead of a date
  picker pre-filled with today.
- **The exported heatmap keeps the plan's proportions.** The PNG export fits
  the floor plan into the image at its own aspect ratio and draws the heat
  grid, walls, APs and points in the same fitted rectangle.
- **Comparison and device tables support ⌘C and a context menu.** The
  network comparison table, the two-network diff and the device shelf pass a
  row text to `AppTable` and offer Copy SSID, Copy BSSID, Copy row and
  Copy details; `AppTable`'s row-menu initializer now accepts `copyText`.
- **Security Watch no longer reports “all clear” before a scan.** With no
  networks in the analyzer the screen showed the green “No twin or downgrade
  signatures” card and a green “No alerts” pill, because both only checked for
  an empty alert list. An empty scan now shows a neutral “No scan yet” state
  and pill.
- **The overview stops claiming a stable signal without a Wi-Fi link.** The
  “Everything looks fine: online, stable signal and no leaks” line now needs
  a connected network, so an Ethernet-only or idle Mac no longer reads it as a
  measured Wi-Fi result. The latency line uses `ToolkitFormat.milliseconds`
  instead of whole milliseconds.
- **Survey clears ask first.** “Clear Rooms”, “Clear Zones”, “Clear Cutouts”,
  “Clear Predictive APs” and “Clear Walls” in the Structure menu wiped the
  drawing on one click; they now share a confirmation dialog, like “Clear
  Points” in the file menu.
- **Saved-networks screen distinguishes empty from error.** An empty preferred
  network list was assigned to the error banner, so the “No saved networks”
  empty state could never appear; the banner is gone and a failed CSV/JSON
  export now shows its own message instead of being dropped by `try?`.
- **Uptime target removal from the recent-checks header asks first.** The
  inline trash button deleted the target and its history directly, bypassing
  the confirmation the list and context menu already use.
- **Busy buttons use the shared spinner.** DNS lookup, speed test and NAT test
  buttons now pass `isBusy` to `AppButton` (the speed test no longer draws a
  separate `ProgressView`, and NAT no longer swaps its title to “Checking…”).
- **Exported scan file names no longer depend on the user locale.**
  `fileTimestamp()` now formats with `en_US_POSIX` and a Gregorian calendar,
  so a non-Latin calendar cannot change the digits in the file name.
- **Destructive actions ask before they act.** “Remove all” in the connection
  rules, deleting a survey variation (it sat beside a confirmed Restore with no
  confirmation at all), resetting the Security Watch baseline, resetting the
  traffic ledger in Network Monitor and “Forget this device” in the device
  shelf inspector all went through on one click. The first four now open a
  confirmation dialog, the inspector forget routes through the same dialog as
  the shelf context menu, and the survey file menu’s “Clear Points” uses the
  dialog the inspector already had. A variation can no longer be saved with an
  empty name, and its delete button has an accessibility label.
- **Live capture stops the capture it started.** The form stayed editable
  while a capture was running, so choosing another output file made “Stop”
  target a path tcpdump never wrote; the form (and the trigger fields while
  waiting for a BSSID) is now disabled until the capture ends, and Stop uses
  the URL saved at start.
- **Offline capture reports export failures and ignores a second parse.** The
  JSON and CSV exports dropped write errors with `try?`; a failed write now
  shows a danger banner. “Open Capture…” is disabled and `load` ignores a
  second request while a capture is parsing.
- **Security Watch counts every deauth burst in the window.** The list kept
  only the last 20 events before counting them and then printed that number as
  the window total; the count now covers the full window and only the list is
  capped at 20 rows.
- **“Open” no longer reads as an adjective on action buttons.** The catalogue held
  `Open` as the security state in de, fr, ru and zh-Hans, so the menu-bar and
  overview buttons that open a view said “Offen”, “Ouvert”, “Открытая” and
  “开放” instead of “Öffnen”, “Ouvrir”, “Открыть”, “打开”; Spanish and Japanese
  had the opposite problem. `Open` is the verb again in every locale,
  `Open network` is the unencrypted-network label (in the four locales that
  translated it as a verb), and the port scan uses its own `Open port` key.
- **Three dialogs and the raw-data table no longer ship English literals.** The
  snapshot hint, the “Save snapshot” dialog’s description and the ID, Length
  and Information Element column headers were plain `String` assignments that
  never reached the catalogue; they go through `String(localized:)` now, with
  entries in all seven locales. `scripts/localization_audit.py` scans
  `messageText`, `informativeText`, `addButton(withTitle:)`, `.title`/`.message`
  and header-cell literals too, so the next one fails the strict audit.
- **Resolver health strings have translations.** The new Security Watch audit
  calls `String(localized:)` for twelve messages — the summary line, the
  reachability, duplicate-server, order-tie, missing-default and
  interface-without-resolver findings, the section title and its explanatory
  text — but none of them had a catalogue entry, so they appeared in English in
  all seven languages. All twelve are in every locale now; the strict audit
  reports 3995 keys and no gaps.

## 5.18.0 — 2026-12-20

### Added
- **Formatted Sparkle release notes.** The release workflow still builds notes from `CHANGELOG.md` since the previous published GitHub release, and `scripts/make_appcast.py` now converts that markdown into styled HTML for the appcast description: headings, lists, inline code, links, collapsible carried versions and a compact install/verify section, with light and dark mode support.
- **Removed the fixed in-app What's New sheet.** Release highlights live in the Sparkle update window and the GitHub release instead of the bundled `whats-new.md` excerpt.
- **Resolver health audit in Security Watch.** Parses `scutil --dns` into
  default and scoped resolver blocks (domain, nameservers, search domains,
  order, reachability, interface, mDNS and Supplemental flags) and reports
  unreachable nameservers, duplicate servers, equal-order ties, a missing
  default resolver and a default interface without a resolver. It is a
  configuration snapshot and does not send DNS queries. Covered by
  `ResolverHealthAuditTests`; the card was not opened in a running app.
- **Encrypted DNS audit in Security Watch.** Reads the active interface from
  `scutil --nwi`, the DHCP lease option 162 (DNR), queries the lease's own
  resolver for `_dns.resolver.arpa` TYPE64 (DDR) with `dig`, and flags a
  loopback nameserver from `scutil --dns`. Advertised intent is not reported as
  proof that queries are encrypted; timeouts and refusals stay not determined.
  Covered by `EncryptedDNSAuditTests`; the card was not opened in a running
  app.
- **Sectioned Security Watch.** Cards are grouped under flat section headers
  (Network checks, System exposure, Privacy, Wi-Fi beacons) without nested
  cards, following the dashboard brief.
- **Private Wi-Fi address audit in Security Watch.** Compares the Wi-Fi address
  in use from `ifconfig` with the hardware address from
  `networksetup -getmacaddress <device>`, including the locally administered
  bit test and masked-address guard. The verdict describes the address in use
  and never claims the root-only Off/Fixed/Rotating setting. Covered by
  `PrivateWiFiAndLinkMediaAuditTests`; the card was not opened in a running
  app.
- **Link media and MTU audit in Security Watch.** Reads `ifconfig -a`,
  `networksetup -listallhardwareports`, `-getMedia`, `-getMTU`, `ifconfig -m`
  and the default route. Reports slow or half-duplex links on gigabit-capable
  adapters, forced media mismatches, MTU drift and tunnel MTU close to or above
  the parent MTU. Wi-Fi speed and duplex stay not reported. Covered by
  `PrivateWiFiAndLinkMediaAuditTests`; the card was not opened in a running
  app.
- **Check all button in Security Watch.** The summary header starts every
  on-demand audit at once and disables itself while any check is running.
- **Configuration profiles audit in Security Watch.** Reads
  `system_profiler SPConfigurationProfileDataType -json`, lists installed
  profiles with payload types, flags network or security payloads (DNS,
  Wi-Fi, proxy, web content filter, VPN, restrictions, security payloads) and
  profiles that cannot be removed without a password or MDM. It reports the
  verification state the system gives and does not claim to validate a
  signature. Covered by `ConfigurationProfilesAndSharingExposureTests`; the
  card was not opened in a running app.
- **Sharing exposure audit in Security Watch.** Reads AirDrop discoverability
  from `com.apple.sharingd`, the Screen Sharing and File Sharing launchd jobs
  (plus `print-disabled system` overrides), the `com.apple.nat` file, `bridge100`
  and the IP forwarding sysctls. IP forwarding alone is reported as not proof
  of Internet Sharing; unset AirDrop preferences are reported as the system
  default. Covered by `ConfigurationProfilesAndSharingExposureTests`; the card
  was not opened in a running app.
- **Resolution overrides audit in Security Watch.** Reads `/etc/hosts`,
  `/etc/resolver` files and the search domains from `scutil --dns`. Reports
  active hosts entries, overrides of Apple and `.local` names, per-domain
  resolver files and a `local` search domain. Unreadable files are reported as
  not determined, never as empty. Read-only; no DNS query is sent. Covered by
  `ResolutionOverridesAndExtensionsAuditTests`; the card was not opened in a
  running app.
- **System extensions audit in Security Watch.** Parses
  `systemextensionsctl list` by category (network, endpoint security, driver),
  with team ID, version and activation state. Third-party extensions are listed
  as installed capability, not as proof that traffic passes through them;
  disabled ones and unreadable output get their own calm wording. Covered by
  `ResolutionOverridesAndExtensionsAuditTests`; the card was not opened in a
  running app.
- **Network shares audit in Security Watch.** Reads `mount`, `smbutil statshares
  -a -f json` and `nfsstat -m` to list mounted network shares, SMB dialect,
  signing and encryption as reported by the session, and NFS version and
  authentication options. Unparseable `smbutil` output is reported as not
  determined, never as signing off. Read-only; no file is opened and no server
  is contacted. Covered by `NetworkSharesAndClockSyncAuditTests`; the card was
  not opened in a running app.
- **Clock sync audit in Security Watch.** Runs `sntp -t 3 time.apple.com` and
  reports the offset with its error bound, classifying aligned, off (> 5 s)
  and far off (> 300 s), plus timeout, DNS, rate-limit and clock-select
  failures. It does not change the clock and needs no admin rights; the
  unauthenticated NTP caveat is shown in the card. Covered by
  `NetworkSharesAndClockSyncAuditTests`; the card was not opened in a running
  app.
- **Firewall and listener audit in Security Watch.** Reads the Application
  Firewall state, block-all, stealth mode and signed-software settings
  (`socketfilterfw` with `system_profiler -json` fallback), TCP listeners from
  `netstat -anv -p tcp` (loopback, link-local, interface-bound and wildcard),
  and the Remote Login launchd job. `pf` is reported as not observable without
  administrator rights, never as off. Unreadable firewall state is reported as
  not determined. Covered by `FirewallExposureAuditTests`; the card was not
  opened in a running app.
- **VPN routing and split-DNS audit in Security Watch.** Parses
  `scutil --nc list`, `scutil --nwi`, `scutil --dns`, `ifconfig`, `netstat -rn`
  and `route -n get`. It reports tunnel-like interfaces, connected VPN services,
  full-tunnel shadow-default routes (`0/1` + `128.0.0.0/1`), split routing,
  domain-specific and scoped resolvers, and unknown interface attribution as
  configuration observations only. Covered by `VPNRoutingAuditTests`; the card
  was not opened in a running app.
- **BSS Load, WMM, RSN and RSNXE detail decoding.** BSS Load (EID 11) shows
  station count, channel utilization and admission capacity; WMM (EID 221)
  decodes U-APSD and the four access categories; RSN decodes the group
  management cipher and extra capability bits; Extended Capabilities detects
  Beacon Protection at bit 84; RSNXE shows higher capability bits. Covered by
  `AdvancedInformationElementTests`.
- **DHCP and system DNS cross-check.** The DHCP policy check now also reads
  `scutil --dns` and the manual DNS setting for the interface's service
  (`networksetup -getdnsservers`). It reports a mismatch between DHCP search
  domains and the effective resolver, manual DNS overrides (described as a
  supported override, not a fault), repeated nameservers across resolver
  entries, and link-local DNS servers. Parsers and findings are covered by
  `DHCPConfigurationAuditTests`; the card was not opened in a running app.

## 5.17.0 — 2026-12-18

### Added
- **WPS audit card in Security Watch.** `WPSAuditAnalyzer` reads the WPS
  attributes already decoded into element 221 detail lines: WPS state, PIN
  methods, AP Setup Locked, Selected Registrar and malformed attributes. The
  card uses calm wording: WPS values are self-reported, an absent element is
  not proof WPS is off, AP Setup Locked is a mitigation not disablement, and
  Selected Registrar is a transient window. `NetworkModel`'s convenience
  initializer accepts WPS and information elements for fixtures.
  `WPSAuditTests` covers the cases; the card was not opened in a running app.
- **Redaction hardening for exported reports.** `ReportRedactor` now also
  removes URL userinfo (`user:pass@`), common secret query/fragment values,
  `Authorization`/`Cookie`/`X-API-Key` headers, SSID lines, and UPnP XML
  free-text tags such as `friendlyName` and `NewPortMappingDescription`. Tests
  cover PAC URL userinfo/query, headers, SSID and UPnP values, plus idempotence.
- **DHCP option 119 wire parser.** `DHCPDomainSearchParser` decodes RFC 3397
  compressed domain-search lists with a bounded loop, rejects self/forward
  pointers, truncated labels and plain ASCII, and returns nil for malformed
  input. The text form `domain_search (dns_namelist): {…}` is covered too.
- **MCP tools for neighbors and DHCP policy.** `lanfi_neighbors` returns the
  IPv4/IPv6 neighbor tables with duplicate-IP, incomplete, locally administered
  and malformed findings. `lanfi_dhcp_policy` takes an optional `interface`
  (default `en0`) and returns the accepted DHCP lease plus policy findings.
  Both are local-only read tools; the registry now has 47 tools. `docs/mcp.md`
  and payload tests are updated.
- **DHCP policy check in Network Monitor.** `DHCPPacketParser` reads the text
  form of `ipconfig getpacket` without root and extracts address, mask,
  routers, DNS servers, server identifier, lease time, domain and option 121
  presence. `DHCPConfigurationAuditAnalyzer` flags an off-subnet router or
  server, duplicate router/DNS entries, off-link DNS (informational, public or
  private), short/infinite/missing lease time and router shadowed by option
  121. The DHCP & IPv6 tab has a read-only card; findings say that only the
  accepted reply is visible without root. `DHCPConfigurationAuditTests` covers
  the vectors. The card was not opened in a running app here.
- **MCP probe gate and output cap.** `MCPProbeGate` serializes long-running
  probes and bounds total active probes to four, returning an actionable
  `isError` when busy. `MCPOutputBudget` caps results at 24 KB on a character
  boundary with an honest truncation marker. `MCPLimitsTests` covers the cap
  and gate; `MCPArgumentValidator` stays in front of handlers.
- **Redacted report export from Network Monitor.** `ReportRedactor` replaces
  IPv4/IPv6 addresses, MAC addresses, `.local` hostnames, emails, user paths
  and secret-like values with deterministic aliases (`ip-1`, `mac-1`, `host-1`,
  …), so equal values keep the same alias. The header now has a `Report` menu
  with Copy report (⌘⇧C) and Export report… (⌘⇧E), which opens `NSSavePanel`
  as a sheet with a modal fallback, writes Markdown safely (staging in an
  item-replacement directory when replacing), reports errors with an alert and
  announces success to VoiceOver. `ReportRedactorTests` covers correlation,
  IPv6 zones, determinism and file replacement. The menu was not opened in a
  running app here.
- **WPS attribute audit in the IE parser.** `InformationElementParser` now
  decodes WPS State (0x1044), AP Setup Locked (0x1057), Selected Registrar
  (0x1041), Device Password ID (0x1012), Configuration Methods (0x1008),
  WFA Version2 (0x1049) and trims trailing NULs from WPS strings. Truncated or
  wrong-length TLVs reject the whole attribute set instead of trusting partial
  data. New `ParsedIEInfo` fields expose state, lock, registrar, methods and
  version; tests cover the vectors.
- **Neighbor Report element (IE 52) parser.** `NeighborReportParser` decodes
  the 13-byte body, little-endian BSSID Information bitmap, operating class,
  channel, PHY type and optional subelements, and stops safely on truncated or
  overrunning data. `InformationElementParser` renders IE 52 as a Neighbor
  Report element; `NeighborReportParserTests` covers minimal, subelement,
  truncated and unknown-subelement vectors.
- **MCP argument validation.** `MCPArgumentValidator` checks unknown keys,
  missing required fields, JSON types and schema bounds before a handler runs,
  and returns an actionable `isError: true` result. Unknown tool names remain
  JSON-RPC `-32602`. `MCPProtocolTests` covers unknown, wrong-type and missing
  arguments.
- **Neighbors tab in Network Monitor.** Reads the kernel `arp -an` and
  `ndp -an` tables without root and sends no packets. `ARPTableParser` and
  `NDPTableParser` handle incomplete entries, `%en0` suffixes, permanent
  entries and malformed MACs; `NeighborTableAuditAnalyzer` reports duplicate
  IPs with different link-layer addresses, incomplete entries, locally
  administered addresses (informational, not spoofing) and unreadable
  addresses. `NeighborTableAuditTests` covers the cases. The tab was not
  opened in a running app here.
- **802.11 IE parser coverage.** `InformationElementParser` now names OWE,
  FT 802.1X/PSK SHA-384, SAE-EXT-KEY and FT-SAE-EXT-KEY AKM suites, decodes
  RSNXE (SAE Hash-to-Element, SAE-PK), Mobility Domain (FT over DS), RM
  Enabled Capabilities (Neighbor Report), Extended Capabilities bit 19 (BSS
  Transition) and the OWE Transition vendor element. New `ParsedIEInfo`
  fields expose the capability bits; `InformationElementParserTests` covers
  each vector.
- **MCP input schemas reject unknown arguments.** Every tool's `inputSchema`
  now sets `additionalProperties: false`; `ToolRoutingTests` pins it.
- **SSID/BSSID consistency audit in Security Watch.** A new "SSID consistency"
  card checks a single scan for one SSID advertised by multiple BSSIDs
  (informational, normal for multi-AP/mesh), one BSSID on multiple channels or
  with different security settings ("inconsistency to verify"), locally
  administered BSSID addresses (aggregated as informational), malformed
  multicast/all-zero/unparseable BSSIDs, and differing security labels across
  one SSID. Hidden SSIDs are never grouped, groups use the decoded SSID, and
  the caveat states that CoreWLAN has no per-BSSID timestamp. The wording never
  calls a finding an attack. `SSIDConsistencyAuditAnalyzer` is pure;
  `SSIDConsistencyAuditTests` covers the cases. The card was not opened in a
  running app here.
- **MCP tool annotations.** Every MCP tool definition now carries explicit
  `readOnlyHint`, `destructiveHint`, `idempotentHint` and `openWorldHint`
  annotations. Local file/OS reads are closed-world, active probes are
  open-world, and live actions on the running app are not read-only or
  idempotent. `ToolRoutingTests` pins the annotation shape and categories.
- **Network Monitor UX and accessibility pass.** Copy report is disabled while a
  check is running, shows a progress indicator in the header, uses ⌘⇧C, and
  announces the copy through VoiceOver; Refresh on Routes, DHCP/IPv6 and
  Proxy & MTU uses ⌘R. Finding icons are hidden from VoiceOver, section labels
  carry the header trait, and the clipboard action goes through `Clipboard`.
- **TCP/IP stack health sample in Network Monitor.** A new "TCP/IP stack"
  tab reads unprivileged `netstat -s -p ip/ip6/udp/icmp6`, the `<Link#n>` row
  of `netstat -i -b -d`, and `netstat -m` twice, 5 seconds apart, then reports
  deltas: host-wide bad checksums, output drops, UDP no-socket and buffer
  drops, ICMPv6 checksum errors and rate limiting, interface errors/drops,
  mbuf denials and counter resets. TCP counters are explicitly reported as not
  measured because macOS zeroes the TCP statistics block for non-root
  processes. The caveat states that counters are host-wide, errors are
  ill-defined and checksum offload can hide corruption. `NetstatProtocolParser`,
  `NetstatInterfaceParser`, `NetstatMbufParser` and `TCPIPStackAuditAnalyzer`
  are pure; `TCPIPStackAuditTests` covers parsing, deltas, resets and the
  unavailable/quiet cases. The tab was not opened in a running app here.
- **MCP tools for proxy, router, Bonjour and stack checks.** `lanfi_proxy_audit`,
  `lanfi_router_services`, `lanfi_bonjour_services` (TXT values with sensitive
  key names are redacted) and `lanfi_tcpip_stack` are registered, documented in
  `docs/mcp.md` and covered by payload tests. The registry now has 45 tools.
- **Network Monitor UX pass.** Diagnostic tabs now have a "Copy report" action
  built from data already on screen, a short "Copied" confirmation, a "Checked"
  timestamp beside results, and combined VoiceOver labels on finding rows.
- **Bonjour audit correctness fixes.** Browsing now uses the `local.` domain
  and clears stale results when a browser fails, waits on a permission error or
  is cancelled. Non-permission waiting errors are not treated as failures,
  results are merged by service rather than by interface, and the report is
  marked unavailable only when every type failed.
- **Bonjour service audit in Network Monitor.** A new "Bonjour services" tab
  browses a fixed list of service types declared in `NSBonjourServices` with
  `NWBrowser` for a 2.5 s window and lists observed service names, types,
  interfaces and a bounded TXT preview. It sends active multicast queries
  visible on the LAN, makes no connections, and reports `PolicyDenied` as an
  actionable Local Network permission finding. Service types and TXT records
  are shown as self-reported advertisements, never as proof of reachability or
  insecurity; an empty window is explicitly not a clean-network verdict.
  `BonjourServiceAuditAnalyzer` is pure; `BonjourServiceAuditTests` covers the
  catalog, denial, empty and category cases. The card was not opened in a
  running app here.
- **Router services check in Network Monitor.** A new "Router services" tab
  runs read-only LAN probes: UPnP IGD discovery (SSDP M-SEARCH on each LAN
  interface, description fetch only from a LAN address, `GetExternalIPAddress`
  and `GetGenericPortMappingEntry`), NAT-PMP external-address request (opcode
  0) and PCP ANNOUNCE (opcode 0). It never creates or removes a port mapping.
  No response is reported as "not observed", not as proof that a service is
  off; an authorization error is not shown as zero mappings; the caveat says
  these LAN-side probes do not prove WAN exposure. `NATPMPResponseParser`,
  `PCPResponseParser`, `IGDDescriptionParser`, `IGDSoapParser` and
  `RouterServicesAnalyzer` are pure; `RouterServicesTests` covers them. The
  card was not opened in a running app here.
- **System proxy and PAC audit in Network Monitor.** A new "Proxy & MTU" tab
  reads the live system proxy dictionary (`SCDynamicStoreCopyProxies`): HTTP,
  HTTPS and SOCKS proxies, PAC URL or inline script, WPAD, exceptions,
  `FallBackAllowed`, plus interface-scoped, domain-scoped and per-app entries.
  When a PAC URL is set, LanFi fetches its text with a short timeout and byte
  cap, bypassing proxies, and checks only for the `FindProxyForURL` token. It
  never executes the script and never claims which proxy an app uses.
  `ProxySettingsParser` and `ProxyAuditAnalyzer` are pure; `ProxyAuditTests`
  covers the parser and findings. The card was not opened in a running app
  here.
- **Path MTU check (IPv4) in Network Monitor.** The same tab sends a small
  bounded set of DF pings with `/sbin/ping -D` to one host and reports a lower
  bound, a bracket, a router-reported ceiling, or unknown. It reads the
  outgoing interface and local MTU, notes tunnel interfaces, and treats
  "Message too long" as a local limit and silent loss as unknown, not as an
  MTU value. No admin rights and no settings changes. `PathMTUAnalyzer` is
  pure; `PathMTUCheckTests` covers the verdicts. The card was not opened in a
  running app here.
- **MCP checks for DHCP/DNS and IPv6.** `lanfi_dhcp_dns` returns active
  DHCPv4 leases, the stored DNS configuration per service and plain findings.
  `lanfi_ipv6_reality` returns IPv6 addresses with flags, default routes and
  consistency findings. Both are read-only, registered in the catalogue and
  `docs/mcp.md`, and covered by payload tests. Permission doctor is not an MCP
  tool: the CLI process has its own permissions, not the app's.
- **Permission doctor in Settings → Privacy.** Three independent checks:
  Location Services authorization, a Bonjour local-network browse and the
  CoreWLAN API status. macOS does not expose the Local Network switch to apps,
  so that check shows a probe result: a successful browse, a policy denial
  (`kDNSServiceErr_PolicyDenied`) or unknown on timeout. It never shows the
  Local Network state as on or off. The card offers Allow Location Access,
  Request Local Network, and links to both System Settings panes; the checks
  themselves change nothing. `PermissionDoctor` is pure and
  `PermissionDoctorTests` covers the verdicts and wording limits. The card was
  not opened in a running app here.
- **DHCP lease and DNS ledger in Network Monitor.** A new "DHCP & IPv6" tab
  reads each active DHCPv4 lease (lease times, offered DNS, domain, search
  domains, server ID) with `SCDynamicStoreCopyDHCPInfo` and places it next to
  the default resolver and the per-service DNS state, including manual
  overrides. It names a match, a manual override, an unexplained difference
  with possible reasons (VPN, IPv6 DNS, another primary service), split DNS,
  expiry soon, and IPv6 DNS in the default list. It never calls a difference
  a leak or a hijack. `DHCPOptionDecoder` and `DHCPDNSLedgerAnalyzer` are pure;
  `DHCPDNSLedgerTests` covers option parsing (including compressed RFC 3397
  names) and findings. The card was not opened in a running app here.
- **IPv6 reality check in Network Monitor.** The same tab compares stored
  interface addresses and kernel flags with the IPv6 default routes from
  `netstat -rn -f inet6`: a global address without a default route, a router
  published by macOS that is missing from the route table, a default on a
  different interface (informational, not a fault), several active global
  prefixes with one default, deprecated-only addresses, address modes
  (SLAAC/DHCPv6/temporary) and link-local IPv6 DNS. An unreadable route table
  or interface state is reported as unavailable, not as a missing route. It
  does not measure reachability. `IPv6RealityCheckTests` covers the verdicts.
  The card was not opened in a running app here.
- **TLS interception check in Security Watch.** "Check now" handshakes with
  three public hosts from this Mac and compares each chain with the immutable
  system roots alone. A chain that the system trusts but that fails against
  those roots means a locally trusted CA is in the path; the card names the
  root, the proxy context and the honest limit: this describes LanFi's own
  path, not other apps and not who intercepts. An untrusted chain alone is not
  called interception, and a failed handshake reads as unknown.
  `TLSInterceptionAnalyzer` is pure and `TLSInterceptionAuditTests` covers the
  verdicts and the MCP payload; the card was not opened in a running app here.
- **Wi-Fi 7 readiness in Insights.** A new section turns beacon data into one
  summary: advertised vs visible Wi-Fi 7 radios, 6 GHz radios in the RNR that
  the scan did not hear, multi-link APs and their links, 320 MHz advertisers
  and link-ID conflicts. It states that advertised capability is not a
  measurement of this Mac's link. `WiFi7ReadinessAudit` has five tests.
- **MCP checks for captive portal and TLS interception.** `lanfi_captive_portal`
  returns the portal outcome, sign-in page URL, redirect chain, page title and
  findings. `lanfi_tls_interception` returns the verdict and each probe with
  its root CA and both trust results. Both are in the registry and
  `docs/mcp.md`, with payload tests.
- **Captive-portal doctor in Internet Check.** When the check finds a captive
  portal, the result now shows the sign-in page URL, the redirect chain with
  each status, the page title, and plain findings: a private or local page,
  a public portal, HTTPS, a sign-in form, or a configured system proxy that may
  block the page. The proxy is read from the system settings and never changed.
  "Open sign-in page" opens the URL only on click, and "Check again" re-probes.
  An unanswered endpoint reads as unreachable, never as a portal.
  `CaptivePortalAnalyzer` is pure and `CaptivePortalDoctorTests` covers the
  outcomes; the card was not opened in a running app here.
- **DNS comparison checks the macOS system resolver path.** "Compare" now adds
  a first "macOS system resolver" row that asks `getaddrinfo`, the same path
  apps use, next to raw UDP/DoH/DoT/DoQ answers. When raw resolvers agree but
  the system resolver fails or returns a different address, the verdict says
  so instead of only "resolvers disagree". A split-horizon answer keeps the
  general message. `DNSComparisonTests` covers the new row and verdict.

## 5.16.0 — 2026-12-16

### Added
- **A path report for the provider.** The Internet Check has "Export PDF…".
  It writes one printable document: the layered verdict (which layer failed
  first), every check with its value and recommendation, the link snapshot
  (SSID, BSSID, signal, SNR, channel, security, router, DNS servers) and the
  recent runs from the history, so a provider can see whether a fault repeats.
  A layer that was not measured is printed as "Not measured", never as a pass,
  and the file runs no script. `PathReportExporter` builds the HTML and
  `PathReportExporterTests` covers the verdict, escaping and the history table.
  The PDF export was not opened in a running app here.
- **Internet Check keeps a run timeline.** Each report now stores the numbers
  the layered verdict was built from (signal, router, provider, name lookup,
  secure handshake, first byte). A "Run history" table lists the recent runs
  with the verdict and each layer's time; a row without a measurement prints a
  dash, not a zero, and a click shows that run. An older stored report has no
  saved signals, so its row shows the snapshot signal alone and the verdict
  "Not enough data". `PathTimeline` has three tests; the table was not opened
  in a running app here.
- **Uptime Monitor notices a changed mail posture.** A "Mail records" target
  now keeps what it measured (MX hosts, SPF, DMARC policy, DKIM selectors), and
  the next check names what changed: an appeared or changed record, a removed
  DKIM key, a weaker DMARC policy from reject to quarantine to none, or a lost
  MX host. The change is appended to the check detail and sent as a
  notification when the target did not also go down or recover.
  `MailPostureWatcher` has five tests; the notification was not shown in a
  running app here.
- **The path report shows Wi-Fi events beside the checks.** The exported PDF
  now has one Timeline table: Internet Check runs and the Wi-Fi Monitor events
  within an hour of them (roam, disconnect, roaming failure, weak signal and
  the rest), in time order, so a failed check can be read next to the roam
  that came before it. `PathTimeline.merged` builds the list and
  `PathReportExporter.monitorEvents` picks the window. Two exporter tests and
  one timeline test cover the merge and the window; the PDF was not opened in
  a running app here.
- **`lanfi_diagnostics` returns the layered path verdict.** The MCP tool now
  includes `pathDiagnosis`: who the evidence points at (`owner`),
  `firstFailure`, every layer with pass/fail or null when it was not measured,
  and the signal numbers the verdict came from. An agent can now say which
  layer failed first, not only which check failed. The tool description and
  `docs/mcp.md` say so, and `PathDiagnosisTests` covers the payload.
- **The combined report carries the layered path verdict.** When the latest
  Internet Check has a path diagnosis, the HTML, Markdown and PDF reports now
  show who the evidence points at, the first layer that failed, and every layer
  with pass/fail or "Not measured". The list of checks follows the same
  section. The anonymized Markdown keeps the verdict. `lanfi_report` gets it
  through the same builder. `CombinedReportMarkdownTests` covers the HTML,
  Markdown, anonymized output and the builder.

### Fixed
- **`LanFi-CLI.zip` now runs on Intel Macs.** The release workflow built the
  CLI for the runner's own architecture only, so v5.15.0 shipped an arm64-only
  binary while the local artifact script already made a universal one. The
  workflow now builds `arm64` and `x86_64` and fails if either slice is
  missing; the local script checks both slices too.

## 5.15.0 — 2026-12-15

### Changed
- **Pure models and helpers moved to `LanFiCore`.** The package now owns the
  monitor sample and corridor handoff log (`MonitorSample`, `HandoffStep`,
  `CorridorHandoffLog`), history statistics and sparkline geometry
  (`HistoryStatistics`, `InspectorSeries`, `SparklineGeometry`), signal-bar
  geometry and scan cadence (`SignalBarMetrics`, `ScanCadence`,
  `SignalDisplayMode`), subnet maths (`IPv4Address`, `SubnetInfo`,
  `SubnetCalculator`), beacon decoding and workload verdicts (`BLEBeaconParser`,
  `BLEBeacon`, `BeaconKind`, `ZigbeeCoexistence`, `WorkloadProfile`,
  `WorkloadInput`, `WorkloadAssessor`), geo maths and text escaping (`GeoPoint`,
  `GPXCodec`, `GeoMath`, `String.htmlEscaped`, `String.csvQuoted`), shared
  formatting (`ISOTime`, `TimeFormat`, `CSVDocument`), process-traffic parsing
  (`ProcessTrafficRow`, `ProcessTrafficDelta`, `ProcessTrafficParser`,
  `ProcessTrafficFormat`), HAR redaction and headers (`HARRedaction`,
  `HARHeader`, `HARQueryItem`), Wi-Fi Calling presets and route table parsing
  (`WiFiCallingCarrier`, `NetworkRoute`, `RouteTableParser`, `RouteTableError`),
  saved networks and Wi-Fi QR (`KnownNetwork`, `KnownNetworksParser`,
  `WiFiQRPayload`), grouping and filter profiles (`NetworkGroupMode`,
  `FilterProfile`), the toolkit screen list (`ToolScreen`), the plan viewport
  and table layout (`SurveyPlanViewport`, `TableColumnLayout`,
  `MenuBarTemplate`), GeoIP/RDAP/DNS annotation models (`GeoIPReport`,
  `GeoIPError`, `WhoisReport`, `WhoisEvent`, `WhoisError`,
  `DNSAddressAnnotation`) and the interface models (`InterfaceKind`,
  `InterfaceAddress`, `SystemInterface`, `InterfacesReport`,
  `InterfaceClassifier`), the spectrum hub source list with `ZigbeeAdapter`
  (`SpectrumHub`, `SpectrumSourceKind`, `SpectrumSourceState`,
  `SpectrumSourceDescriptor`) and the pure SSH command builder
  (  `SSHLaunchCommand`; the sensor and LAN-device conveniences stay in the app),
  the ICMP echo builder with its `PingResult`, the ping/traceroute/HTTP probe
  results (`PingSample`, `PingStatistics`, `PingTransport`, `TracerouteHop`,
  `TracerouteReport`, `DNSResult`, `HTTPResult`) and the visual traceroute
  models (`VisualTracerouteHop`, `VisualRouteLink`, `VisualRouteLatency`,
  `VisualTraceroutePath`, `VisualTracerouteFilter`), the block-rule model
  (`BlockRuleScope`, `ConnectionBlockRule`), the pf anchor export
  (`PFAnchorPlan`, `PFAnchorExporter`) and the DNS, TLS and port result models
  (`DNSRecordType`, `DNSRecord`, `DNSLookupResult`, `DNSResolver`, `TLSCertificate`,
  `TLSCertificateReport`, `PortState`, `PortScanResult`), the socket model and
  parser (`OpenConnection`, `OpenConnectionsParser`, `SocketExposure`,
  `SocketExposureClassifier`) and the socket/traffic grouping models
  (`ConnectionSocketGroup`, `ConnectionGrouping`, `ProcessTrafficGroup`,
  `TrafficGrouping`, `ConnectionRuleActionTarget`) and `RuleTarget` with the pure
  part of `RuleTargetCatalog`), plus the iperf3 models and parser
  (`Iperf3Direction`, `Iperf3Interval`, `Iperf3Report`, `Iperf3Parser`, `Iperf3Error`)
  with `Iperf3Measurement` and `Iperf3Server` (the history store stays in the app),
  plus the DNS benchmark models and ranker (`DNSBenchmarkResolver`,
  `DNSBenchmarkResult`, `DNSBenchmarkReport`, `DNSBenchmarkRanker`),
  `CombinedReportOptions` and the MCP live-action models (`MCPLiveAction`,
  `MCPLiveActionRequest`, `MCPLiveActionResponse`; the mailbox store stays in
  the app).
  Runners that shell out
  (`netstat`, `nettop`, the Zigbee probe) stay in the app. The matching test
  suites moved to `LanFiCoreTests`.
- **One duration and one report date recipe.** The monitor, the reliability
  card, the HTML report and the Markdown report each built their own span text
  and date formatter. They now read `TimeFormat.duration` and
  `TimeFormat.reportDateTime`, so one window cannot print two ways;
  `TimeFormattingTests` covers the span. The handoff note moved onto
  `CombinedReport.HandoffRow`, and the MCP report tool and `lanfi-cli report`
  build their document through `ScanExport.combinedReport` instead of repeating
  the builder call.

### Fixed
- **A change of SSID is no longer counted as a handoff.** The corridor handoff
  log treated any BSSID change as a roam, so walking from one network to
  another produced a fake step and a dwell time that mixed two networks. A
  different SSID now starts a new run, and the log names the latest network in
  the window. `CorridorHandoffLog` has one test for the crossing case.

### Added
- **Shortcuts: capture Wi-Fi traffic.** "Capture Wi-Fi traffic" runs one bounded
  tcpdump capture (5–600 s, optional monitor mode) and returns the pcap file.
  macOS asks for administrator authorization once per run: BPF has no
  unprivileged access, and no helper or credential is stored. Each run writes
  `LanFi-capture-…pcap` in Downloads, so a second run cannot overwrite the
  first; `shortcutOutputURL` has one test for the name and the uniqueness. The
  action was not run from the Shortcuts app here.
- **Shortcuts: save a snapshot and check the drift.** Two new intents run
  without a window. "Save a scan snapshot" names a fresh scan and stores it, so
  an unattended job can keep one "before" scan per site. "Check configuration
  drift" compares the live scan with the newest saved snapshot and answers in
  one sentence: changes, regressions, appeared and disappeared APs, with signal
  strength ignored. `ConfigDriftReport.shortcutSummary` builds that sentence and
  has one test. The intents were not run from the Shortcuts app here.
- **Configuration drift takes a chosen baseline.** The Insights card and the
  report builder list the saved scans and compare against the one you pick, so
  a review can use "before the swap" instead of the newest save. An empty or
  stale choice falls back to the newest snapshot. `ConfigDriftReport.baseline`
  has one test for the choice and the fallback. The picker was not opened in a
  running app.
- **`lanfi_report` gives an agent the handover document.** The MCP tool returns
  the combined report as Markdown for the live snapshot or an exported scan:
  scan table, security findings, decoded fields and configuration drift against
  the newest saved scan. `anonymize` swaps SSIDs, BSSIDs and MAC addresses for
  stable labels. The roaming journal needs the app's monitor samples, so the
  tool leaves that section out and says so. `TopologyMCPTests` covers the text
  and the anonymized output.
- **`lanfi-cli report` writes the handover document from a saved scan.**
  `lanfi-cli report scan.json` prints the combined report as HTML, and
  `--markdown` prints the paste-ready version, so a script can make the same
  file the app exports. `--anonymize` swaps SSIDs, BSSIDs and MAC addresses for
  stable labels. A scan file has no survey, monitor history, diagnostics or
  speed tests, so those sections stay out instead of being invented. Run
  against a two-network sample export; HTML, Markdown and anonymized output
  were checked.
- Combined report: the roaming journal (corridor handoff log) and the
  configuration drift table now appear in HTML, Markdown and PDF. Both are
  optional sections and both are scrubbed by the anonymizer.
- **Multi-link APs are shown as a link set.** Insights has a "Multi-link APs"
  card. It joins every beacon that names the same AP MLD address, so the links
  a single beacon cannot show appear together: link ID, BSSID, channel, signal
  and whether the scan sees that link now. A link a beacon advertises but the
  scan does not see stays unmeasured. One link ID advertised with two BSSIDs is
  listed as a conflict with its two possible causes. The card says a scan sees
  beacons, not the link the Mac uses. `APMLDGraph` has four tests.
- **6 GHz neighbours from the RNR are mapped to real BSSIDs.** A "6 GHz
  neighbours from RNR" card lists every neighbour a 2.4 or 5 GHz beacon
  advertises, joins its BSSID with the current scan for a real signal, and
  leaves an unseen neighbour unmeasured. The card states that a neighbour
  report is not a coverage measurement and that a short SSID is a hash, not the
  SSID. `RNRMap` has three tests.
- **Configuration drift against the newest saved scan.** A "Configuration
  drift" card compares the live scan with the most recent saved snapshot and
  lists only channel, width, security, band, generation and SSID moves. Signal
  strength is excluded on purpose, so a walk or a closed door cannot look like
  a change on the access point. Weaker security, a narrower width and an older
  generation are marked as regressions. The card says how to save a scan when
  no baseline exists yet. `ConfigDriftReport` has four tests.
- **Corridor handoff log.** The Roaming test has a "Corridor handoff log"
  card. It turns the monitor's own samples into a handoff sequence: time, the
  two BSSIDs, RSSI at the handoff and after it, the dwell time on the old
  BSSID and the gap between samples. A weak landing is called out, and a walk
  pause over a minute is counted apart from the handoffs so a coffee break is
  not read as a dropout. The card states that a Mac roams near −75 dBm and a
  phone near −70 dBm, so the log is Mac behaviour. `CorridorHandoffLog` has
  four tests.
- **Guest isolation check.** The LAN Scanner has a "Guest isolation check"
  card. It counts the clients that answered this Mac on the subnet, the ones
  that send Bonjour, and the ones with open ports. Only the gateway answering
  reads as isolated, with the limit that a quiet network looks the same. An
  empty ARP table reads as unknown, never as isolated. The card says the result
  is measured from the client, not read from the access point settings.
  `GuestIsolationAudit` has three tests.
- **MCP got the topology and isolation answers.** `lanfi_topology` returns the
  AP MLD link sets, link-ID conflicts, 6 GHz RNR neighbours and configuration
  drift against the newest saved scan in one call. `lanfi_isolation` runs one
  LAN scan and returns the guest-isolation verdict, the clients that answered
  and their open ports. Both are in the registry, the router and the docs.

## 5.14.0 — 2026-12-12

### Added

- **Broadcast TWT is decoded and shown as a schedule.** The TWT element now
  gives each broadcast schedule its ID, wake interval, minimum wake duration,
  recommendation (including Restricted TWT) and persistence. TWT Required from
  HE Operation is a separate fact. A beacon cannot show individual agreements,
  so the detail line says they are negotiated per client instead of implying
  who wakes when. `TWTSchedule` is a pure `LanFiCore` type with tests.
- **BSS color is audited against the real scan.** Insights has a "BSS color"
  card. It lists one colour announced by several BSSIDs on one channel as a
  suspect collision, and an AP that publishes BSS Color Disabled as a state.
  Colour 0, disabled colours, colours on different channels and networks with
  no HE Operation are quiet. The card says a repeated colour is not
  interference and only the APs can confirm a collision.
- **The BSS colour flags were swapped.** Bit 6 of BSS Color Information is
  Partial BSS Color and bit 7 is BSS Color Disabled. The decoder treated bit 6
  as "disabled", so every AP with partial colour looked switched off.
  `HEOperationInfo` now exposes both flags, the colour and TWT Required.
- **Two element names were wrong.** Extension 39 is the Spatial Reuse
  Parameter Set; extension 55 is Multiple BSSID Configuration and was decoded
  as spatial reuse. The BSS Color Change Announcement (extension 42) now shows
  its countdown and the new colour.
- **Capabilities and operation are separate in the Protocols view.** A new
  "Channel operation" block states the width the BSS uses now, decoded from
  the HT, VHT, HE and EHT operation elements, and names the element it came
  from. "Radio capabilities" keeps what the radio says it can do. The width
  follows 802.11ac Table 10-19: a VHT width of 0 means "use the HT width", and
  the HT width bit plus the secondary channel offset decide 20 or 40 MHz. A
  missing layer stays unknown, and a legacy BSS without an HT operation
  element reads as 20 MHz. 320 MHz is decoded from EHT Operation, and 80+80 is
  kept as two segments instead of one wider channel. `ChannelWidthAudit` is a
  pure `LanFiCore` type with eleven tests.
- **Width contradictions are reported, not hidden.** Only a real conflict
  between two operation elements warns: an HT width bit of 40 MHz with no
  secondary channel, a secondary channel with a 20 MHz-only width bit, VHT
  wider than the HT width, a reserved VHT or EHT value, 320 MHz on a 2.4 or
  5 GHz channel or without channel center segment 1, HT or VHT elements on a
  6 GHz beacon, and 6 GHz Operation Information on the wrong band. A VHT width
  of 0, or EHT without its operation information, is normal inheritance and
  stays quiet.
- **The 6 GHz Operation Information field is read from the right bits.** The
  HE Operation decoder looked at bits 10, 11 and 13 of the parameters, which
  belong to other fields. The standard places VHT Operation Information
  Present at bit 14, Co-Hosted BSS at bit 15 and the 6 GHz Operation
  Information Present bit at bit 17, so real beacons now decode their 6 GHz
  width and power mode. A test pins the old bit 13 to "not 6 GHz".
- **Missing translations added.** Picker labels for intervals (5/15/30/60
  minutes, 2 minutes, 5 seconds), one survey hint, and the WPA3 v4.0
  protocol facts (mixed security, per-device credentials, post-quantum,
  RSN override) now have entries in all seven locales. The fact detail
  text in the Protocols view is localized as well.
- **Diagnostic check text is localized.** The detail and recommendation
  lines in the Internet check now use the string catalogue, with entries
  in all seven locales, so no English lines remain in other languages.
- **Protocol facts are fully localized.** The remaining Protocol Analyzer
  values and details (authentication mode, PMF, generation notes, DFS and
  puncturing text, and the noise-floor line in diagnostics) now have
  entries in all seven locales.
- **Scan health, network issues and channel advice are localized.** The
  scan banner messages, Inspector issue titles and details, channel
  recommendation rationale and advisor reasons now use the string
  catalogue in all seven locales.
- **Information element audit is honest.** The protocol view now says
  "Decoded N of M elements" for the beacon it actually read. Elements with no
  decoder are listed as a coverage gap, not as a fault, because the standard
  tells a receiver to ignore elements it does not know. Only conflicting
  copies of a single-slot element (SSID, DS, RSN, HT/VHT Operation) show a
  warning; repeated vendor elements stay normal.
- **A cut element chain is reported.** The parser used to stop silently when
  an element's declared length ran past the frame body. It now records the
  element ID and the leftover byte count, and tests cover a truncated frame,
  a trailing byte, and a clean frame.
- **The internet check now names the failing layer.** The run times DNS, TCP,
  TLS and time to first byte per phase, feeds them with the link and ping
  numbers into the path diagnoser, and shows a "Where the problem is" card.
  A slow server no longer reads as a bad Wi-Fi link, and an unmeasured phase
  leaves its layer unchecked instead of passing by default. Two tests cover
  the server-only case and the missing-timings case.
- **Spanish and Japanese now have Info.plist permission text.** These two
  languages shipped without `InfoPlist.strings`, so the location and local
  network prompts stayed in English for them.
- **Protocol coverage no longer compares every AP with every AP.** The
  coverage summary groups networks by band once, so a large scan stops doing
  the whole overlap work again for each row.
- **The spectrum block says "unknown" instead of "good" when nothing was
  measured**, and the utilisation fact now uses the measured thresholds:
  above 50 % is a warning, above 70 % is critical.
- **Survey CSV import accepts spreadsheet-style integers.** A value such as
  `-74.0` or `55,0` keeps its integer part, while a real fraction is still
  rejected. The derived `snr` and `failedRequirement` columns stay output
  only, and a test proves an edited verdict cannot override measured values.
- **Channel load is no longer counted twice.** A network's own BSS Load
  already includes the neighbours' airtime and non-Wi-Fi energy on the channel,
  so the analyser now uses the larger of the reported utilisation and the
  neighbour estimate instead of adding them. A clean network next to a weak
  neighbour no longer reads as congested, and the "Congested channel" issue
  fires on real busy air. Two tests cover the rule.
- **MTR loss counting stays honest.** A round that reaches the target early
  sends nothing past that TTL, so those hops keep their sent count. The
  existing `testShortPathDoesNotCountUnprobedHops` was right; a change that
  counted them was reverted, and the comment now says why.
- **HTTP phase timing for the path test.** `HTTPTimingProbe` measures name
  lookup, TCP connect, TLS handshake and time to first byte from
  `URLSessionTaskMetrics`. Each sample uses a fresh ephemeral session, a random
  query value and `reloadIgnoringLocalCacheData`, so the numbers come from the
  network and not from a warm socket. Reused connections, local cache entries
  and missing end dates are reported as "not measured" instead of zero, and a
  proxy connection is visible in the protocol field.
- **The local network prompt now covers the path test.** The
  `NSLocalNetworkUsageDescription` text and its de, fr, ru and zh-Hans
  translations say that LanFi checks the router for the path test, because a
  gateway probe is a local network operation on macOS 15+.
- **A release disk image from one command.** `scripts/package.sh` stages the
  universal bundle with an Applications link, builds a compressed read-only
  image, verifies it, and writes a SHA-256 next to it. It uses
  `diskutil image create from` on macOS 27, where `hdiutil create` is
  deprecated, and falls back to `hdiutil` on older systems. The image is
  ad-hoc signed because notarization needs a paid Developer ID; the README and
  the script say so.
- **A layered "Wi-Fi or provider" verdict.** `PathDiagnoser` walks one test
  in packet order: link, router, provider, name lookup, secure handshake,
  server. It blames the first layer that fails, not the layer with the worst
  number, and an unmeasured layer stays nil instead of reading as a pass. The
  rules follow Apple's roaming and SNR targets, the ISP rule that real loss
  starts at one hop and continues, and the usual DNS, handshake and first-byte
  cutoffs. `PathDiagnosisTests` covers each branch. No screen calls it yet: the
  next step is the sampler that fills `PathSignals` from gateway latency,
  upstream pings and URLSession task metrics.
- **Repeater and mesh evidence from the scan.** Insights now has a
  "Repeaters and mesh" card. Five rules read beacon data: a vendor repeater
  suffix with the parent name on air (strong), a hidden 5/6 GHz radio of the
  same vendor with high channel load and no stations (moderate), one busy radio
  next to idle siblings (moderate), 802.11r on one radio but not another (weak),
  and one BSSID on two channels (weak). Each row states its confidence and what
  the data cannot prove. No rule prints "mesh detected". `MeshScanner` is pure
  and covered by `MeshEvidenceTests`; the card was not opened in a running app.
- **One colour role per status enum.** Reliability grade, monitor event,
  capture severity, device risk, visibility advice, roaming verdict,
  diagnostic status and insight tone now expose `color` instead of a private
  switch in each view. The roles live in `Views/DesignRoles.swift`, so the
  model files stay free of the palette and the test target still builds.
- **Free-first roadmap.** `docs/ROADMAP_FREE_2026-12.md` records the market
  review, the position, and the items that are already shipped.
- **Functional fixes from the audit.** 2.4 GHz RF overview now uses the
  correct 2412 MHz centre for channel 1 (was 2407). Channel advisor now
  compares the same channel width instead of a 20 MHz current against an
  80 MHz candidate. Legacy WPA security is detected when `security` is
  exactly "WPA". The IPv4 check no longer prints IPv6 text. Monitor peer
  RSSI no longer mixes channels on a roam, and trim no longer forgets the
  connected link. HAR CSV writes a numeric status and pins its decimal
  point to a POSIX locale. Survey CSV import accepts comma decimals.
- **Design audit: title fonts and band/severity colours are roles now.**
  Title text styles and text-style system fonts no longer appear in screens:
  new `Theme.Typography` roles (`pageTitle`, `leadingGlyph`,
  `leadingGlyphLarge`, `codeCaption`, `codeCaptionSmall`, `cidrValue`)
  replace 32 hand-picked sites, and three new lint tests keep it so. The
  band colour switches copied in Insights and Protocols now use the one
  palette role `AppPalette.band(_:)`, and the two severity colour switches
  use the new shared `IssueSeverity.color`.
- **Congestion scoring fixes.** The interference load now reports the
  clamped value used for the score, utilization above 100% is clamped
  before scoring, and three Russian code comments in NetworkModel are
  now in English.
- **VoiceOver audio graph for the floor-plan heatmap.** The plan is drawn in
  `Canvas`, so the heat layer was inaudible before. The descriptor sweeps one
  value per horizontal band of the plan, top to bottom: the average reading
  for numeric layers, the most common value for Band and PHY mode. Bands
  with no measurement stay gaps, never zeros.
- **VoiceOver audio graph for the GPS network map.** The map reads one point
  per pin. Latitude runs on one axis and longitude on the other, so the pitch
  follows the position of each network. The map value is now a localized
  format string.
- **VoiceOver audio graphs for the inspector history charts.** The
  signal/noise/SNR chart and the channel utilization chart read one series
  per metric. Missing noise or SNR samples stay gaps, never zeros. The
  menu-bar sparkline stays decorative: the label already gives the metric.
- **VoiceOver audio graphs for the iperf3 chart, the throughput curve, and
  the monitor signal history.** The iperf3 throughput chart reads one point
  per interval. The throughput-versus-RSSI card reads one point per bucket.
  The monitor history reads at most 200 evenly spaced samples. The monitor
  chart value is now a localized format string.
- **VoiceOver audio graphs for the survey band comparison and the 3D-view
  floor strip.** Each band panel now reads its weakest point, its average,
  and its strongest point as a short three-point series. Each floor-diff
  chip now reads its measured and predicted averages, with a missing value
  as a gap instead of a zero. The chip label is now a localized format
  string.
- **VoiceOver audio graph for the all-band RF overview.** Each band panel
  now carries an accessibility chart descriptor: one point per channel
  showing the strongest network on that channel, ordered by frequency.
  The pitch follows the signal strength, and each point speaks its network
  name, channel, and signal. The panel summary is now a localized format
  string.
- **VoiceOver audio graph for the band spectrum.** The main spectrum chart
  now carries an accessibility chart descriptor: one point per channel
  showing the strongest network on that channel, ordered by frequency.
  The pitch follows the signal strength, and each point speaks its network
  name, channel, and signal.
- **VoiceOver audio graph for the hardware spectrum trace.** The spectrum
  chart now carries an accessibility chart descriptor: the live sweep across
  frequency, plus the max-hold trace when it is on the same grid. The point
  list reads at most 200 evenly spaced samples, so a dense sweep stays
  short while the pitch still follows the trace.
- **Network Monitor route change log.** Re-reading the routing table now
  records what changed since the last read: a route added, removed, or
  repointed to a new gateway or interface is one line under the table,
  newest first, capped at 50 entries. The first read only sets the baseline,
  and an empty read never clears the log.
- **VoiceOver audio graph for the uptime latency chart.** The Uptime latency
  chart now carries an accessibility chart descriptor like the other toolkit
  charts, so VoiceOver reads the plotted latencies by time. Up checks are one
  continuous series; down checks are a separate marker series, not a zero.
- **VoiceOver audio graphs for the toolkit charts.** The Ping round-trip
  chart, the MTR hop chart and the Route Monitor heatmap now carry an
  accessibility chart descriptor like the signal-history and occupancy
  charts already had, so VoiceOver reads the plotted values instead of one
  static label. Lost probes and unanswered hops are gaps, not zeros, and the
  heatmap's spoken value names the worst hop's window average and loss.
- **Channel load heatmap layer.** The per-point airtime estimate that already
  fed the CSV and the Channels report is now a survey layer. It is measured
  only, interpolates without wall loss, reads lower as better and prints its
  value in percent, so a clean level on a crowded channel no longer paints as
  green.

### Fixed

- `NativePingTests.testUnresolvableHostDoesNotHang` no longer asks a DNS
  resolver for a `.invalid` name. The old fixture could hang the full test
  suite on a Mac with a slow or absent resolver; the test now uses a name the
  resolver rejects immediately.

## 5.13.1 — 2026-12-09

### Added

- **Zones.** A floor can now hold named areas (`SurveyZone`), drawn with the
  Zone tool and named when the outline is finished. Each zone reports the
  points inside it, the average and weakest level, its area in square metres
  and its own requirement verdict, so a floor that passes overall can still
  name the area that fails. The PDF verdict line prints "zones n/m pass".
  Zones carry no attenuation, because walls and rooms already own that.
- **Slab materials.** The multi-floor sheet names the material of each floor's
  slab instead of offering bare numbers: Drywall 3, Wood 6, Concrete 15 and
  Metal deck 25 dB, plus Custom for a hand-typed loss. The project stores the
  name and the loss, and a floor saved before materials existed still shows a
  name when its number matches a preset.
- **Channels report.** Every survey point now stores the channel the serving
  radio used, and Report ▸ Channels writes a plan page plus one appendix page:
  channel, band, points, average and weakest level, estimated load and
  failures. A per-band average hides a busy 5 GHz channel, so this page answers
  which channel a building should prefer with measured points. Points from
  older walks have no channel and are counted in a footnote.
- **AP by AP report.** A new plan PDF export attributes every cell of a
  40 × 40 grid to the strongest radio at or above −70 dBm and lists each placed
  AP with its band, channel, tx power, the share of the plan it wins and the
  mean level there. An AP that wins nothing keeps a row with zero coverage,
  because a missing row would hide a misplaced radio.
- **Three more heatmap layers.** Secondary signal stores the strongest other
  BSSID heard at a point, so the radio a client could roam to is visible
  without spoiling the serving level. Packet loss reuses the five gateway pings
  the measure action already runs. Co-channel counts the other BSSIDs heard on
  the serving radio's own channel at or above −82 dBm and reverses the ramp,
  because overlap is bad.
- **Channel load per point.** Each point stores an estimated airtime load on
  its channel (percent). macOS exposes no airtime counter, so
  `SurveyChannelUtilization` models it: every neighbour heard on that channel
  adds a share that grows with its level, up to 25 % at −70 dBm, and the sum is
  capped at 100 %. It is written to the CSV and averaged into the Channels
  report, so a clean channel and a crowded one with the same RSSI no longer
  read alike.

### Changed

- Survey point export and import keep the new fields at the end of the CSV,
  so a file made by an older version still imports by column name.
- User-default stores now share one helper (`PreferencesJSON`) and one folder
  resolver (`LanFiDirectory`) instead of repeating the read/save code. Keys and
  file locations are unchanged.

### Fixed

- The zone detail line matched a `Bool?` with bare `true`/`false` cases. The
  Xcode 16.4 toolchain on the release runner rejected that as
  "switch must be exhaustive", which failed the 5.13.0 release build; the
  cases are now written as `.some(...)` and `.none`.

### Tests

- New suites: `SurveyZoneTests`, `SurveySlabMaterialTests`,
  `SurveyChannelReportTests`, `SurveyChannelUtilizationTests`,
  `SurveyAPReportTests`, `PreferencesJSONTests` and `LanFiDirectoryTests`; the
  heatmap and CSV suites cover the new layers and columns.

## 5.12.0 — 2026-12-08

### Added

- **Unattended connectivity checks (G35).** Automation settings now has named
  check profiles: gateway, DNS, HTTP target and (optional) speed, on a 5-minute
  to 24-hour schedule, with an optional latency limit. Every run records one
  pass/fail row (a skipped probe never fails it; a silent gateway is treated as
  skipped when HTTP passed, because ICMP is often blocked), and the row feeds the
  monitor timeline and the combined report. A failure or recovery can be
  delivered to a generic JSON webhook (Slack and Teams shapes included) or by
  email through the system `curl`; a burst is batched into one payload, sends are
  retried with backoff, and the webhook URL and SMTP password live in the
  Keychain, not in the settings file. The settings screen has a test button and
  refuses non-http(s) webhook URLs. The seeded check profile starts off, because
  the connectivity watchdog already runs out of the box.
- **Zoomable survey plan and vector export.** Zoom and pan now live in
  `SurveyPlanViewport` instead of a scale effect over the whole plan, so walls
  and sample positions scale while dots, labels, AP badges and stroke widths
  keep their screen size; clicks and walk samples are mapped back through the
  same transform. The heat grid is rebuilt at the zoomed resolution (capped),
  so zooming in adds detail instead of stretching blocks, and the plan is
  centred in its pane. The plan can be exported as SVG (heat cells, rooms,
  cutouts, walls, APs, samples, requirement rings and legend as separate
  vector groups, with the floor plan embedded as a data URI), and the heatmap
  range can be overridden per layer and is remembered.
- **Report Builder.** A window that chooses which sections the combined
  handover report contains (scan, survey, per-band summary, security,
  reliability, diagnostics, speed history, monitor events, decoded fields),
  with a count beside each toggle, an anonymize switch for every format, and
  HTML, Markdown and PDF export. The menu's quick exports keep working with
  every section.
- **Survey points as CSV, both ways.** The export now carries jitter,
  transmit rate and the neighbour count as well, and the survey file menu can
  merge points back from a CSV (ours or a hand-edited one) by header name, with
  a line-numbered error for a malformed row.
- **Survey points as CSV.** The survey file menu exports every measured point
  with its position, RSSI, band, noise, SNR, download/upload, latency,
  responsiveness, PHY generation, GPS and the reasons it fails the requirement,
  in a fixed column order with proper CSV quoting.
- **Band comparison and zone variations.** The survey menu can open the same
  walk as three heatmaps side by side (2.4, 5 and 6 GHz) with each band's point
  count, average and range, so a weak 6 GHz corner is not averaged away by a
  strong 2.4 GHz cell. A “Zone variations” sheet keeps up to 50 named copies of
  a floor's overlays, shows the deltas against the current survey and restores
  one in a click; the floor plan and the project identity stay with the floor.
  The PDF menu also exports a band report: one page per non-empty band, each
  with its own scale, legend and requirement rings.
- **More heatmap layers and band scoping.** A measured walk now stores the
  upload rate and responsiveness from the same networkQuality run, plus the
  jitter of five gateway pings, and Upload, Responsiveness and Jitter are their
  own heatmap layers (measured-only, like download). A point also keeps the
  connected interface's transmit rate, shown as the Tx rate layer. A
  measured Neighbors layer counts the other BSSIDs heard at or above −70 dBm
  at each point, which is the real congestion the predictive AP count only
  estimates. The heatmap can also be narrowed to
  2.4, 5 or 6 GHz, so a walk that crossed bands no longer blends a strong 2.4
  GHz cell with a weak 6 GHz one; the lists and the pass/fail card still see the
  whole walk. “Compare bands…” opens the same walk as three plans side by side,
  each with its own point count, average and spread, and says when points have
  no recorded band.
- **Colour-blind-safe heatmap.** With “Colour-blind friendly palette” enabled,
  the heat ramp switches from red–green to a cividis-like blue–grey–yellow ramp
  whose lightness only increases, in the plan, the legend, the PDF, PNG and SVG.
- **Heatmap overhaul.** The survey heatmap now uses one semantics for every
  surface: the ramp is red → green in the direction the layer measures (noise,
  latency and issues are reversed), the legend is generated from the layer
  (ramp, band swatches or pass/issue, wall note only where walls apply, a hint
  when the layer has no data), and the measured window comes from the layer's
  own values in its own unit instead of falling back to the dBm ramp. The grid
  cache key includes every sample and antenna field, cells fill the plan
  exactly, confidence is one shared rule, and the PDF report exports the layer
  on screen with the same scale, fade, cutouts, requirement rings and legend.
  Heatmap visibility, opacity and detection radius are now controls, a
  multi-AP predictive plan can show one AP at a time, and “Export Heatmap PNG…”
  writes the active layer as an image. A PHY-mode layer paints the 802.11
  generation the serving radio advertised, and the Points list now colours each
  row by the selected layer instead of always by RSSI.
- **Latency and issue survey layers (G9 residue).** The floor-plan heatmap can
  now paint measured latency (interpolated without wall loss, empty in
  predictive mode) and a per-point issue layer judged by the enabled survey
  requirement through the same helper as the Pass/fail card. Issues are painted
  from the nearest point instead of being interpolated, so the layer never
  invents a half-failed zone; without a requirement it stays empty and the
  legend says why.

### Changed

- **Alerts have one home.** Settings → Alerts now lists every Wi-Fi Monitor
  alert, including roaming between access points, instead of the three menu-bar
  switches alone, and quiet hours, the rate limit and the permission button sit
  on that same page — there is no second nested alert menu. The duplicate bell
  in the Monitor tab is gone. “Allow Notifications” falls back to System
  Settings → Notifications → LanFi, because macOS never repeats a denied
  prompt.
- **A bell in the analyzer.** The Wi-Fi workspace toolbar has a bell that
  opens Settings → Alerts, so notifications are one click away from the scan
  table without a second copy of the switches.
- **Alerts can follow chosen networks.** Settings → Alerts → Network scope
  limits notifications to the SSIDs listed there; the list starts empty, which
  keeps alerts for every network, and only networks the monitor has seen can be
  added. Gateway and DNS events carry their SSID too, so the scope covers them.
- **The scope is a right-click away.** Each row in the scan table now has a
  Notification settings submenu: switch back to all networks, limit alerts to
  that one SSID, or add it to and remove it from the existing list without
  leaving the analyzer.
- **The Monitor tab no longer repeats the scan table.** Its “Visible networks”
  list, with the same SSIDs as the main table, is removed; the connected-link
  chart, reliability card, problem history and event log remain, and the peer
  aggregates are still exported as CSV.

## 5.11.0 — 2026-12-07

### Added

- **pf anchor export.** The Rules file menu can write a deterministic `pf`
  anchor for enabled host, port and user rules, with the generated `pfctl`
  command in the header. Application, process and PID rules cannot be expressed
  in pf and are reported as staying advisory; LanFi never runs `pfctl` itself.
- **Connection rules are labelled advisory.** A rule never filtered packets —
  it marks matching sockets and feeds the terminate action — so the Rules tab
  now carries an “Advisory” badge and a one-line summary, and the rule editor
  repeats it. The Sockets and Traffic banners say “advisory rule” too, and the
  badge, summary and explanation all read `RuleEnforcement`, so the copy cannot
  drift between screens. Both screens now render one `ConnectionRuleActions`
  list, one `RuleMatchBanner` and one added-rule notice instead of three copies
  of each; the menu actions and the notice are localized in all seven
  languages.
- **Create a block rule from any connection row.** Right-clicking a socket, a
  socket group or a process-traffic row now offers “Create rule…” directly,
  pre-filled with the connection's remote host, port or owning app, and the
  quick block actions sit in the row menu itself instead of inside the shield
  submenu.
- **Competitor parity pass (G30, G33, G34, G37).** Data → Compare Networks…
  diffs two networks' decoded fields and lists only what changed. A spectrum
  recording can be exported as an aggregate frequency × signal-strength
  heatmap. The combined report also exports as Markdown, plain or with SSIDs,
  BSSIDs and MACs replaced by stable `Network n` / `AP n` / `Device n` labels.
  The Overview dashboard judges the link for video calls, gaming and streaming
  from the measured latency and downlink rate, and says “not enough data”
  rather than guessing.
- **Sheet chrome and badges finished (design review D11/D13).** The small
  editors — survey report settings, monitor alerts, controller, remote sensor,
  uptime target, blank plan, guest QR code, block rule, custom filters and the
  Spectrum Hub — use `appSheet` with a width token instead of a hand-set frame,
  and `AppSheetHeader` takes an optional subtitle with its `trailing` slot as
  the Done/Close action. `AppBadge` gained a status glyph and dot, `StatusPill`
  is a thin tone wrapper over it, and the remaining inline capsules (WHOIS
  statuses, Security Watch, the LAN scanner, Device Shelf, the interface
  status, toolkit chips, monitor verdicts and the list-row trailing label) are
  badges now.
- **Small drift pass (design review D9/D10/D13/D14).** The last 17 literal
  `.font(.system(size:))` sites read typography roles (`metricSmall`,
  `metricLarge`, `codeLarge`, `rowGlyph` added); `ToolkitMetric` and `StatTile`
  both read the theme; `AppCard` defaults to the same 14 pt inset as
  `ToolkitCard`; `AppBadge` replaces three hand-built badge spellings; and
  `SettingsPage` owns the scroll/column/background frame that General, Privacy
  and Toolkit rebuilt. Sheet chrome (D11) and the dot-bearing pills (D13)
  followed in the entry above.
- **One search field (design review D8).** `AppSearchField` now accepts an
  optional focus binding, a submit closure and a compact toolbar height. Help,
  the Command Palette, the Device Shelf and the Workspace toolbar use it instead
  of hand-built magnifier rows, alongside the Network Toolkit and Connections.
  Dense filter boxes (Field Catalog, capture SSID/BSSID, HTTP/Process filters,
  the filter grammar) stay as filters. A lint rule fails on a new hand-built
  magnifier search field.
- **One toolkit header strip (design review D7).** `ToolkitHeaderBar` now takes
  an optional title and subtitle, so Known Networks and GPS Map pass their title
  into the strip instead of nesting another `VStack` inside it. The remaining
  hand-written `header` members in the toolkit were not strips — a page intro
  (Wi-Fi Calling), a sheet header (Client Detail), a filter/metrics card (Device
  Shelf) and result headers (WHOIS, GeoIP, Uptime) — and are renamed for what
  they are. A lint rule fails on a new private toolkit header.
- **Three named heading roles (design review D6).** Card titles were written as
  `.font(.headline)` in 64 places across 42 files, next to 136 `SectionLabel`
  captions and the `heading` used by sheets. Card titles now use
  `Theme.Typography.cardTitle`, so the scale is `sectionLabel` → `cardTitle` →
  `heading` and a future adjustment is one token. A lint rule fails on a new
  literal `.font(.headline)` in `Views/`.
- **Status colour comes from the palette (design review D5).** About 60 rows
  and badges drew `.orange`, `.red`, `.green`, `.blue`, `.pink` or `.purple`
  directly, and the AppKit table bars, survey map, GPS marker and traceroute
  used `NSColor.systemGreen/Orange/Red/Blue`. Those hues bypass
  `ContrastAuditTests` and the colour-blind-safe palette. They now read
  `AppPalette.warning/danger/ok/info` (and `AppPalette.band(…)` for band
  swatches and spectrum guides); the DNS type badge table collapsed from ten
  system hues to four measured roles. A new lint rule fails on a fresh system
  status hue in `Views/`.
- **One inspector row (design review D4).** WHOIS, GeoIP, Subnet and Client
  Detail each carried a private label/value row, with caption vs caption2,
  monospaced vs proportional values, fixed 92/96 pt label columns and three
  different truncation rules. All 29 rows now use `InspectorRow`: one caption2
  label, one monospaced two-line value, one dash for a missing value, and a new
  `date:` initializer for the WHOIS dates. The four helpers are deleted.
- **One banner (design review D3).** Warning, notice and error strips were
  drawn by `ToolkitErrorBanner` (24 calls), `RuleNoticeBanner` (3),
  `ErrorBanner`, `StaleDataBanner`, `ScanHealthBanner`, the location prompt and
  a dozen hand-painted `warningFill` blocks, each with its own glyph opacity,
  inset and corner radius. They now share `AppBanner`: a tone
  (info/success/warning/danger) that picks the glyph and the palette colour, a
  `block` or `strip` shape, an optional bold title and an action slot.
  `ToolkitErrorBanner` and `RuleNoticeBanner` keep their names and call sites as
  thin wrappers. The Tool Console and iperf3 install panels and the WHOIS status
  chips stay as they are — they are panels and badges, not banners.
- **One empty state (design review D2).** The Toolkit had `ToolkitEmptyState`,
  the Wi-Fi workspace had `EmptyScanView`, and Monitor, Spectrum, Snapshot
  Comparison, Interfaces, Insights, Field Catalog, Protocols, Raw Data and the
  offline capture each rebuilt the same glyph-title-explanation stack. They now
  share `AppEmptyState`, which owns the glyph size, the spacing and a single
  message width (`Layout.emptyStateMessageWidth`, 420 pt — the screens had used
  380, 420, 460 and 480). `ToolkitEmptyState` stays as the toolkit's spelling and
  keeps its 27 call sites, and `EmptyScanView` keeps its per-placeholder icon
  and actions but draws them through the shared block. `DesignTokenLintTests`
  gained a rule against a literal 420/460/480 pt message width.
- **One result header (design review D1).** The card that says "this is the
  result" — a glyph, a title, a machine line and a verdict on the right — was
  copied into GeoIP, Whois, Roaming Test, Internet Check, Uptime, Known
  Networks, the DNS mail report, the speed grade, AP Radar and the Monitor's
  current-link strip, each with its own glyph size (32, 40 or 42 pt), label gap
  and title offset. `ResultHeader` in `Views/DesignSystem.swift` now owns that
  layout: a fixed glyph slot (symbol, emoji or score), `Theme.Typography.heading`
  for the title, a monospaced machine line, free details and a trailing slot,
  with or without the card surface. Ten call sites moved onto it, the four
  literal headings became `Theme.Typography.heading`, the locator's 54 pt RSSI
  reading became `readingValue`, and AP Radar's sheet header reuses
  `AppSheetHeader` with a verbatim subtitle. `DesignTokenLintTests` gained a
  rule against a literal `title3.bold()`, so the next header cannot drift.
- **Spanish and Japanese (G25).** The app now ships seven UI languages:
  `Resources/es.lproj` and `Resources/ja.lproj` join the five existing
  catalogues at the same 2961 keys, and both are declared in
  `CFBundleLocalizations`, so macOS picks them up with no language picker of
  our own. Machine translation supplied the first pass; every line was checked
  to keep its format specifiers and protected terms (SSID, BSSID, RSSI, dBm,
  WPA2/3, DNS, MCP, …), and the short labels where a word out of context picks
  the wrong sense — `Save`, `Open`, `History`, `Deauth`, `Hop`, `BSS Load`,
  `Basic Rates` — carry hand-written translations instead of the machine's
  first guess. `localization_audit.py` now checks all seven locales: no missing,
  extra or duplicated keys. The wording is a machine baseline and has not had a
  native review yet.
- **A typed filter query (G23).** The filter bar has a query field next to the
  chips: `band:5G AND rssi:>-60`, `ssid:"Guest WiFi" OR ssid:Lab`,
  `signal:>=-60`, `security:!=Open`, `ssid:=~^AX`, parentheses, and `AND`/`OR`
  with `AND` binding tighter. Field aliases cover the common spellings (`rssi`
  for signal, `ch` for channel, `bw` for width); `band:5` is read as `5GHz` and
  `connected:yes` as `true`, so a query compares against what the table shows.
  A query that does not parse turns the field red and prints the reason and the
  character position instead of filtering silently. A flat query can be saved
  as a filter, which writes real rows into `CustomFilter`, so the row editor
  and the text produce the same predicate; a query that mixes `AND` with `OR`
  stays in the field, because the editor's all/any list cannot express it.
  `NetworkFilterOperator` gained `≥` and `≤`, and `FilterQueryTests` covers
  precedence, quoting, aliases, the error cases and the row bridge.
- **One instance, and a window before the work (G27).** A second launch of the
  same bundle hands off now: `SingleInstanceGuard` runs before AppKit starts,
  finds the running copy, brings it forward and exits, so a second set of
  stores and capture sessions never begins. `LANFI_ALLOW_MULTIPLE_INSTANCES=1`
  keeps the old behaviour for UI tests and side-by-side development builds. The
  window also paints `StartupShellView` on the first update and builds the
  workspace on the next, so a cold start shows the window and the brand while
  the scanner, the stores and the toolkit finish loading.
- **What's new, and what we ship (G26).** A new build opens a What's New sheet
  once, rendered from the checked-in `Resources/whats-new.md` excerpt: headings,
  bullets and paragraphs, with inline markdown kept, and no network and no
  markdown engine. The build number that saw it is stored in
  `LanFi.whatsNew.build`, so the same build never asks twice and an empty
  excerpt never opens an empty sheet. Settings gained an **Open source** page
  under Application: `OpenSourceLicenseCatalog` lists exactly what the bundle
  redistributes — LanFi itself, Sparkle (MIT, full text), the bundled
  wireless-regdb table (ISC, full text), and the OUI vendor database (IEEE
  registry data, with the Wireshark manuf notice) — plus a separate section for
  the Apple frameworks and SF Symbols macOS provides. A data file that ships
  without a catalogue entry is a failing test, not a missing row.

- **AP Radar (G24).** The network inspector's header gained a Radar button
  that follows the selected access point in a sheet: the existing
  `SignalLocator` smoothing and proximity bands, a large smoothed reading, the
  trend and the proximity advice, and a stale state that appears once the
  point has not been seen for three seconds. **Pulse audio** plays a soft
  system sound whose interval falls from 1.4 s to 0.18 s as the smoothed RSSI
  rises (`RadarPulse`); it goes silent while the reading is stale, and Stop,
  the close button and leaving the sheet all silence it. `RadarPulseTests`
  covers the interval mapping, its pinned ends and monotonicity, and the stale
  cut-off; the sound itself is a manual check.
- **Problem records with evidence and follow-up (G22).** A reliability signal
  seen twice on one network becomes a `ProblemRecord` — network, signal, first
  and last sighting, count, and the ids of the samples and events behind it —
  stored in `problem-records.json` and updated rather than duplicated as more
  events arrive. A diagnostics run started after the problem began is attached
  to the matching record by its SSID, so one finding can carry both kinds of
  evidence. Each record also reports what came next in the six hours after its
  last sighting (samples observed, weak share, new events), stays marked
  pending while that window runs, and its "Check next" button opens the
  Diagnostics surface or the Wi-Fi workspace without starting anything. The
  Monitor gained a problem-history card; `ProblemRecordTests` covers the
  threshold, evidence ids, report matching, identity-stable rebuilds, the
  follow-up window and the surface each signal suggests. The card was not
  opened in a running app.
- **Reliability for one selected network (G20).** The Monitor's reliability
  card gained a network picker over the stored samples — "All networks" stays
  the default, every SSID with its BSSIDs is one entry — and the same assessor
  now scores only that network's samples and events. Coverage, gaps and the
  weak-signal share are computed after filtering, so one network's silence is
  never reported as another's, and a problem that appeared on two or more
  calendar days inside the window is labelled "Recurring · N days". Nothing
  new is recorded; `ReliabilityScopeAssessor` is a filter over the existing
  snapshot, and `PerNetworkReliabilityTests` covers score isolation, the
  per-network gap and coverage, the recurrence rule and the empty history. The
  picker was not opened in a running app.
- **A gateway-latency reference per network (G21).** The Wi-Fi Monitor now
  samples the default gateway's round-trip time once a minute (three ICMP
  echoes, local only) and stores the reading with the interface, SSID, BSSID
  and gateway it was taken on, in `gateway-latency.json` next to
  `monitor.json`. The reference for a link is the median and the median
  absolute deviation of the quiet day ending with its newest reading, so one
  spike cannot widen the band. A new card shows the latest reading against
  that band with the reference's own sample count and age, says "No reference
  yet" below twelve readings, marks a reference older than twelve hours as
  stale, and states that a reading inside the reference is not a
  network-health verdict. A probe that spans a change of interface, BSSID,
  SSID or gateway is dropped instead of re-attributed; `GatewayLatencyTests`
  covers the reference, the verdicts, the stale cutoff, the trim and the
  sampler's drop rule. The card was not opened in a running app.
- **The site became crawlable, and gained a changelog and a comparison (G29).**
  `scripts/generate_site.py` builds the changelog page from this file — the
  twelve newest released sections, each with its entries, plus a markdown
  version of the same page — and writes `sitemap.xml` and `robots.txt` from a
  page list, so a published page cannot be forgotten outside the sitemap.
  `site/compare/` is a row-by-row comparison with WiFi Lens 2.1.0 taken from
  its public site and Apache-2.0 repository, including the three rows where it
  does more (observation after quit, Spanish and Japanese, Kalman smoothing and
  a Metal heat map); their column says when something is not documented rather
  than assuming it is absent. Every page now carries one canonical URL, a
  JSON-LD block (`SoftwareApplication` and `WebSite` on the two landing pages,
  `BreadcrumbList` on the new pages) and `<link rel="alternate"
  type="text/markdown">` to an alternate that exists on disk, and the footers
  link to the new pages. `scripts/site_audit.py` checks all of that plus the
  sitemap and a no-analytics rule, and the Pages workflow runs the generator
  and the audit before it uploads. The pages were not opened in a browser here;
  the markup and the audit are what was verified.
- **A choice of RSSI smoothing (G28, smoothing half).** `LanFiCore` gained
  `HysteresisEMA` (a slow gain inside a threshold, a fast one outside it) and
  `KalmanFilter1D` (a random-walk state whose gain follows the process and
  measurement noise), and `SignalLocator` now picks its filter from
  `SignalSmoothingMode`. The default is the fixed-factor EMA the app has always
  used, so nothing changes until the new **Signal smoothing** section in
  Wi-Fi settings asks for hysteresis or the Kalman filter; the AP radar and the
  client locator rebuild their locator with the chosen mode, and a lost reading
  or a reset clears the filter's state along with the samples. `SignalSmoothingTests`
  covers a step response, alternating noise, a single spike against the fixed
  EMA, a long sampling gap, small wobble against the EMA's, a real move, and
  the reset after a lost reading. The Metal heat-map half of G28 was not
  started: it waits for a profile that shows the Canvas cost. The picker was
  not opened in the running app.

### Changed
- **Control widths and the dimmed glyph are tokens too.** Ten pickers and
  segmented controls asked for 220 pt by hand (the capture grid, the DNS mode
  switch, the host filter, the client-discovery network picker) and five more asked for 100 pt, so two lists of the
  same kind could drift by a few points. They read
  `Layout.controlWidthWide`/`controlWidthSmall` now. Four empty-state glyphs
  still used their own 0.4 opacity instead of `Surface.emptyStateGlyph`; they
  use the token, so the palette, the inspector, the remote-sensor sidebar and
  the palette's "No matches" state dim alike.
- **One "off" look.** The marker that means off — a down interface, an offline
  device, an unselected filter row, a clear button with nothing to clear — was
  drawn at 0.35 in some places and 0.4 in others. `Surface.inactive` is the one
  value now. The tab strip's group title drops its own 0.75 and reads
  `.secondary`, as the palette's identical group title already did.
- **One width for the "a bit wider than medium" picker.** Pickers, short fields
  and two sliders asked for 140, 150 or 160 pt by hand for the same role — the
  band picker took 140 pt while the interval picker two tabs away took 150 —
  and two sites computed it as `controlWidthSmall + 40` and `+ 60`. They read
  `Layout.controlWidthComfortable` now, and three 110 pt pickers in Settings
  and the known-networks toolbar read `controlWidthMedium`. A lint rule keeps
  100/140/150/160 in `Views/` from coming back.
- **Hairlines and emphasised strokes come from `Theme.Stroke`.** Six dividers
  were drawn as `.frame(height: 1)` and twenty-two canvas strokes as
  `lineWidth: 1` or `lineWidth: 1.5` — the spectrum, the RF overview, the plan
  renderer, the MTR trace, the charts and the card hover ring — while
  `Stroke.hairline` and `Stroke.emphasis` already named those two widths. They
  read the tokens now, and a lint rule keeps 1/1.5 out of `Views/`; the finer
  per-chart steps (0.5, 1.2, 1.6, 2, 2.5) stay literal.
- **One section header, one letterspacing.** `appSectionLabel()` already drew
  the uppercased header above tables and in cards, but four screens rebuilt it
  by hand at 11 and 12 pt with 0.4, 0.5 and 0.6 tracking — so an "INTERFACES"
  header outweighed the "RADIO" header two panels away. The interfaces list,
  the Settings card title, the toolkit sidebar and the workspace refresh menu
  call `appSectionLabel()` now, and the two remaining letterspacings live in
  `Theme.Tracking` (`sectionLabel`, `badge`). Four `Grid` gaps written as 8, 10
  and 14 pt read `Theme.Spacing`. Lint rules cover both.

## 5.10.0 — 2026-12-04

### Added
- **A feedback link in the toolkit sidebar.** The bottom of the sidebar now has
  a Discord row above Support, opening the LanFi community server at
  `https://discord.gg/CR2VZvV834` in the browser, with the same row styling as
  the sponsorship entry and its own catalogue strings in all five locales.

### Changed
- **Every sheet uses the same chrome and the same widths.** Fourteen sheets
  chose their own size — 440, 460, 480, 560, 780, 860 and 980 pt — and five of
  them padded their content by 14, 16, 18 or 24 pt, so two dialogs of the same
  kind opened at different sizes with a different inner margin. They now go
  through `appSheet` with `sheetWidthCompact`/`sheetWidth`/`sheetWidthWide`, and
  the wrappers that overrode a view's own width (the spectrum sheet asked for
  980 around a view that already asked for 900) are gone.
- **Every gap and inset comes from the spacing scale.** The view layer carried
  630 hand-written numbers in `spacing:` and `.padding(…)`: 55 rows used a 1 pt
  gap, 38 used 3, 29 used 5, 85 used 6, 11 used 7, 6 used 9, and single screens
  used 18, 21, 22, 28, 40, 42 and 60. They now read `Theme.Spacing` (with a new
  `micro` step of 6 pt for the icon-to-label gap) and
  `Layout.contentPadding`/`Layout.emptyStatePadding`, so a screen no longer
  invents its own rhythm.
- **One empty state, everywhere.** Twenty-six screens drew their own placeholder
  glyph at 24–64 pt with four different opacities, so "nothing here yet" looked
  different in every tab. `Theme.Typography.emptyStateIcon` (and its small
  variant) plus `Theme.Surface.emptyStateGlyph` are the only values now, applied
  to the palette, insights, monitor, interfaces, protocols, raw data, remote
  sensors, offline capture, spectrum, custom filters, survey, toolkit and
  workspace placeholders.
- **One settings inset.** Card-based pages (General, Privacy, Toolkit) padded
  their content by 16 pt while every form page (Alerts, Wi-Fi, Vendors,
  Diagnostics, Automation, Colors, Columns, MCP, Hardware) used 12 pt, so the
  left margin jumped when switching tabs. All of them use the large spacing
  token, and the detail column's 460 pt minimum is now
  `Layout.settingsDetailMinWidth`.
- **Tab strip on the type scale.** `AppTabBar` hard-coded 8 pt group titles and
  13 pt labels; it uses `Typography.micro`, `tabItem`/`tabItemSelected` and the
  hairline spacing token.
- **Literal radii and paddings moved to tokens.** Five `cornerRadius: 1/2/3`, a
  30 pt empty-state inset, an 18 pt divider and three 7 pt chip paddings were
  the last raw numbers in views; they read the radius and spacing contract.
- **A disabled button that did nothing is now a label.** The LAN scanner's
  context menu offered a permanently disabled "Trusted device" button; it is
  a labelled state row instead.
- **Type comes from the scale, not from literals.** Forty-seven `.font(.system(
  size:))` calls were left in the views: twelve 9 pt labels at three different
  weights, thirteen 8 pt annotations, and one-offs at 10, 11, 12 and 13 pt, so
  a badge, a section title and a menu-bar value could each change size from
  screen to screen. They now read `Typography` (`captionSmall`, `annotation`,
  `codeSmall`, `menuBarValue`, `displayNumber` and the existing roles). The
  handful left are deliberate display sizes for a hero number.
- **One status dot.** The coloured dot in a list row, a legend and the menu
  strip was drawn at 6 pt on six screens and 7 pt on ten. `Layout.statusDot` is
  the only value now.
- **Neutral chip fills are one colour.** Pills and keycaps used
  `secondary.opacity(0.10)`, `0.12`, `0.14` and the toolbar's own 0.09, and
  hairlines used `0.12` and `0.16` beside `Surface.border`. They read
  `Surface.controlFill`, `Surface.border` and the new `Surface.trackFill`
  (progress rails), and hand-drawn survey grids use `ChartStyle.gridColor`.
- **The snapshot comparison lines its columns up.** The same SSID column was
  120 pt in the findings table and 160 pt in the two below it, and the leading
  glyph slot was 14 pt against 18 pt, so the rows did not align. The widths are
  named constants shared by all three tables.
- **Control sizes come from the layout contract.** The survey inspector was 268
  pt beside an unused `inspectorWidth` token, the menu-bar sparkline 28 pt
  beside an unused `Control.height`, and six pickers, fields and sliders were
  120 pt with no token at all (`Layout.controlWidthMedium` now). Three tokens no
  view referenced (`Spacing.emptyStateWide`, `Control.iconSpacing`,
  `Control.borderWidth`) are gone.
- **One band title.** The survey legend, the spectrum lanes and the band chip
  each carried their own band→name switch, and only the legend's copy was
  localized, so a German, French, Russian or Chinese build read "2.4 GHz" and
  "Other" from the chip and the spectrum axis in English. `bandLegendTitle` is
  the only copy left, and the pills take their fill from `Surface.tintFill`
  instead of a second `opacity(0.12)`.
- **Pill insets come from the scale.** Two pills computed their vertical inset
  as `hairline + 1` (3 pt), a value the spacing scale did not name, and two rows
  wrote `hairline + 2` where `tight` is exactly 4 pt. There is now
  `Spacing.hairlineWide` for the keycap inset and `tight` for the row gap.
- **One unit for a radio rate, one formatter for a metric.** The same link rate
  read `Mbit/s` in the menu bar and in the decoded fields but `Mbps` in the
  Wi-Fi inspector and the overview chip; latency was whole milliseconds in DNS
  results and one decimal in ping, port scan and uptime; a percent in the
  overview printed as `99.9 %` with a space the rest of the app does not use.
  `ToolkitFormat` now owns `milliseconds`, `megabitsPerSecond` and
  `roundTripsPerMinute`, sixteen hand-written `optional.map { String(format:) }`
  chains are gone, and radio rates say `Mbit/s` everywhere they show a PHY rate.
- **One inspector row.** The LAN scanner and the device shelf each defined their
  own label/value row; the scanner's took its title as `String`, so `Text(String)`
  skipped the catalogue and every label in that panel stayed English in a
  localized build, and its value was one point larger than the shelf's.
  `InspectorRow` in the design system is the only copy, with a localized and an
  already-resolved title initializer.
- **Status dots are two named sizes, not five numbers.** The same marker was 5,
  6, 7, 8 and 9 pt depending on the screen — five of them were still drawn after
  the first pass, in the list row, the signal history, the settings colour
  preview and three chart legends. `Layout.statusDot` (7) and `statusDotSmall`
  (5) are the only ones left.
- **The token lint enforces two more rules.** `DesignTokenLintTests` checked
  corner radii and translucent `Color.x.opacity(…)` fills; it now also fails on
  a gap or inset written as a number (`.padding(12)`, `spacing: 6`) and on a
  small square `.frame(width: 8, height: 8)`, so the spacing and dot cleanups
  cannot quietly come back.
- **One splitter for every resizable panel.** The analyser split its table from
  the inspector and the chart panel, and the toolkit split its sidebar from the
  content, each with its own copy of line, transparent grab strip, cursor and
  drag handler. The toolkit's copy pushed the resize cursor and never popped it
  on the horizontal divider, which asked for an up arrow instead of the
  two-headed one, and the hairline was a literal `1` beside `Stroke.hairline`.
  `PanelResizer` owns the 9 pt grab strip (`Layout.resizerGrabWidth`) and the
  correct cursor for both axes.
- **One leading icon slot, one legend swatch.** The symbol that starts a row was
  framed at 14 pt in the device shelf, the insights strip, the route monitor and
  the Internet Check list, 16 pt in the insights tab, the interface list, the
  monitor and the collapsible settings card, and 18 pt in seven more, so the text
  beside it started at a different x on nearly every list. `Layout.rowIconSlot`
  (18 pt) is the only value. The RF overview drew its legend mark 16×8 in the
  row legend and 14×7 in the item legend, now `legendSwatchWidth`/
  `legendSwatchHeight`. `DesignTokenLintTests` fails on a 14/16/18 pt
  `.frame(width:)` so the three sizes cannot come back.

### Fixed
- **Typing a bad Meraki organisation id crashed the app.** `request(for:)` built
  the Meraki URL through `URL(string:)!`, so an id with a space or a stray
  character trapped inside a function that already declares
  `ControllerError.invalidURL` for exactly this case. It now throws it.
- **Two panels showed untranslated field names.** `Asset tag` and `Serial
  number` had no catalogue entry in any locale; both are in all five now.
- **`ChildProcessIO.text` returned output from a failed command.** Its
  documentation promised text "for a caller that only wants a successful
  answer", but it never checked the exit status, so a command that failed after
  printing a partial header still looked like an answer to the interface, DNS
  and security readers.
- **Four child processes could hang on a full stderr pipe.** `netstat -rn`,
  `snmpwalk`, `arp -an` and `networkQuality` waited for the child to exit before
  reading either pipe, so a child that filled the 64 KB stderr buffer blocked
  on write while the app waited for an exit that could not happen. They now go
  through `ChildProcessIO.runCapturingError`, which drains stdout and sends
  stderr to a temporary file, and the four hand-rolled `Process` setups are
  gone.
- **A `.local` resolver could be mistaken for the system resolver.** `scutil --dns`
  prints `domain` before `flags`, and the parser assigned
  `isScoped = flags.contains("scoped")`, dropping the scope a suffix-only block
  had already been given. Such a block no longer reaches the VPN DNS verdict.
- **The listener test expected a socket that is not LAN reachable.** A UDP
  placeholder on `*:*` classifies as `.unknown`, so the wildcard mDNS responder
  is the socket that appears next to the wildcard TCP and the LAN-bound node;
  the expectation now says so.
- **The Local Network gate in the LAN scanner was English-only.** Its headline
  and its explanation were the last two UI strings with no catalogue entry, so
  a German, French, Russian or Chinese build showed a half-translated banner.
  Both are in all five locales, and `localization_audit.py --strict` is clean.
- **The help window's own chrome ignored the app's language.** Its search
  placeholder, sidebar title and eight shortcut labels were chosen with
  `isRussian ? … : …`, so a German, French or Chinese build saw English
  controls above English articles. They read catalogue keys now and are in all
  five locales. The articles themselves are still written in Russian and
  English; every other language reads the English corpus, stated in the code.

## 5.9.1 — 2026-12-03

### Fixed
- **A working connection no longer reads as a red Internet Check.** On current
  macOS an unprivileged datagram ICMP socket returns the IPv4 header, while the
  parser expected the kernel to strip it: byte 0 was `0x45`, every reply was
  read as a request and all pings counted as 100% loss. The router and public
  latency checks therefore failed while DNS and HTTPS worked, and the verdict
  stopped at "router" or "provider". `ICMPEcho.parseReply` now skips an IPv4
  header when present, and replies are matched by sequence on their own socket
  because some kernels rewrite the echo identifier.
- **ICMP is evidence, not the only evidence.** Even when a router or VPN filters
  ping, a successful captive-portal request proves the whole path works. The
  gateway and latency checks now pass with a note that ICMP was blocked and use
  the HTTPS time for the Internet node, instead of painting a healthy connection
  red and recommending a WAN fix. Without a working web request the old
  router/provider attribution stays.

## 5.9.0 — 2026-12-03

### Added
- **Uptime targets can be removed one at a time or in bulk.** The target list's
  right-click menu now offers Check Now, Turn Off/On and Remove target, with a
  confirmation that says the check history goes too. An Edit button turns the
  list into a selection mode: every row carries a checkmark, the bottom bar
  counts the selection and deletes all chosen targets in one guarded action.
  `UptimeMonitor.remove(ids:)` drops a whole selection and its checks in a
  single store write, so clearing a long list does not rewrite the file once
  per row; the single-target call delegates to it. `AppListRow` gained an
  optional edit-mode mark, and `Tests/UptimeTests` covers the bulk removal.

### Changed
- **The survey inspector is fully split up.** The throughput/RSSI chart, the
  plan tool grid and the points list moved out of `SurveyView` into
  `SurveyPlanCards.swift` with explicit inputs; the view is 1840 → 878 lines
  across the whole cleanup and now holds interaction, drawing and menus only.
- **One table shell in the HTML report.** Eight sections hand-wrote
  `<table><thead>…</thead><tbody>…</tbody></table>`, so header order and
  wrapping drifted per section; `CombinedReportExporter.table` builds all of
  them.
- **The information-element switch is grouped.** `buildInformationElement` was
  one 176-line `switch` over identity, radio capabilities, security, neighbors
  and vendor blocks. It is now a dispatcher over five small functions with one
  shared raw fallback.
- **DoT and DoQ share the lookup half.** Both repeated the same identifier,
  query, framing, parse, truncation check and timed result; only the transport
  closure differs now (`DNSStreamLookup.answer`).
- **One cipher-suite walk in the security parser.** RSN and WPA parsing stepped
  through the same group/pairwise/AKM layout twice; `akmSuites(_:from:)` owns it.
- **One prediction call in the heatmap.** The band, throughput and
  AP-count/interference layers each rebuilt the same
  `SurveyPredictor.predictions` argument list.
- **One save sheet in the analyzer export.** `presentSaveData` and
  `presentSavePanel` spelled out the same panel, window lookup and error path.
- **One scheduler for every background poller.** Nine services built their own
  `Timer`, tolerance, `RunLoop.main` registration and actor hop, and two of them
  had no guard against starting twice. `RepeatingTimer` owns that, including the
  optional first sample, so traffic accounting, app/domain traffic, domain
  attribution, the connectivity watchdog, link automation, live capture
  counters, GPS recording, MCP live actions and the security guard run on the
  same cadence rules.
- **One CSV document.** Seven models assembled their own lines and quoting; the
  app traffic export quoted every field, the HAR export omitted the trailing
  newline, the rest quoted only when needed. `CSVDocument` is the single shape
  now, and the one export that quoted every value follows the shared rule, so
  its rows read `date,app,bytes…` instead of `"date","app","bytes"` (same
  columns, valid CSV, quoted whenever a value needs it).
- **One place runs a short child process.** Eight services each built
  `Process` + `Pipe` + read; `HardwareInventory` and `SystemInterfaceScanner`
  read the pipe *after* `waitUntilExit()`, which hangs as soon as the child
  fills it. `ChildProcessIO` reads first, keeps stderr silent and returns the
  status, so `lsof`, `nettop`, `scutil`, `system_profiler` and `networksetup`
  share one correct shape.
- **One local JSON file store.** `LocalJSONFile` owns tolerant read, atomic
  write, directory creation and the date/format settings; the monitor, uptime,
  diagnostics history, device shelf, app traffic, domain traffic, traffic
  accounting, domain attribution, LAN guard, speed-test history and block-rule
  stores all use it instead of their own encoder/decoder pair.
- **One text escaping rule per format.** Ten private `escape` helpers lived in
  models, views and exporters; three HTML ones escaped only `&` and `<`, so the
  same name meant different output per file. `String.htmlEscaped` and
  `String.csvQuoted` are the only implementations now, with tests.
- **Every local path comes from `LanFiPaths`.** Iperf3 history, MCP live
  actions and snapshots, GPS trips, the DNS switch backup, the OUI database and
  the Settings "Open Application Support" button built
  `Application Support/LanFi` themselves; no file outside `LanFiPaths` touches
  `applicationSupportDirectory` any more.
- **Pass/fail card is its own view, without the copy-paste bindings.**
  `SurveyValidationCard` owns the requirement controls; the eight near-identical
  `Binding(get:set:)` blocks that each rebuilt the requirement and called
  `updateRequirement` are now two helpers (`binding`, `optionalToggle`/
  `optionalValue` for the on/off thresholds), so a new threshold cannot forget
  to persist its change. `SurveyView` is 1840 → 1078 lines across this cleanup.
- **Survey inspector cards are their own views.** The plan header, the coverage
  metrics and the "how to survey" card left `SurveyView` (1840 → 1276 lines
  across this cleanup) for `SurveyInspectorCards.swift`; they take explicit
  inputs, so the average/best they print is always computed from the samples the
  heatmap draws.
- **Dead code removed.** An unused predictive-RSSI helper and three unused tool
  label properties in `SurveyView`, and an unused radiotap length helper in
  `PcapAnalyzer`.
- **Diagnostics checks are a pure builder.** `NetworkDiagnosticsEngine.run()` was
  one 226-line method that both probed and composed the report; the composition
  now lives in `DiagnosticCheckBuilder.checks(snapshot:gateway:dns:http:latency:
  elapsedMilliseconds:publicHost:)`, so the same check order, wording and scoring
  are unit-tested without a radio or a network and `run()` only orchestrates.
- **The survey plan has a renderer.** Grid, heat cells, samples, walls, rooms,
  cutouts, AP markers and the calibration line moved from `SurveyView` into
  `SurveyPlanRenderer`, which receives an immutable snapshot (project, samples,
  scale, zoom, in-progress shapes) instead of reading view state. The view keeps
  interaction and composition; the heat ramp is now one shared function, so a
  sample chip in the list and its dot on the plan cannot disagree.
- **Survey view split by responsibility.** `SurveyView` is 207 lines shorter:
  the heatmap legend (with the shared band colours and titles), the blank-plan
  sheet and the AppKit scroll bridge are their own files, so the view keeps the
  plan and its tools while the legend can be read and changed on its own.
- **One local-store layout.** Monitor, uptime, diagnostics history, the device
  shelf, annotations, sessions and surveys each rebuilt
  `Application Support/LanFi[/Sub]` and created it themselves; `LanFiPaths`
  owns that path now, with the same test-override semantics as before.
- **One device JSON row.** The CLI export and the shelf window's export had
  drifted (the CLI carried risk findings and a check count, the window carried
  notes); the shared fields come from `ShelfDevice.jsonRow(day:)` and each
  caller appends only its extras.
- **One DoT/DoQ connection state machine instead of two.** The two resolvers kept
  byte-identical copies of ready/send/receive/timeout/`finish` handling; both now
  drive `DNSStreamExchange` and differ only in their transport parameters and the
  sentence shown when the peer closes early. The `host[:port]` parsing shared by
  `DoTResolver.custom` and `DoQResolver.custom` is one helper as well.
- **Shared probe and banner helpers.** The ping and router pollers had the same
  private `getaddrinfo` IPv4 lookup (`IPv4Lookup`), and Process Traffic and Open
  Connections had the same copied rule banner (`RuleNoticeBanner`).
- **Removed dead code.** `InformationElementParser` kept a private
  beacon-airtime estimate that nothing in the package called; the scanner has
  the live one.
- **One band mapping instead of four.** The scanner, spectrum capabilities,
  passive scan and live capture each carried their own `CWChannelBand` switch;
  `WiFiBand(channelBand:)` in `Utils/CoreWLANBand.swift` is now the only copy,
  so a band cannot be added in one path and forgotten in another.
- **Async paths no longer block or misuse locks.** The live-capture claim was an
  `NSLock` held across `await` (rejected as an error in Swift 6); it is now a
  flag behind `os_unfair_lock`. The Homebrew installer polls with `Task.sleep`
  instead of `Thread.sleep`, and the MCP reply task captures its directory
  explicitly instead of reading mutable state after suspension.

### Fixed
- **The menu-bar connectivity line could print `Optional(…)`.** It interpolated
  the optional check time; the branch now requires the formatted time.
- **The GPS recorder's weak closures no longer disagree with their capture.**
  The stored closures capture weak references consistently, which Swift 6
  otherwise rejects as inconsistent ownership.
- **Test warnings cleaned up.** Unused `observe` results, an unnecessary `try`
  and unlabeled trailing closures that Swift 6 deprecates are gone.

## 5.8.0 — 2026-12-03

### Added
- **Spectrum Hub.** One sheet lists every spectrum source LanFi knows — RF
  Explorer, Wi-Spy, a Zigbee adapter, a remote WLAN Pi/NetAlly URL and a CSV
  trace — with the reason a source is unavailable, so finding hardware no
  longer means hunting through the Source menu.
- **Zigbee adapter identification.** LanFi probes the serial ports with the
  Z-Stack Monitor and Test handshake (ping, stack version, IEEE address) and
  names the adapter with its firmware version. It reads only those answers: an
  802.15.4 frame capture needs sniffer firmware the app does not flash, and the
  hub says so instead of showing invented Zigbee traffic.
- **Domain history.** Opening a HAR on HTTP Traffic now folds each request's
  host and measured transfer size into a week of hourly per-domain byte totals,
  shown as a "Domain history" card on Process Traffic with today's total and
  CSV export. The totals are the bytes the archive reported for that host, not
  an app's traffic split by hit counts; only host names and byte counts are
  stored, never paths, query strings, cookies or payload.
- **Band and throughput survey heatmaps.** The survey layer picker gained a
  categorical band layer — four fixed colours for 2.4, 5 and 6 GHz and an
  unnamed radio, painted from the strongest placed AP or the nearest survey
  point, never an invented in-between — and a throughput layer that paints only
  points where a throughput test was run, since a signal level is not a rate.
  The legend shows band swatches instead of a ramp for the categorical layer.
- **Throughput vs RSSI.** The survey inspector gained a "Throughput vs RSSI"
  card: the walk's own throughput tests become 5 dB buckets with a median rate
  each, drawn as a line and listed with the point count, RSSI range and spread.
  The curve predicts a rate only between 12 measured pairs and 25 dB of spread
  and only inside the measured range; below that it names what is missing, and
  the predicted throughput heatmap paints a cell only when the strongest
  predicted AP falls inside that range. One adapter and one network, as stated
  on the card.
- **WPA3 v4.0 and PQC readiness in the security audit.** The RSN label now
  distinguishes the combinations WPA3 v4.0 (21 Oct 2026) formalises: mixed
  PSK+SAE+802.1X, SAE+802.1X, WPA3 Enterprise transition and 192-bit
  enterprise. The protocol inspector adds facts for the WPA3 v4.0 revision,
  mixed security on one BSS (with the downgrade caveat) and per-device
  credentials, which a beacon cannot prove either way. For enterprise networks
  it also records that post-quantum (P802.11bt, Draft 1.1 in ballot) is not
  negotiated and that no beacon field reports PQC yet, so it stays a readiness
  note rather than a verdict.
- **802.11bn Draft 2.0 UHR elements.** The decoder stamp moved from D1.4 to
  D2.0 and extension element IDs 151–159 are decoded: UHR Operation, UHR
  Capabilities (NPCA, DSO, P-EDCA, DBE, Co-BF, Co-SR and MAPC enhanced
  measurement), MAPC with its AP-ID flag and capability bitmap, SMD, BSS SMD
  transition parameters, Channel Usage, UHR Mode Change, UHR Parameter Update
  and TXPI. Every element is labelled as a D2.0 draft and keeps its raw bytes;
  UHR Operation in particular shows those bytes instead of guessing the order
  of NPCA/DBE/DSO subfields, so the next draft cannot quietly turn a guess into
  a wrong fact.
- **Unmeasured survey cells are grey.** Where a walk recorded no reading (and
  outside the 5 m confidence radius of every sample) the heatmap now paints a
  neutral grey instead of leaving the floor plan to read as covered, and the
  legend says "grey = no measurement". The colour scale itself was already the
  measured “smart range” built from the walk's 10th–90th percentile.
- **Placed APs cluster and carry names.** At low zoom nearby placed APs collapse
  into one badge with a count and split apart as the plan is zoomed in. Planning
  mode labels each marker: the captured AP name or SSID when the AP was placed
  from a scan, otherwise a stable `AP n`.
- **Aliases in reports.** The combined HTML report's scan table gained an Alias
  column beside the BSSID, and the placed-AP rows use their names instead of an
  anonymous number.
- **Network Insights.** The inspector's flat Issues list became five plain-language
  cards: security (open, WEP, legacy WPA, WPS, missing PMF, or a clean method),
  signal strength against the -67/-75 dBm thresholds with the live SNR, channel
  overlap with the strongest overlapping neighbour named, busy primary channel
  and the Wi-Fi 7 link set. “Consistently busy” needs at least five repeated
  BSS Load samples with 60% of them at or above 60% utilization; a single scan,
  or a BSSID that never advertises BSS Load, says so instead of guessing.
- **Wi-Fi 7 multi-link detail.** Each link row now names its BSSID and, when
  that BSSID is also visible in the current scan, its band, channel, signal and
  generation; the card counts links with and without a BSSID and states whether
  320 MHz is advertised. An EHT BSSID without a Multi-Link element explains the
  Apple scan limit instead of showing an empty list.
- **Clickable access points in the HTML report.** The survey section now lists
  every placed AP as one row — band, channel and transmit power on the closed
  row, antenna pattern, heading and plan position when opened. The disclosure
  uses native `<details>`/`<summary>`, so the report stays a single
  self-contained file with no script and still prints through the PDF path.

### Accessibility
- **Contrast audit.** The status, quality and band colours are now measured RGB
  pairs with one step per appearance, and `Tests/ContrastAuditTests` holds every
  step to WCAG AA (4.5:1) on the card surface and on the 12% tint a status card
  paints under its text. The system accents failed as text: orange and mint sat
  near 2:1, red near 3.9:1. The colour-blind palette had the same problem — the
  published Okabe–Ito hues are made for fills — so each hue now has a darkened
  light step and a lightened dark step and keeps its hue separation.
- **VoiceOver.** Icon-only controls announced their SF Symbol name ("xmark
  octagon", "shield", "chevron down") and are now labelled in words: the export
  menus, the command palette's clear button, the ping port presets, the per-row
  terminate and block-rule actions and the client detail button. In the Spectrum
  Hub each source is one VoiceOver stop that reads its name, state and the
  reason it is unavailable, with the decorative icon hidden and a
  Ready/Unavailable value.

### Fixed
- **A passive scan no longer trusts a silent channel hop.** After every
  `setChannel` the engine now reads the radio back and compares the channel and
  band with the planned step. If the interface reports another channel — the
  known Apple N1 (MacBook Pro M5 Pro/Max, MacBook Air M5) and A18 Pro
  (MacBook Neo) failure on macOS Tahoe where the call succeeds but the radio
  stays put — the run stops and says which Macs do this instead of returning a
  plausible capture of the previous channel. A channel that cannot be read back
  is marked unverified in the run's notes, and an unsupported channel stays a
  note as before.
- **A table is rounded at its own corners, its rows are not.** A bare table
  that paints `appTableSurface()` now gets the same rounded fill and hairline
  border as the cards around it, and `AppTable` no longer clips its rows: every
  row stays a square band edge to edge, so no row picks up a radius of its own.

### Changed
- **More of the core moved into `LanFiCore`.** The spectrum sweep and
  recording models with their store, the spectrum CSV importer, the security
  parser, the ZNP codec and the contrast/palette models are now public
  `Sendable` types in the SwiftPM package, and their seven test files moved
  into the package's own `swift test` target. The 802.11 information-element
  decoder came next, together with `InformationElement`, `OUIParser` (vendor
  database, packed index and custom overrides), `ReducedNeighborReport`,
  `EHTPuncturing` and `SixGHzOperationInfo`; their two test files moved too,
  for 150 package tests. The Wi-Fi model layer, the scanner-aware analyzers and
  the remaining stores stay in the app target until they have a Foundation-only
  seam.

## 5.7.2 — 2026-12-01

### Fixed
- **The opt-in test probes can actually be switched on.** The four tests that
  need the outside world (DoT, DoQ, GeoIP annotation, local Wi-Fi radio) skip
  unless their gate is set, and their comments documented the gate as a plain
  shell variable: `LANFI_LIVE_TESTS=1 xcodebuild test …`. That variable never
  reaches the XCTest host — `xcodebuild` starts it in its own environment — so
  every documented run reported `skipped` and the probes were dead code that
  looked alive. `./scripts/live_tests.sh` now passes the gates the form that does
  arrive (`TEST_RUNNER_LANFI_LIVE_TESTS=1`, `TEST_RUNNER_LANFI_HARDWARE_SMOKE=1`)
  and runs the four of them; each skip message names it. Verified end to end on
  Xcode 27.2: DoT answered `example.com` in 174 ms, DoQ in 2.8 s, the GeoIP
  annotation returned AU/AS13335, and the hardware smoke saw one Wi-Fi interface
  with 30 channels and a 4.5 s passive plan.
- **A repeated localization key is now a failing check, and 21 such keys are
  gone.** Each of the five `.lproj` files defined `Check`, `Clear`, `Export`,
  `Filter`, `Gateway`, `Loss`, `MAC`, `Measuring…`, `Network`,
  `Networks`, `Offline`, `Online`, `Open`, `Reachable`, `Service`, `Stop`,
  `This Mac`, `Unknown`, `Up`, `Walk` and `Local network` twice; `plutil`
  accepts that and every reader keeps the last value, so the first copy was
  dead — and it was the one that read correctly. Russian `Clear` therefore said
  `Чисто` (a leak status) on twenty-odd buttons, and German `Walk` said `Weg`
  on the survey mode chip. The duplicates are merged, and the two keys that
  really carried two meanings are split: the leak badge is `No leak` (de `Sauber`, fr `Net`, ru
  `Чисто`, zh `正常`) while the button keeps `Clear`, and the GPS trip tile is
  `Distance walked` while the survey chip keeps `Walk`.
  `scripts/localization_audit.py` now lists duplicated keys with their line
  numbers and fails `--strict` on them; CI runs that plus `plutil -lint` in the
  lint job, so the next duplicate fails the build instead of hiding.
- **Stat tiles and inspector rows are translated in every language.** `StatTile`
  and `DetailRow` typed their caption `String` and drew it with `Text(verbatim:)`,
  so 28 captions stayed English in German, French, Russian and Simplified
  Chinese — `Across APs`, `Walk length`, `Tagged samples`, `Toggle inspector`,
  `Band / channel`, `Cipher`, `Rate`, `Seen Ago`, `SSID overhead` and the rest.
  Both now take a `LocalizedStringKey`, the two call sites that had pre-resolved
  `String(localized:)` pass the key instead, and every caption has a catalogue
  entry. `scripts/localization_audit.py` reads `label:` in view files, so the
  next one cannot slip back in; service files are excluded because they use the
  same parameter name for Bonjour types and preference suites.
- **The visual check writes screenshots again.** `scripts/visual-check.sh`
  started the built binary directly, and on current macOS that no longer
  realizes the SwiftUI window scene: the app came up in its menu-bar scene only,
  the in-app harness never ran and each capture silently left the previous
  month's PNG in place. Both scripts now launch the bundle through LaunchServices
  (`open -g -W -n`), hand the app absolute paths (its working directory is `/`),
  delete every target before capturing and fail loudly when no PNG appears.
- **Tables stop drawing a rounded frame of their own.** The shared table surface
  clipped the header and the striped rows into a rounded card, and the tables in
  Client Analytics, LAN Scanner and Switch Port Lookup wrapped it inside their
  card, so those screens showed a second, inset frame whose corners cut the
  header and the outer rows. A table now draws a square surface only when it
  sits directly on a page (Connections, Process Traffic, Live Discovery); inside
  a card it keeps just the card's fill and reaches its edges, the way the AppKit
  analyzer's rows do. Rounding belongs to the card around a table.
- **Rotated captures are found under the names tcpdump actually writes (G1).**
  With `-C -W` tcpdump numbers its first part `file0` (zero padded to the count's
  width), not `file`, so a size-capped ring wrote parts the merge and the
  readiness check never saw. Both naming schemes are now picked up once each, a
  lone `file0` takes the named path, and the file-count picker is off while the
  interval rotates, because tcpdump ignores `-W`'s count then.

### Added
- **The switch lookup follows one uplink to the edge port (G15).** A MAC learned
  on a port with a switch behind it used to end at that uplink; LLDP now carries
  the neighbour's advertised management address (`lldpRemManAddrTable`), so the
  sheet offers “Read next switch at <addr>”, chains both answers into one path
  (`core-sw · Gi1/0/24 · VLAN 20 · office → access-sw · Gi0/7`) and the scanner
  inspector shows it as a Path row. When the neighbour advertises no IPv4
  address the sheet says to type it instead of guessing, and a MAC the next
  switch never learned leaves the path unresolved.

### Changed
- **`StatTile` and `ToolkitMetric` stay two components, by decision.** They were
  queued to be consolidated, but they are two looks rather than two spellings of
  one: the survey card puts the value on top in the metric type scale, the
  toolkit row puts a smaller caption above a rounded callout value. Merging them
  would pick one of those looks for the other component's ~100 screens — a design
  change wearing a refactor's clothes — while the defect that started the item
  (captions that could not be translated) was a type annotation in `StatTile`
  and is fixed. See `docs/LOCALIZATION.md`.
- **Observation while the app is closed is dropped from the plan, by decision.**
  The last parity item (G12 in the competitor pass) would need a resident
  background agent and, for anything beyond a plain scan, the privileged helper
  the app explicitly promises not to install; the distribution build is ad-hoc
  signed and no adapter is available here to prove such an agent works. The
  menu bar keeps observing while the window is closed, the login item starts it,
  and the reliability verdict already reports the hours it did not see, so the
  backlog now records G12 as *not planned* with a revisit trigger instead of a
  permanent blocker.
- **Every UI literal now exists in all five catalogues.** The last 183 strings
  that were written straight into views — uptime goals, socket rules, spectrum
  import help, survey verdicts, diagnostic labels and their longer explanations —
  were falling back to English in German, French, Russian and Simplified Chinese.
  They are now keys with translations in `de`, `fr`, `ru` and `zh-Hans`; record
  types, commands, token lists and MCP wire errors stay identical everywhere.
  `scripts/localization_audit.py` reports zero gaps, and it no longer counts test
  fixtures as translation debt.
- **Help stays a two-language document by decision.** `Views/HelpView.swift`
  keeps its hand-written English and Russian sets and is now a recorded
  exception (`SKIP_FILES` in the audit, explained in `docs/LOCALIZATION.md`): six
  topics of long prose are not worth shipping unreviewed in three more
  languages. Help chrome that already reads from the catalogue is translated.
- **One copy helper, and copy actions that leave the old contents behind are
  gone.** Forty call sites paired `clearContents()` with `setString` by hand;
  they now go through `Clipboard.copy(_:)`/`copy(lines:)`, so every report,
  command and single value is copied the same way.
- **Values can be selected where they are shown.** The shared tiles, chips and
  type badges, and the Whois and subnet detail rows, now allow text selection,
  so a reader can take a number or an address straight from the screen.
- **⌘C copies the selected row of a SwiftUI table.** `AppTable` takes an
  optional `copyText`, focuses on a row click and copies that row's text; the
  LAN scanner's device table uses it to copy the full device summary.
- **One status pill and one section caption for the whole app.** The toolkit kept
  its own pill, tone and caption next to the shared `StatusPill`/`SectionLabel`:
  two shapes, two paddings and two dot sizes for the same idea. The 35 toolkit
  pills and 96 captions now use the app-wide pair, and `StatusTone` gained the
  `running` case the toolkit needed.
- **Dates are formatted by a shared formatter.** Exporters, CSV writers, device
  tables, the menu-bar sparkline and the inspector built a `DateFormatter` or
  `ISO8601DateFormatter` per field, per row or per cell, which cost more than the
  text it produced. `Utils/TimeFormatting.swift` now owns one ISO formatter and
  the four locale recipes the UI asks for.

### Removed
- **The `release/` asset copies leave version control.** The directory held a
  committed copy of the 5.0.2 DMG, ZIP, CLI archive, appcast, checksums and
  notes while `project.yml` moved on to 5.7.x, so a repository audit read
  artifacts seven releases old, and any `git commit -a` was one keystroke from
  recording their removal by accident. Tagged releases publish the same files to
  GitHub Releases through `release.yml`, so the local snapshot
  `scripts/release_artifacts.sh` writes is now a git-ignored build output (its
  `--commit` flag went with it).
- **Dead screens and helpers.** The unused `DiagnosticsView` (the internet check
  ships as its own tool), the `ComingSoonToolView` and `WiFiRedirectToolView`
  nobody routed to, the `PingOutputParser` and `LANGuard.newDevices` helpers that
  only their tests called, and the unused `SpectrumSourceKind`,
  `LiveThreatPresentation`, `PingResultSummary` and `ShelfSort` blocks. Two
  compiler-flagged unused values and a redundant `??` went with them.

### Fixed
- **MCP `ping` honours its `timeout` argument.** It was parsed and then dropped,
  so every probe used the 1.5 s default.

### Added
- **A snapshot diff now says which changes somebody meant (G5).** Comparing two
  snapshots prints a verdict above the list: expected changes are a planner's
  own edits (a channel move, a wider channel, stronger security, a stronger
  signal), “to check” ones are a narrower channel, a radio-generation swap, an
  SSID rename or a new radio, and unexpected ones are weaker security, an AP
  that stopped broadcasting and a signal that fell by more than 10 dBm. Security
  is ranked WPA3 > WPA2 > WPA > WEP > open, so an unknown label never reads as a
  hardening.

- **The survey heatmap paints noise, SNR, AP count and interference, not just
  signal (G9).** A layer picker in the legend switches the plan between the
  signal it already showed, the noise floor and SNR recorded with the walk, and
  two derived from the placed APs: how many radios reach a cell at −70 dBm or
  better, and the serving-to-interference ratio. SNR gets its own palette window
  instead of being clamped into the dBm range, and a point with no recorded
  noise floor is drawn neutral rather than with an invented SNR.

- **AP placement is optimised against the floor, and the design lists what to buy
  (G13).** The Survey planning sheet can place access points with the same 3D
  predictor the heatmap uses, so walls, obstacles, cutouts, antenna patterns and
  transmit power decide where they go instead of the room's area alone: each
  round adds the spot that brings the most cells to the target, stops at the AP
  budget, and reports coverage, the worst cell and why it stopped. A bill of
  materials groups the layout into band/channel/pattern/power lines with a total.

- **Sensors are found on the local network instead of typed in (G3b).** The
  Remote Sensors sheet browses Bonjour and probes port 22, lists the SSH-capable
  hosts with the name they publish, and opens the editor pre-filled — the
  `wlanpi` account is offered when the device names itself so. Nothing is saved
  without confirming, and manual entry is unchanged.

- **Switch port lookup speaks SNMPv3 (G15).** The sheet now offers v2c or v3 with
  a USM user, a security level, MD5/SHA-1/SHA-256/SHA-512 authentication and DES
  or AES-128 privacy, walking the same bridge and LLDP tables. A read discovers
  the engine id, boots and time first, re-discovers once on `notInTimeWindow`,
  and reports a wrong user or password as rejected credentials; v2c behaviour is
  unchanged.

- **Sensors capture at the same time, not one after another (G3).** “Capture on
  all sensors” starts every saved sensor in its own task and merges the results
  in configured order, so a walk covers all its radios in the time of one
  capture. Each sensor has a deadline; one that misses it is stopped with its
  ssh child and reported next to the frames the others delivered.

- **Live captures can rotate on a time interval (G1).** A “Rotate every” picker
  (1/5/15 minutes) adds tcpdump's `-G` and keeps the indexed part names the merge
  already handles, so a long capture is still one file in the app. It is disabled
  while Wireshark streams, like the size cap.

- **Surveys simulate roaming over the placed APs (G13).** A virtual client walks
  the recorded points in time order with a 5 dB roam margin; the Pass/fail card
  and the report show predicted roams, sticky points and weak points, labelled
  as a prediction rather than a device simulation.

- **Survey pass/fail can judge SNR (G9).** Points now keep the noise floor they
  were taken at, and an optional SNR floor is checked against RSSI − noise;
  points without a noise floor are reported as unmeasured rather than failed.

- **A survey report flags points taken on an 802.11b-only BSSID (G7).** Each
  point records whether its BSSID advertised only legacy basic rates, and the
  combined report counts those points even when their signal passes.

- **A spectrum recording exports as a waterfall PNG (G11).** “Export waterfall…”
  in the replay bar writes the whole recording as one image, newest sweep on top,
  over its own frequency span and with the heat ramp scaled to the measured
  values; long captures are sampled down to 600 rows.

- **The menu bar takes a display pattern (G16).** A template such as
  `%N | Ch %C@%W MHz` can now drive the label using network, channel, width,
  band, signal, quality, throughput, latency and route latency, with `%%` for a
  literal percent; unknown tokens show as `?` and are flagged in settings.

- **A saved snapshot opens back in the table (G5).** The snapshot window's “Open
  in table” menu restores A or B through the normal session path, so a before/after
  pair can be inspected without a live scan. Only the metrics a snapshot stores
  are filled in; undecoded fields stay empty.

- **Survey pass/fail can judge each band separately (G9).** Each point records
  its band, and the requirement holds optional per-band RSSI floors (2.4, 5 and
  6 GHz) that fall back to the general one, appear in the summary and are edited
  in the Pass/fail card. Older surveys still decode without the new keys.

- **Switch uplinks carry the far end's port ID and chassis (G15).** LLDP now
  decodes `lldpRemPortId`, `lldpRemChassisId` and `lldpRemSysDesc`, prefers the
  far end's own port name over its description, and shows the chassis and
  advertised model under the uplink in the switch lookup sheet.
- **The monitor keeps a week by default (G10).** Retention now starts at 7 days
  with a 5-minute sample cadence, so the reliability score and its observation
  gaps cover a week without changing the picker first.

- **Decoded fields reach the report and the sort menu (G4).** The combined HTML
  report gains a “Decoded fields” table of stable keys and values for the
  strongest networks, and a promoted field column can now be sorted — numeric
  values numerically, text alphabetically — with the choice surviving relaunch.

- **Decoded fields over MCP (G4).** `lanfi_decoded_fields` exposes the same
  catalogue the column picker uses: filter by SSID/BSSID, narrow to a group, or
  ask for one stable key and get the value (or `present: false`) per network.
  Values that only existed in the inspector — RNR neighbours, MLO links, vendor
  IEs — are now readable by an agent from the live snapshot or an exported scan.

- **A Wi-Fi Calling (ePDG) check (G17).** Diagnostics now has a Wi-Fi Calling
  screen: pick a carrier or type its MCC/MNC, and LanFi resolves the 3GPP ePDG
  names for it (zero-padded and operator form), reporting addresses and latency
  per name with a timeout. A resolution only proves the DNS half — the copy says
  so, and that IKEv2 on UDP 500/4500 can still be blocked.

### Added
- **Each survey floor carries its own slab loss (G19).** A concrete floor above a
  wooden one no longer shares one global number: the multi-floor sheet sets a
  material per floor (drywall, wood, concrete, metal deck, or the sheet's
  default), the 3D predictor sums every crossed slab and every crossed floor
  height, and the choice is saved with the survey on that Mac.

### Added
- **The survey heatmap scales to the measured signal range (G19).** A clean site
  no longer looks uniformly green: the ramp now spans the survey's own readings
  (outer tenth trimmed, narrow spans widened, clamped to a readable dBm window),
  and the legend shows those numbers with a “measured scale” note. Falls back to
  the fixed −90…−40 dBm window when there are fewer than four values.

### Added
- **Bounded capture files: a ring of 2, 4 or 8 parts (G1).** Alongside the size
  cap, the capture screen can now tell tcpdump to overwrite its oldest part
  (`-W`), so a long session cannot fill the disk. When a ring wraps, the parts
  are no longer in name order; LanFi orders them by their first record and merges
  into one file in capture order, so everything downstream still reads a single
  capture.

### Added
- **Spectrum sweeps can be recorded and replayed (G11).** The hardware spectrum
  window records every RF Explorer sweep with its timestamp into a bounded
  local file (10 minutes or 3600 frames, oldest frames dropped, a hard stop at
  either limit), saved as `.lanfispectrum` next to the app's other data in
  `~/Library/Application Support/LanFi/spectrum-recordings`. A scrubber and play
  button replay the recording at its own recorded cadence, the trace and peak
  marker follow the frame under the playhead, Live returns to the analyzer, and
  Export CSV writes the displayed frame in the existing `frequency,dbm` format.
  A truncated or foreign file is refused with a message instead of a guessed
  playback. Covered by `LanFiTests/SpectrumRecordingTests` (cadence, both trim
  limits, round-trip, truncated, empty, newer-format and invalid-frame cases).

### Changed
- **Scan imports accept the Aruba Utilities header spellings.** `Channel Width
  (MHz)`, `Security Mode`, `Signal (dBm)` and their close variants now map to
  width, security and signal instead of landing in the unmapped-column report,
  matching what WiFi Explorer Pro gained for the same exports.

### Fixed
- **A period when LanFi was closed is no longer scored as a quiet network
  (G10).** The reliability verdict now measures the holes in the monitor window:
  gaps longer than both two minutes and five times the usual sample interval
  become `gaps`/`unobservedSeconds`/`coverage`, and a window under 50 % coverage
  reports “not enough data” instead of a score. The Monitor card and the combined
  report say how long nothing was observed.

### Changed
- **Toolkit, inspector, survey and settings strings are translated.**
  141 further strings — tool descriptions, offline capture and HARTraffic
  statuses, the roaming walk test, passive scan and its errors, the empty
  states, RF overview help, inspector sections for annotations, proximity and
  regulatory detail, the table's column menu, location status, scheduled
  reports, controller accounts, login-item state, 6 GHz power modes and survey
  planning text — now exist in all five languages. The untranslated backlog is
  175.
- **Security, monitor, survey, first-run and filter strings are translated.**
  107 further strings — the 802.11 reason codes and Security Watch findings, the
  monitor's alerts, histories and clear confirmation, survey planning, the
  first-run welcome and location explanation, known-network QR copy, hardware
  spectrum and the filter bar — now exist in all five languages. The
  untranslated backlog is 316.
- **Settings, snapshot comparison and menu commands are translated.** Another
  38 strings — vendor OUI overrides, the diagnostics bundle and crash-log
  actions, the scan snapshot screens, and the menu-bar commands and their help
  entries — now exist in all five languages. The untranslated backlog is 424.
- **The toolkit plans no longer call delivered tools “planned”.** Whois, GeoIP,
  DNS Propagation, Visual Traceroute and the Local Network permission hint are
  marked delivered in `TOOLKIT_PLAN.md` and `TOOLKIT_PHASE2_PLAN.md`; the
  remaining open boxes all need an Apple Developer Program account or a
  privileged capture helper.
- **The field catalogue, decoded fields and scan-mode plan are translated.** 65
  more strings that only existed as literals — every Wi-Fi column description
  (airtime, BSS Load, SNR, punctured channels, spatial streams and the rest),
  the MCS/PHY field names and the 6 GHz scan-mode limits and statuses — now
  exist in all five languages. No duplicated keys were added: the same literal
  appears in several files but has one catalogue entry. The untranslated
  backlog is down from 527 to 462.

## 5.7.1 — 2026-11-27

### Added
- **Capture on all sensors, merged into one trace (G3).** Remote sensors can now
  capture in one run: LanFi walks the saved sensors one at a time, reads each
  pcap, and writes a single pcapng where every sensor is its own interface
  (`if_name` = sensor name, `if_description` = host). Packets are ordered by
  timestamp across sensors, so Wireshark shows which radio saw each frame and
  an unreachable sensor is reported in the sheet without discarding the others.
- **Sensor attribution in a merged capture (G3).** The analyzer now reads each
  pcapng interface's name and keeps it with every frame, so the Offline Capture
  screen can say which radio saw a beacon, a client and a deauth/disassoc frame:
  the capture table, the Clients sheet and the Management-frames table gain a
  Sensors column, a finding names the sensor that saw the deauth, and CSV/JSON
  exports carry the names. The packet index is the single reader for both
  analyses, and the duplicated pcap/pcapng readers were removed.
- **Switch port lookup (G15).** The LAN scanner can ask a switch where a device
  is plugged in: it walks the BRIDGE-MIB and Q-BRIDGE forwarding tables and the
  LLDP neighbours read-only, then shows the port, the VLAN (and its name) and
  the port's far end for the selected MAC. The sheet is opened from the device
  inspector, defaults to the scan's gateway, keeps the community in memory for
  that one read and says so. Devices behind another switch, on Wi-Fi, or absent
  from the table are reported as such instead of guessed.
- **An authorized device inventory.** Network Guard now remembers every device
  with its first and last sighting and a trust flag the user sets per device or
  for the whole list. The scanner shows how many devices are not trusted yet
  and how many known devices this scan did not return. Files written by the old
  key-only guard are adopted as trusted, so upgrading does not flag the whole
  network as unverified.
- **Reliability score and problem history (G10).** The Wi-Fi Monitor no longer
  only plots the recorded window; it judges it: a score out of 100 with a
  grade, the share of samples at a weak signal, and a ranked problem list
  (disconnects, failed roams, deauth bursts, security, gateway, DNS and VPN
  changes, channel changes) with counts and time ranges. Fewer than ten samples
  or five minutes of history reports “not enough data” instead of scoring
  noise. The combined HTML and PDF report gained the same Reliability section.
- **Inferred device types.** A scanned device's kind is now chosen from a shared
  classifier (advertised role, then Bonjour/UPnP services, then open ports, then
  the MAC vendor or hostname), and the inspector labels the row “Kind ·
  inferred” unless the device described itself.
- **A localization audit.** `scripts/localization_audit.py` reports locale
  parity and lists UI literals that never reached
  `en.lproj/Localizable.strings`; 27 of those shared strings (Sensors, the new
  capture labels, Delete, Reload, Copy SSID and friends) are now translated in
  all five languages.

### Changed
- **Whois and GeoIP share one page, and it starts empty.** One target field runs
  both lookups and both answers are visible at once, so the location is no
  longer hidden behind a tab that also hid the registration. GeoIP no longer
  fills itself with this Mac's public address on open — that put the local
  connection under every registration answer — so the bottom half appears only
  after a search or when My IP is pressed, and My IP is an explicit mode that
  hides the Whois answer instead of stacking under it.
- **The survey plan moves like a map.** The drag gesture used to be the only way
  to pan and a trackpad scroll did nothing at all; the plan now pans with a
  two-finger scroll as well as a drag, and zooms with a pinch or the −/+/reset
  buttons. Clicking still records a point, and the heat map, overlays and
  calibration stay in plan coordinates.
- **The Overview answers “is anything wrong?” first.** A plain-language card lists
  what needs attention (no internet, captive portal, VPN leak, DNS mismatch,
  weak signal, unprotected network, hidden SSIDs) and links straight to the tool
  that explains it; when nothing is wrong it says so in one line. The Automation
  tile that most people never opened is now a Signal tile with the dBm value and
  a word for it, and the connection card names the signal in words as well.
- **Connections is quieter and keeps its sidebar entry.** Sockets, Traffic and
  Rules share one screen, but switching to Traffic selected a tool that is
  hidden from the sidebar, so the highlight vanished until the first tab was
  back; the sidebar now always highlights the screen's host entry. Four toolbar
  switches moved into one Filters menu, the duplicate socket/process chips and
  an extra stat tile are gone, the per-socket protocol became part of the Local
  address, and the two traffic cards sit side by side. Every action, column value
  and block-rule path is still reachable.
- **Path Check is now a shortcut of Port Scan.** The reachability screen had its
  own TCP connect loop, target/port parsing and result type, duplicating the
  scanner. The screen is gone: its deep link routes to Port Scan, and the
  `lanfi_path_check` MCP tool runs the shared `PortScanner` probe. A reachability
  check is a thirty-two-port scan, so it now reports the same states and timings.
- **The empty device shelf links to the scan that fills it** (“Scan now” switches
  to the Scan tab) instead of only describing where to go. The two LAN tabs stay
  separate: one is a live sweep, the other the history that outlives it.
- **Known Networks, GPS map, the site survey and NAT now use the shared header,
  padding and card components.** Known Networks moved five figures out of a
  fixed-height toolbar into one caption; the survey and GPS screens use
  `ToolkitHeaderBar` instead of hand-built strips; NAT no longer centres its
  controls, which is why its target field used to sit in the middle.
- **Location Services is asked once, at launch, for the whole app.** The request
  and the status check moved out of the Wi-Fi analyzer into `LocationAccessCenter`,
  so every screen sees the same answer and picks up a change made in System
  Settings. A wide prompt names the features that depend on the permission and
  offers Allow / Open Settings / Check Again / Continue without; a one-line
  banner in the app shell reopens it from any tool. The analyzer no longer
  replaces its table with a permission empty state — without access it keeps
  showing signal and channels and the banner explains what stays hidden.
  The GPS map and the site survey no longer own a location manager that could
  ask the system themselves: they read a fix through the same module and wait
  for its answer, and the survey tool shows the shared prompt instead.
- **Sixty more shared labels speak all five languages.** Air time, channels,
  capture controls, controller rules and the common copy/forget/disconnect
  actions were English-only in every locale because they never reached the
  catalogue; they now do, and `scripts/localization_audit.py` ignores sample
  values (`1.1.1.1`, `AA:BB:CC`, `-70 dBm`) so its count reflects real copy.
- **The capture, workspace and inspector screens are translated.** Another 122
  strings — the capture sheet's trigger, hop, truncation and Wireshark help, the
  scan mode/interval toolbar, channel and SNR history, the field catalogue, the
  general settings page and the device shelf's QR, warranty and wake controls —
  existed only as literals, so every language showed them in English.
- **HTTP traffic, sockets, per-process traffic, Security Watch and the survey map
  are translated too.** 68 more strings: HAR import and credential redaction,
  block rules and socket termination, the nettop privacy note, twin/downgrade
  heuristics and baseline controls, and the GPX import/export and location
  actions. The untranslated-literal backlog is down to 527.

### Fixed
- **Tables span their card.** Columns now fill the width, with no gap between
  the card edge and the first or last column; the density and per-cell inset are
  unchanged.
- **Network Guard inventory follows the network it was scanned on.** Entries
  now remember their subnet and scan interface, so a laptop that moves between
  networks no longer reports another network's devices as "known devices were
  not seen" or claims a device is trusted everywhere. Each network's first
  scan adopts its devices silently; files written before this change keep their
  entries and are attached to the network they are next seen on.
- **The Traffic tab no longer drags its tab strip off the top.** The per-process
  cards and table now scroll like the sockets tab instead of overflowing a
  short window once sampling starts.

## 5.7.0 — 2026-11-26

### Added
- **A “Support LanFi” button at the bottom of the sidebar.** It opens a sheet
  with one button per support destination (Boosty and DonationAlerts today),
  read from the same `.github/FUNDING.yml` that GitHub renders for the
  repository's Sponsor button.
  The file is copied into the app at build time, so the list changes with a
  rebuild and nothing is downloaded at run time.
- **Client card and a signal locator.** The Captured clients table now opens a
  detail sheet for one client: vendor, SSID/BSSID, first and last frame, frames,
  retries, airtime and probes, plus the PHY generations, MIMO order, supported
  rates, 802.11r and PMF capability decoded from its association request (its
  AP's beacon is used, and labelled as such, when no association frame is in the
  capture). The same sheet has a locator: it samples the BSSID's RSSI as fast as
  CoreWLAN returns scans, shows a smoothed large readout with a trend line and a
  sparkline, reports “signal lost” after three seconds of silence, and can ping
  when the signal gets stronger. It is labelled signal guidance, not direction
  finding, and states that it follows the access point because macOS exposes
  per-client RSSI only during a privileged monitor capture.
- **Per-BSSID airtime and a legacy 802.11b flag.** A capture now attributes the
  airtime each access point reserved (Duration/ID of its transmitted frames) and
  ranks the BSSIDs, so “the channel is busy” becomes “the neighbour's AP took
  68% of it”. Client Analytics gains a Channel airtime table and an insight for
  the busiest BSSID. A new **Legacy 802.11b** column and inspector row flag an AP
  that advertises only 1/2/5.5/11 Mbit/s basic rates, and directed data frames
  sent at those rates are counted from the radiotap rate.
- **Decoded-field catalogue and field-backed columns.** Data → “Decoded
  Fields…” lists every value LanFi decoded but does not tabulate — frequency,
  DFS/PSC, puncturing, beacon timing, basic rates, WPS model, PMF, 6 GHz power
  mode, MLO links and each information element including vendor IEs. Any field
  can be promoted to a real column by its stable key (`radio.frequency`,
  `mlo.apmld`, `ie.element.221.0`). “Export CSV (All Decoded Fields)…” writes
  one column per field key across the whole scan, with absent values left
  empty rather than guessed.
- **Survey pass/fail requirement.** Surveys can be judged against the user's own
  thresholds (minimum RSSI, optional minimum download and maximum latency). The
  profile is off until chosen, the plan marks failing points with a red ring,
  the inspector shows pass percentage, failing points and the worst area, and
  the PDF and combined HTML report carry the requirement and its verdict. Noise
  and SNR are not recorded per point, so they are not judged or invented.
- **Foreign scan CSV files import with their own column names.** The importer
  now recognises AirPort Utility, Aruba Utilities, Analiti and Mobile Eye style
  headers, units in cells (`-52 dBm`, `80 MHz`), frequency-only exports
  (channel and band derived), and reports the columns it could not map instead
  of dropping them silently.
- **Scan snapshots and a diff between two of them.** Data → “Save Scan
  Snapshot…” stores the visible scan under a name, and “Compare Snapshots…”
  opens a window where A is the older scan and B the newer one: added, removed
  and changed BSSIDs, with channel, width, security, generation and a signal
  shift of 10 dBm or more. The diff exports to CSV; snapshots live in
  `~/Library/Application Support/LanFi/scan-snapshots.json` and are never
  uploaded.
- **Environment baseline with a “new access point” alert.** The first scan of a
  place seeds a local baseline of BSSIDs; later scans report BSSIDs outside it
  once — in the Monitor event log, as an optional notification, and as a card in
  Security Watch with Accept / Reset actions. Pending BSSIDs survive a
  relaunch; moving to a different site is one Reset away. New alerts are on by
  default and share the existing per-kind cooldown.
- **Capture limits: size cap, rotated parts and data-frame slicing.** A live
  capture can now rotate the file at 50/100/250/500 MB (tcpdump `-C`); the
  numbered parts are merged back into the single file the rest of the app reads,
  so analysis, MCP and profiles keep working unchanged. “Data frames” truncates
  data-frame payloads to 128/256/512 bytes after the capture while leaving every
  management and control frame whole, so IE decoding is unaffected. Captures can
  also run up to 10 minutes now, not 2.
- **Live Wireshark streaming and a Stop button.** With Wireshark installed, the
  capture is tailed into a `wireshark -k -i -` session while tcpdump is still
  writing, so frames appear live without running Wireshark as root; the file is
  still saved. Stop writes a marker next to the capture that the privileged
  shell checks once a second, which ends the run without a second password
  prompt.
- **Multi-channel capture control.** A channel list longer than one is now tuned
  by LanFi during the capture (100/150/250/500 ms dwell) instead of being left
  to macOS, with the band kept alongside the channel number so a 6 GHz PSC and a
  2.4 GHz channel with the same number are not confused. “6 GHz: preferred
  scanning channels only” filters the band’s channel list to PSC.
- **DNS-over-QUIC in the DNS console.** The Compare card now queries AdGuard and
  Google over DoQ (RFC 9250) next to the UDP, DoH and DoT rows, with
  `quic://host:port` for a custom resolver. A blocked QUIC path is shown as a
  failed row, not dropped.
- **Per-client airtime and retries in Client Analytics.** The capture pass sums
  each client's Duration/ID field and counts retransmissions, so the clients
  table shows Retries and Airtime per client and the insights call out a high
  retry rate and a single client that dominates the channel.

### Changed
- **The OUI vendor index is cached as a binary file.** The packed lookup table
  is written to `oui-index.bin` and reused while its fingerprint matches the
  text database, so a cold launch no longer reparses the 1.7 MB list before the
  first scan can name a vendor.

## 5.6.34 — 2026-11-22

### Fixed
- **The supervised-process startup test no longer races the scheduler.**
  `testChildThatExitsDuringStartupFailsTheStart` now yields in the readiness
  probe before answering, so the child's exit is observable even on a loaded
  CI runner. The flaky failure stopped the v5.6.33 release before any artifact
  was published.

### Changed
- **First published release since 5.6.16.** This build ships every change from
  5.6.17 through 5.6.33, and the release notes collect all of those sections
  below this heading.

## 5.6.33 — 2026-11-22

### Changed
- **Tagged, but never published.** The tag's release run failed on the flaky
  supervised-process test above, so nothing was released. Its changes ship in
  5.6.34 together with every version from 5.6.17 to 5.6.32.

## 5.6.32 — 2026-11-22

### Changed
- **One chip and one list row.** Band filters, scan-mode chips and the filter
  popover button now share `AppChip`; Uptime targets and connection-rule targets
  use `AppListRow`. Selection, tint, height and stroke no longer drift between
  the analyzer bar and the toolkit.
- **Surface tokens instead of repeated colours.** Warning banners, connected-
  network pills, scanner blocks and chart bars use `DesignToken.Surface`
  (`warningFill`, `dangerFill`, `tintFill`, `selectionFill`, `border`) instead of
  per-screen opacity literals.

## 5.6.31 — 2026-11-22

### Added
- **Scheduled combined report.** Settings → Automation can now write the
  combined handover report as HTML on the existing timer, using the latest
  survey, current scan, speed history and monitor events. Scan CSV/PDF
  snapshots stay available.
- **WFA Capabilities decoding.** Wi-Fi Alliance vendor element 0x23 now names
  QoS Management DSCP Policy, Unsolicited DSCP Policy and Non-EHT SCS Traffic
  Description, with the raw bitmap and extra octets shown.

## 5.6.30 — 2026-11-22

### Added
- **No-coverage cutouts in surveys.** A new Cutout tool draws polygons for the
  outside of the building, lift shafts and sealed voids. Measured and predicted
  heatmaps, the 3D view and the PDF report leave cut-out cells empty instead of
  painting signal there. Old survey files decode with no cutouts.

## 5.6.29 — 2026-11-22

### Added
- **Multi-floor measured/predicted diff.** The 3D survey view now shows a chip
  per floor with its measured average, its predicted average from an 8×8 grid
  and the delta, coloured when the model is off by more than 6 dB. It follows
  the floor-loss slider, so a whole-building comparison stays consistent with
  the coverage overlay above it.

## 5.6.28 — 2026-11-22

### Added
- **Calibration against walk samples.** When a survey has access points and at
  least three measured points, the app compares measured RSSI with the predicted
  value, applies the median offset to the predictive heatmap, 3D view and PDF
  report, and shows the offset, point count and residual in the Coverage card.
  A toggle turns it off; without enough points the model stays untouched.

## 5.6.27 — 2026-11-22

### Added
- **Antenna patterns in the predictive survey.** New access points can be omni,
  90° directional or 60° panel with an eight-way heading. The predictor applies
  a smooth off-axis loss (up to 15/20 dB behind), and “Apply antenna to all APs”
  updates an existing layout. Survey files without antenna fields decode as
  omni.

## 5.6.26 — 2026-11-22

### Added
- **Throughput and latency per survey point.** The Points card in Site Survey
  gains a Measure action: one networkQuality pass is attached to the newest
  point and saved with the project, so a walk records not just RSSI but the
  throughput actually available at that spot. Points without a measurement keep
  the old file format.

## 5.6.25 — 2026-11-22

### Added
- **Measured roam impact.** Roaming Test can now start a gateway loss probe:
  native ICMP once a second while walking. Every BSSID transition gains its
  packet loss over ±3 s and the reconnect gap between the last reply before the
  roam and the first reply after it, shown per roam and as average loss and
  worst reconnect in the summary card.

## 5.6.24 — 2026-11-22

### Added
- **Material-aware survey walls.** The structure menu now draws walls as
  drywall (3 dB), wood (4 dB), glass (6 dB), brick (10 dB), concrete (15 dB) or
  metal (25 dB) at 5 GHz, and the preset is stored with the wall. Older survey
  files and custom walls keep their 8 dB value.
- **Adjustable inter-floor loss.** The 3D multi-floor prediction takes a
  0–30 dB floor-loss value (default 12 dB) instead of the hard-coded term, so
  stacked floors can be modelled for the building rather than a generic slab.
- **Branded combined reports.** The survey's report title, client name and notes
  now head the combined report and add a Notes section in both HTML and PDF.

## 5.6.23 — 2026-11-22

### Added
- **PDF combined report.** Data → Export Combined Report as PDF… renders the
  same self-contained HTML report through WebKit and saves a paginated PDF, so
  handover no longer needs the browser's print dialog.
- **Scan CSV export from Shortcuts.** The new “Export the Wi-Fi scan” intent
  returns a dated CSV (SSID, BSSID, band, channel, width, signal, security,
  vendor) to Files or any Shortcut action.
- **RSNXE Override and RSN Selection decoding.** Vendor elements 0x2B and 0x2C
  from the Wi-Fi Alliance OUI now show field length, SAE H2E/SAE-PK, Protected
  TWT/WUR, Secure LTF/RTT, PBAC and the selected RSN variant, with truncation
  reported instead of a silently partial decode.

## 5.6.22 — 2026-11-22

### Added
- **Known networks are now an inventory, not a list.** Each saved SSID shows
  every visible BSSID with its best signal, band/channel, width, generation and
  live security. Counts cover saved, in range, not in range, weak security and
  visible-but-unsaved networks; filters and sorting apply to the list, CSV/JSON
  export follows the current view, and the detail pane lists all access points
  and warns about open, WEP or legacy WPA networks. Passwords are still never
  read.
- **802.11bn decoder versioning.** Protocol profiles stamp the tracked draft
  (`802.11bn D1.4`) and say that Wi-Fi 7 is decoded as 802.11be/EHT.

### Fixed
- **Tables reach the edges of their cards.** A table inside a padded card used
  to keep the card's side inset, leaving a narrow strip on both sides; tables
  now bleed to the card edge while cell text keeps its inset.

## 5.6.21 — 2026-11-22

### Added
- **Native diagnostics probe.** Ping no longer spawns `/sbin/ping`; LanFi
  builds and checks ICMP echo packets itself on an unprivileged datagram
  socket, so macOS cannot withdraw Local Network access from a child process.
- **Live capture counters.** The capture footer updates deauth, disassoc,
  EAPOL-Key, handshake, PMKID and burst counts once a second while tcpdump is
  still writing the pcap.
- **BLE beacon scanner.** Settings → Hardware passively decodes iBeacon and
  Eddystone UID/URL/TLM advertisements (no connection, no write) and shows
  RSSI, identifiers and telemetry. Zigbee is analysed as a 2.4 GHz coexistence
  map with quiet channels.
- **Spectrum hub.** Sweeps from RF Explorer, a Wi-Spy/Chanalyzer CSV, a remote
  WLAN Pi or a NetAlly export share one classifier for Wi-Fi, microwave,
  narrowband 2.4 GHz, cordless and wideband interferers; remote sources can be
  fetched over HTTP from the Source menu.
- **Router/NAS polling.** Read-only SNMP v2c GET of standard interface
  counters and SSDP discovery in Settings → Hardware. The community is asked
  per request and never stored.

### Changed
- Protocol profiles stamp the decoder draft (`802.11bn D1.4`) and state that
  Wi-Fi 7 is decoded as 802.11be/EHT.
- The Bluetooth usage description ships in Info.plist; new strings are in all
  five locales.

## 5.6.20 — 2026-11-22

### Added
- **Opt-in DNS switching.** The resolver benchmark now has a "System resolver"
section: it shows the chosen network service and its current servers, and
"Use…" on Cloudflare, Google or Quad9 opens a confirmation sheet with the
current and the pending servers before anything happens. Confirming runs
`networksetup -setdnsservers` plus the DNS cache flush through one macOS
administrator prompt. The previous setting is recorded only after success, so
"Revert to previous…" restores it, or DHCP when no manual servers were set.
Nothing switches automatically.
- **Contacted domains per app.** Process Traffic now attributes host names to
apps from a HAR opened on HTTP Traffic (IP → host only) and from cached reverse
DNS of connection endpoints, sampled every five minutes while Process Traffic
is on. The card shows the strongest host per app, can export CSV, and keeps
seven days. Only host names are stored; paths, query strings, cookies and
payload are never read, and LanFi's own connections are excluded.

### Changed
- The "App history" note now separates byte totals from host attribution
instead of claiming no domains are stored. New strings ship in all five
locales.

## 5.6.19 — 2026-11-22

### Added
- **MCP live actions.** `lanfi_scan_now`, `lanfi_start_capture` and
`lanfi_survey_sample` ask the running app to scan Wi-Fi, run one bounded
capture or tag the newest survey sample with the current location. Requests
travel through a local file mailbox (`MCPLiveActionStore`), are executed by
`MCPLiveActionService` on the app's view models and never open a port. Off by
default in Settings → MCP.
- **GPS Map.** A new Wi-Fi tool pins scanned networks on MapKit while an opt-in
trip records: open networks are red and secured ones green, the strongest
position per BSSID wins, and saved trips can be reopened or exported as
GeoJSON and CSV. Location is used only during a trip, stays local, and is never
attached to the live scan.

### Changed
- **Location copy and localisation.** The usage description now also covers GPS
trips, and the new GPS Map and live-action strings ship in all five locales.

## 5.6.18 — 2026-11-21

### Changed
- **One source list for the app, the CLI and the tests.** `project.yml` used to
repeat `Models`, `Services`, `Utils` and `CLI` in three targets; a shared
`targetTemplates.shared` entry now lists the common sources once. The Sparkle
updater moved to `App/`, so the standalone `lanfi-cli` binary still links no
Sparkle framework and the test bundle no longer depends on it.
- **Core probe and target models live in `LanFiCore`.** `ToolTarget`,
`MTRHop`/`MTRReport` and the route-monitor models (samples, window statistics,
route-change detection, thresholds, cadence) are a SwiftPM library with a
public API instead of being compiled into the app target. Probe screens import
the package; the Wi-Fi model layer stays in the app until it has a
Foundation-only seam.

### Accessibility
- **The last hand-rolled charts now match every other chart.** MTR and the
route-monitor heatmap drew a literal grid colour and 8 pt axis labels; both use
`ChartStyle` and `AppPalette`, so they follow the colour-blind palette and the
shared axis typography. The Help window hides its decorative symbols from
VoiceOver and labels its search field.
- **Design-pass status corrected.** The gap analysis now records D1, D4 and D8 as
closed, keeps D7 open for the hands-on VoiceOver run and contrast audit, and
records the measured fact that macOS ignores `dynamicTypeSize` instead of
promising an in-app text-size switch that cannot work.

### Engineering
- **CI covers the supported systems, the UI and performance.** The test job runs
on macOS 15 and 26; GitHub no longer offers 13 or 14 runner images, so the
13.0 deployment target is compiled and tested by the remaining images.
`scripts/ui_smoke.sh` lays out every available tool screen and both menu-bar
surfaces headlessly (`--ui-smoke`) and then runs the bundle check; screenshot
capture stays an opt-in local aid because it needs a GUI session.
`Tests/PerformanceBudgetTests.swift` enforces budgets
for a 300-network analysis, the JSON export and the 180-sample route window;
those budgets run in the normal suite.

## 5.6.17 — 2026-11-21

### Added
- **Continuous route monitor.** The new Route Monitor tool keeps one
traceroute target running through the existing MTR engine and keeps the last
180 rounds, so route flaps and evening congestion have a history instead of
being remembered. A scrolling heatmap shows latency and missed replies per hop
over time, with configurable latency and loss thresholds, edge-triggered
notifications for threshold crossings, and a route-change event that requires
the new path to appear twice before it is announced, so one timed-out hop does
not raise an alert. There is exactly one monitor app-wide: it slows to every
30 s while the screen is closed and every 60 s in the background, and the
menu-bar "Route" metric draws the destination latency next to the existing
throughput, signal, quality and latency metrics. Nothing starts until the user
presses Start.

## 5.6.16 — 2026-11-21

### Added
- **Block rules can be paused and edited.** Each rule has a switch that stops it
  from matching sockets without deleting it, and a pencil opens the same editor
  pre-filled, so changing a rule's scope or value no longer means deleting it and
  typing it again.
- **Rules export and import as JSON.** A rules file moves a rule set to another
  Mac or saves it before an experiment; importing merges by rule identity, so a
  second import updates instead of duplicating.

### Fixed
- **Table headers are localized.** Column titles were plain strings drawn
  verbatim, so LAN Scanner and the device shelf showed Device, Hostname, Vendor,
  Ports, RTT, Availability, Warranty and Last seen in English inside a Russian
  interface. Headers now resolve as localizable keys, and the column titles that
  had no translation yet were added in all five languages.
- **Stretched survey plans no longer skew the coverage prediction.** A hand-drawn
  plan fills the pane, so a pixel is not the same number of metres on X and on Y;
  the predictor used the plan width for both axes and reported the wrong
  distance. Predictive coverage now takes separate horizontal and vertical
  scales.

## 5.6.15 — 2026-11-21

### Changed
- **The site survey header is one row.** Floor, 3D, Plan, Map and the network
  picker sit on one compact strip; import, blank plan, save, PDF, report and
  clearing points moved into a file menu, and structure actions plus the heatmap
  detail into an overflow menu. The plan tool chips stay in the inspector, where
  they already were. The screen used to spend two stacked toolbars of small
  controls before the plan started.
- **A hand-drawn plan fills the workspace.** Blank plans are a metre grid, not a
  photograph, so they no longer sit centred as a square with empty bands on both
  sides; an imported floor plan still keeps its own aspect ratio so rooms are
  not stretched.

## 5.6.14 — 2026-11-21

### Fixed
- **The Connections screen no longer jumps upward when it opens.** Its summary,
  watcher card and a table of up to 640 pt made a `VStack` taller than the
  window, and SwiftUI clipped the overflow at the top, which pushed the tool
  header and the Sockets/Traffic/Rules tabs out of sight. The screen scrolls
  now, so the header and the tabs stay where they belong.
- Tab labels in the shared strip no longer wrap to a second line and clip; the
  rule sheet's scope caption is no longer squeezed out of its row.

## 5.6.13 — 2026-11-21

### Added
- **Rules from what is actually running.** The new-rule sheet offers three
  sources: running processes, installed applications and the manual form. Each
  list is searchable, shows the PID and bundle identifier, and fills the rule in
  from the selection, so a rule no longer starts with typing an executable name
  by hand. Helpers and XPC services that own sockets but no bundle are matched
  by executable name.
- **Suggestions on the Rules tab.** Apps with established sockets that no rule
  covers yet appear as one-click chips ("Safari — 3 connections"), sorted by
  activity, and the list refreshes after a rule is added.

### Changed
- Rule matching stays process-level (LanFi ships no packet filter and no root
  helper); the picker only changes how a rule is authored.
- `Models/RuleTargets.swift` keeps the catalog logic free of AppKit so it is
  unit tested; five tests cover merging, process scoping, ordering and the
  suggestion list.

## 5.6.12 — 2026-11-21

### Fixed
- **The analyzer's interval menu opens on click again.** The countdown pill used
  a `TimelineView` inside its own label, so the button got a fresh anchor twice
  a second and the popover it presented could be torn down immediately. The
  countdown is now a value updated by a timer, the label keeps one identity, and
  its chevron is large enough to read as "this opens a list".
- **Icon menus no longer sit tight against their border.** The gear and the
  share menu framed the bare glyph; both now use a shared icon label with the
  same chrome and side padding as the text menus beside them.

### Changed
- **Scan mode is a chip row.** Active/Passive/Directed are three chips in the
  table filters' style instead of a native-looking popup, so the current mode is
  visible at a glance. The toolbar gave up its duplicate "N networks" caption
  (the filter strip already shows visible/total) and a narrower search field to
  make room, and "Passive"/"Directed" are now translated in all five locales.

## 5.6.11 — 2026-11-21

### Fixed
- **One header strip everywhere.** DNS Lookup/Propagation was a segmented picker
  inside the scrolling content, Whois & GeoIP and Visual Traceroute were two
  filled buttons, and Network Monitor's strip changed height depending on what
  sat on its right. All four now use the same `ToolkitHeaderBar` + `AppTabBar`
  strip as Connections, and the strip's row has a fixed height, so captions and
  buttons no longer stretch it. Selecting DNS propagation in the sidebar or from
  a `lanfi://` link now opens that tab instead of leaving Lookup showing.

## 5.6.10 — 2026-11-21

### Fixed
- **The MTR chart is no longer an empty plot.** A route with a single replying
  hop drew nothing: a path that only moves is never stroked, and the one 5 pt
  dot was invisible against the grid. The plot now draws a dashed guide across
  the route's latency, a ringed marker per replied hop and the current average
  as a label, so a nearby target shows a readable chart instead of a blank card.
- While a run is in progress and the first round has not finished, the screen
  shows "Measuring the route…" with a spinner instead of the "watch a route over
  time" empty state, which read as "nothing is happening".

## 5.6.9 — 2026-11-21

### Fixed
- **The device shelf's filter, search and export sit on one row.** The filter
  picker had been pushed onto its own line with a stray divider and a fixed
  320–460 pt width, so it read as a separate section above the search it
  narrows. Filter, search field and the export menu now share a single row: the
  picker keeps its intrinsic width, the search field flexes between 180 and
  320 pt, and a clear button appears inside it while a query is typed.
- The shelf's warranty filter and metric read "Warranty" in Russian; the label
  is translated in all five locales.

## 5.6.8 — 2026-11-21

### Fixed
- **Tables read as tables again.** Every `AppTable` now draws a hairline rule
  between columns in the header and in each row, gives each cell horizontal and
  vertical padding instead of gluing text to the column edge, and paints the
  header band so it separates from the data. Header type moved from `caption2`
  to a 12 pt semibold `Theme.Typography.tableHeader`, so a header is legible and
  the same size in every screen.
- **Columns fill the card.** Each column used to take its minimum width while a
  trailing `Spacer` swallowed the rest, which left the columns huddled at the
  left of a half-empty card. `Models/TableColumnLayout.swift` now distributes the
  leftover space in proportion to the column minimums, so the table ends exactly
  at the card edge.
- **Columns can be resized.** Every column boundary is a 7 pt grab strip with a
  resize cursor; dragging it sets that column's width, and the other columns
  give up space down to their minimums before the table starts scrolling. A
  plain click on the header still sorts, and a column cannot be dragged below
  its declared minimum.

### Added
- `Tests/TableColumnLayoutTests` covers the fill, proportional, minimum, borrow
  and scroll cases of the width rules.

## 5.6.7 — 2026-11-21

### Fixed
- **The site-survey plan is drawable again.** Clicks on the plan never arrived:
  the screen relied on `SpatialTapGesture`, which silently delivered nothing, so
  choosing a tool, moving the pointer and clicking added no sample, wall, room
  vertex or predictive AP. The plan now handles clicks through a `DragGesture`
  with a movement threshold, which reports the point in the sheet's own
  coordinates — the same space the grid, heat and markers are drawn in.
- The plan is a sheet with its own frame: grid, heat, sample dots, walls, rooms,
  AP markers and the empty-plan hint are all positioned inside that frame, so the
  hint is centred on the plan, the statistics card and legend sit inside its
  corners, and nothing spills over the window edge.
- The main window is fitted to the screen on launch (`Views/WindowLayout.swift`,
  `WindowFitter`). macOS restored a frame taller than the display, which put the
  bottom of the plan — and its legend — off the screen.
- A single sample no longer paints the whole floor as excellent: heat cell
  opacity fades linearly with the distance to the nearest measured sample, so
  the colour stays where it was measured and far corners stay honest.
- Clicking in record mode with no captured network used to do nothing at all; the
  plan now says to start a Wi-Fi scan first.

### Changed
- **One plan tool at a time (`Models/SurveyToolMode.swift`).** Four independent
  booleans (wall, room, walk, predictive) replaced by one mode, so two tools can
  no longer be on at once with the click order deciding which one runs. The
  inspector shows all six tools as chips, the toolbar shows the current one as a
  menu, and switching tools clears half-drawn geometry.
- Missing translations for the plan tools, the blank-plan sheet and the plan
  tool label in all five locales.

## 5.6.6 — 2026-11-20

### Added
- **Global shortcut for Connections (P3.1).** Settings → General can record one
  shortcut that opens Connections from any app. It needs ⌘, ⌃ or ⌥, refuses
  combinations macOS or this app already own by name, and reports when another
  app took the combination — putting the previous shortcut back instead of
  leaving none. Nothing is registered until the user records one.
- `Models/GlobalHotKey.swift`, `Services/GlobalHotKeyCenter.swift` and nine
  tests, including a round trip through the real Carbon registration API.

### Changed
- The app's notification names moved from `Views/WiFiWorkspace` to
  `Utils/WorkspaceNotificationNames.swift`, because `Services` posts them and
  the shared test target compiles `Services` without `Views`.

## 5.6.5 — 2026-11-20

### Changed
- **One set of surface values (D1).** Fifteen screens still named their own
  radius or translucent fill; they now read `DesignToken.Radius` and
  `DesignToken.Surface`. `Surface.controlFill` and `Surface.dangerFill` were
  added so the search-field chip and the failure block stop carrying their own
  numbers.

### Added
- `Tests/DesignTokenLintTests` fails when a file in `Views/` (other than
  `Theme.swift`) hard-codes a corner radius or a role-named translucent fill,
  and `CONTRIBUTING.md` now documents that rule.

## 5.6.4 — 2026-11-20

### Changed
- **Remote helpers run under supervision (P4.2).** The remote capture (`ssh`,
  `scp`, cleanup) and the remote sensor scan now go through
  `SupervisedCommand`, so a hung ssh has a hard limit and is stopped with
  SIGTERM then SIGKILL instead of leaving the screen waiting forever. Both
  output pipes are drained while the child runs.

### Fixed
- A short command that finished during the readiness window was reported as a
  failed launch, hiding its own status and message.
- Reading stderr to end-of-file before stdout deadlocked once the child filled
  the unread pipe; a large `system_profiler` answer could hang the scan.

## 5.6.3 — 2026-11-20

### Added
- **Why this answer (P4.3).** The DNS screen now explains the shape of an
  A/AAAA answer: a fake IP in 198.18.0.0/15, an answer made only of private
  addresses, a zero TTL, several networks behind one name, and whether the
  system resolver returns the same addresses. The system comparison is a second
  query in the background; if it fails the note is simply absent.
- `DNSAnswerExplanation` with nine rules-level tests over recorded answers.

## 5.6.2 — 2026-11-20

### Added
- **Country and network for DNS answers (P4.3).** An A/AAAA lookup now shows
  where the returned addresses live and which network announces them, using the
  GeoIP client the Whois screen already uses. The annotation arrives after the
  records, is deduplicated, capped at four lookups per answer, and a failed
  lookup leaves the cell empty rather than hiding the record.

## 5.6.1 — 2026-11-20

### Added
- **DNS over TLS (P4.3).** The resolver comparison now includes Cloudflare and
  Google over DoT (RFC 7858) next to the UDP and DoH rows, so a network that
  rewrites port 53 can be told apart from one that also blocks the encrypted
  transports. TLS runs on port 853 with SNI set to the resolver's name, and the
  answers are parsed by the same wire parser the UDP path uses.
- `DoTFraming` length-prefix helpers with partial-read and multi-frame tests, an
  opt-in live probe (`LANFI_LIVE_TESTS=1`) and `DoTResolver.custom` for
  `tls://host`, `host` and `host:port`.

### Fixed
- The DoT exchange could be deallocated before its TLS handshake finished,
  leaking the continuation and hanging the lookup indefinitely. The session is
  now held for the duration of the request and its state handler is released
  when the answer arrives.

## 5.6.0 — 2026-11-20

### Added
- **NAT Test (P4.4).** A new Network Tools screen sends STUN binding requests
  from a single UDP socket to two public servers, so the router's mapping can be
  compared: two probes to the first server prove the mapping is stable, the
  third destination shows whether the router reuses it. It reports the local and
  external endpoints, whether the source port survived, latency per probe, and a
  verdict — no NAT, cone NAT, symmetric NAT or no answer — with a copyable
  report.
- RFC 5389 binding request/response codec (XOR-MAPPED-ADDRESS and the legacy
  MAPPED-ADDRESS, IPv4 and IPv6) and a pure classification model, both covered
  by `Tests/NATProfileTests`.
- Filtering behaviour is reported as "not probed" rather than guessed: proving
  it needs a server that sends back to the mapped address, which public STUN
  servers do not do.

## 5.5.9 — 2026-11-20

### Fixed
- **Copy in the DNS tool copies what is on screen.** With the resolver
  comparison open, Copy writes that comparison — every resolver, its transport,
  answer and time, failed resolvers included, then the verdict — instead of the
  previous single-lookup answer. Copy and Clear stay enabled in compare mode.
- **Tables use the full width of their card again.** `AppTable` gives its
  content a width floor from its container, so rows no longer collapse to their
  intrinsic size; horizontal scrolling still appears when the columns need it.

### Changed
- **Every dashboard block is clickable.** The whole card reacts on hover and
  opens its tool on a click — connection, internet, VPN/Wi-Fi/traffic/automation
  tiles, throughput, uptime, bands, channels and link automation — instead of
  only the button or corner link inside it.

## 5.5.8 — 2026-11-20

### Changed
- **Every card is the same card.** `appCardSurface` now takes `tint:` (fill at
  12%, hairline at 30%, both from `Theme.Surface`) and `strokeWidth:`. The last
  bespoke recipes moved onto it — Protocols band/status cards (gradients
  removed), Interfaces, Insights panels, Visual Traceroute cards, survey chips
  and window edges, the survey map frame, multi-floor plans, the Help banner,
  the QR placeholder and both settings rule editors — so no panel draws its own
  fill, radius and border any more. The QR canvas stays white on purpose.
- **Live capture runs under `SupervisedProcess`.** The osascript helper counts
  as started only when tcpdump writes its pcap header (which happens after the
  admin prompt and after BPF opens the interface), the whole run is killed past
  `startDelay + duration + 20 s`, and a cancelled prompt is still reported as
  such. A prompt left open or a wedged tcpdump now ends in an error instead of
  a frozen window.

### Removed
- The supervisor's restart policy, health probe, retry-with-fresh-arguments and
  per-attempt launch counter. The callers are one-shot, so relaunching a
  capture behind the user's back would duplicate a privileged prompt rather
  than repair anything; start/readiness/run-limit/kill is all that is left and
  all that is tested.

## 5.5.7 — 2026-11-20

### Added
- **Keyboard navigation in the ⌘K palette.** ↑↓ move a highlighted row (with
  wrap-around), Return opens it, Esc closes; hovering moves the highlight so
  the mouse and keyboard agree, and clicking a row still opens it. The arrow
  keys are intercepted with a local event monitor because the search field
  would otherwise move the caret.
- **Localized palette keywords.** Settings keywords are now one localized
  string per page in all five locales, so «анонимная статистика» finds Privacy
  and «бенчмарк резолверов» finds Diagnostics instead of only English terms
  matching. The English list stays in code as the fallback.

### Fixed
- The Settings sidebar's group headers ("Application", "Analysis",
  "Integrations") stayed English in a translated app; they are now localized in
  all five locales.

### Changed
- **Settings navigation from the palette no longer depends on a string
  selector.** `SettingsRouter` carries the requested page and `SettingsView`
  consumes it, so the page is selected even if the window was already open;
  macOS 14+ opens the window through SwiftUI's own `openSettings` action, and
  the old selector remains only as the macOS 13 fallback.

## 5.5.6 — 2026-11-20

### Added
- **DNS resolver comparison (P4.3).** The DNS tool has a **Compare** button that
  asks system, Cloudflare and Google over plain UDP and Cloudflare and Google
  over DoH at the same time, then shows one table: resolver, transport, answer
  and time. A status pill says whether the answers agree; agreement ignores
  record order and TTL, but an empty answer next to a populated one counts as a
  disagreement, which is how a rewritten port 53 usually shows up. Resolvers
  that fail are listed with their error and counted, not hidden.
- DNS-over-HTTPS transport (`DoHDNSClient`) parsing the `application/dns-json`
  shape into the same records the UDP client returns, with the DoH status code
  surfaced as an error instead of an empty answer.

## 5.5.5 — 2026-11-20

### Added
- **Supervised helper process.** `Services/SupervisedProcess.swift` gives a
  long-lived child a readiness probe with a timeout (never "the process
  exists"), one retry with freshly built arguments, a rate-limited automatic
  restart that only runs while a health probe agrees, and an idempotent
  SIGTERM→SIGKILL shutdown serialised so two callers cannot start or kill two
  children. Writing its tests surfaced a real bug — a child that exited during
  startup was reported as running and its exit was dropped — which the launch
  path now detects. The capture and remote-sensor helpers still use their own
  spawning and will move onto it next.

## 5.5.4 — 2026-11-20

### Changed
- **One theme file.** `Views/Theme.swift` is the single definition of spacing,
  radii, strokes, layout geometry, semantic typography, surface and border
  colours, control metrics and the palette. `DesignToken` and `AppPalette` are
  now aliases of it, so the values exist once while every existing call site
  keeps working; a new screen has nowhere else to look.
- **Panels stop drawing their own card.** `ToolkitCard` is a facade over
  `AppCard`, both section-label types share one style modifier, and buttons,
  icon buttons and menu labels take their height, padding, icon size and
  chevron from the theme. The toolkit's separate fill/radius/stroke recipe —
  the one that made toolkit cards and workspace cards look like two apps — is
  deleted, and the Recommendation card in Insights uses the shared surface.

## 5.5.3 — 2026-11-20

### Added
- **⌘K command palette.** Every available tool, every settings page and every
  Wi-Fi workspace panel is indexed once in `CommandIndex` (title, category,
  keywords, destination), so a new screen becomes searchable without touching
  the palette. Ranking prefers an exact title over a prefix, a substring, a
  keyword, the subtitle and the category, and eight tests pin that order and
  the coverage. Settings pages are reachable by what they hold rather than
  only by their tab name — "anonymous statistics" opens Privacy, "resolver
  benchmark" opens Diagnostics. `SettingsSection` moved to Models so the index
  and the tests share the sidebar's list instead of copying it.

## 5.5.2 — 2026-11-20

### Changed
- **Connections and Process Traffic sort from their headers, and the last sort
  menu is gone.** `AppTable` gained hierarchical grouping: a group row marks a
  section, the sorter orders sections by their header value and sorts each
  section's children among themselves, so expanding a group and sorting a
  column no longer interleave unrelated rows. Action columns can opt out of
  sorting, and a row click still expands or collapses a group. Deleting
  `TableSortControl` means every SwiftUI table in LanFi now sorts the same way.

## 5.5.1 — 2026-11-20

### Changed
- **Offline Capture sorts from its headers.** The beacon table and the two
  tables inside its sheets (captured clients and management-frame counters)
  moved to `AppTable`. The three local sort enums, their comparators and the
  `TableSortControl` menus are gone, so each column's title, sort value and
  cell come from one declaration and the header affordance matches the rest of
  the app. Connections and Process Traffic stay on native `Table`: their
  hierarchical rows need a tree-capable table that keeps a group next to its
  children while a column sorts.

## 5.5.0 — 2026-11-19

### Fixed
- **The standalone CLI no longer links Sparkle.** `lanfi-cli` excluded
  `Services/UpdaterController.swift`, so `lanfi-cli help` (and the release
  smoke test) runs from its own binary instead of aborting on a missing
  `Sparkle.framework`.
- **The Device Shelf no longer crashes on launch.** `AppTable`'s generic
  context-menu initializer delegated to a designated initializer with the same
  `selection:rowMenu:` labels, so overload resolution picked the generic
  initializer again and every table with a row menu recursed until the stack
  overflowed. The designated initializer now uses distinct labels; the shelf
  (and any future screen with per-row menus) renders normally.

### Changed (tables, batch 2)
- **Eight more screens sort from their headers.** Speed Test history, Roaming
  transitions, DNS propagation, Device Shelf, Client Analytics (both tables),
  Controller access points, Remote Sensor scans, Live Client Discovery and the
  LAN Scanner device list lost their `TableSortControl` menus and local
  comparators. The LAN Scanner derives its columns from `LANSort`, so the header
  and the sort values stay one list; the shelf keeps favourite, selection and
  the per-row menu through `AppTable`'s selection and context-menu hooks.
- **The overview shows gateway, MAC and DNS on every link.** Those facts sat
  inside the Wi-Fi branch of the Connection card, so they disappeared when
  Ethernet carried traffic; they now sit below it, always visible, and are not
  repeated in the metric tiles.

### Changed (sources and tables)
- **project.yml no longer lists shared files by hand.** The application, the
  `lanfi-cli` tool and the test bundle all take `Models`, `Services`, `Utils`
  (and `CLI` where relevant) as folders, so a new shared file is picked up by
  all three after `xcodegen generate` and cannot desynchronise them. The
  `SharedToolchainSources` template and the ~90-line test source list are gone;
  both targets now also declare the Sparkle package they already imported.
- **Header sorting reached five more screens.** Port Scan (TCP and UDP), HTTP
  Traffic, iperf3 history, Uptime checks and the Network Monitor routing table
  moved to `AppTable`; their `TableSortControl` menus, local sort enums and
  comparator functions are gone. `AppTable` gained a row selection binding and a
  context-menu initializer, so HTTP Traffic keeps its inspector and row choice.

### Changed (overview and guards)
- **The overview is a dashboard, not a stack of equal boxes.** It leads with the
  link and the internet verdict side by side (signal, quality, channel and
  security next to latency, public IP and the check time), then four equal
  metric tiles (VPN, Wi-Fi, traffic today, automation), live throughput next to
  uptime, the band and channel picture, and a three-column quick-action grid
  whose buttons all fill their cells. Gateway, DNS verdict and MAC live under
  the connection instead of in a separate tile.
- **The overview no longer needs the app environment to exist.**
  `NetworkToolkitView` and `OverviewDashboardView` take the meter as an explicit
  parameter defaulting to the one shared `MenuBarMeterModel`, so previews, the
  snapshot harness and the smoke test cannot crash on a missing
  `@EnvironmentObject` and no second sampler is created.
- **GatewayGuard and VPNGuard share one polling layer.** `PollingGuard` owns the
  timer, its tolerance, the overlap guard and the `isSampling` /
  `lastCheckedAt` flags; `SecurityEvent.post` is the single event channel and
  `ShellOutput.run` the single off-main shell read. Each guard now only answers
  its own question in `performSample()`.

### Fixed
- **Opening Terminal no longer freezes the window.** The `osascript`
  hand-off runs off the main actor, so the first Automation permission prompt
  cannot block the UI; a refused or failed request now reports the message in
  Remote Sensors and in the LAN Scanner context menu.

### Added
- **Connectivity watchdog in the menu bar.** LanFi now checks whether the
  internet actually works, not just whether Wi-Fi is associated. An
  `NWPathMonitor` plus a timed probe (default
  `http://captive.apple.com/hotspot-detect.html`, configurable fallback) report
  **online**, **captive portal** or **offline**, the menu-bar icon changes when
  the WAN drops, and the latency metric uses the live sample instead of the last
  diagnostics run. One failed probe never flips a healthy connection, a captive
  portal is labelled as such rather than as offline, and transitions notify with
  per-direction toggles that honour the Wi-Fi Monitor quiet hours. Configure the
  interval (15 s–5 min), probe URLs and notifications in Settings → General, or
  ask Shortcuts for the current state.

### Added (listener watch)
- **Connections lists UDP listeners and watches the listener set.** The Sockets
  table gained an **Include UDP listeners** toggle, the transport in the Proto
  column and an **Exposure** column that labels every local endpoint as local
  (loopback), all interfaces or LAN-reachable. "Watch listeners" samples `lsof`
  every 30 s and posts one notification per new or closed listener; the first
  sample is a baseline, so turning it on does not announce every server that
  was already running. LAN-reachable is deliberately not called "public":
  LanFi cannot see your router's port forwarding.

### Added (SSH quick launch)
- **Open a saved sensor or an SSH-capable LAN device in Terminal.** The Remote
  Sensors sidebar and header offer "Open in Terminal" and "Copy SSH command",
  and a LAN Scanner device with port 22 open gets the same two actions in its
  context menu. The command is built from the sensor's host, user, port and key
  path and fully quoted for the shell; LanFi never reads the Keychain, never
  types a password and never creates a key.

### Added (service descriptions)
- **Plain-language service names.** Connections gained a Service column and the
  HTTP traffic screen a Service column plus an inspector row, so
  `gateway.icloud.com` reads "Apple push notifications" and
  `com.apple.WebKit.Networking` reads "Web content hosted by an app". The map
  ships offline (43 domain patterns, 18 process names, exact before suffix), an
  unknown name reads "Unknown service" with the raw host one copy away, and on
  macOS 26 the opt-in on-device model can label unknown hosts locally.

### Added (gateway and DNS integrity)
- **Gateway ARP and DNS-hijack detection.** Every two minutes LanFi re-reads the
  default gateway's hardware address from the ARP table and posts a critical
  "Gateway MAC changed" event if the IP stays the same but the MAC does not —
  the classic ARP-spoofing signature. Every ten minutes it compares the system
  resolver's answer for a canary host with Cloudflare's direct answer and raises
  a warning-level "DNS answer mismatch", explicitly labelled as a warning
  because CDNs vary by resolver. Both feed the Monitor log, quiet hours and the
  Security Watch screen, each with its own alert toggle; the guard is on by
  default and can be switched off in Settings → General.

### Added (VPN and leak indicators)
- **VPN state and leak indicators.** LanFi now detects an active tunnel from the
  local route table and up `utun`/`ipsec`/`ppp` interfaces, and shows two
  indicators on the Security Watch screen: a DNS leak when the resolver in use
  is not one the tunnel pushed, and an IPv6 leak when a global IPv6 default
  route leaves through a non-tunnel interface. An unexpected drop and a new leak
  raise "VPN dropped" / "Possible VPN leak" Monitor events, each with its own
  alert toggle. Everything is a local read — no provider API, no credentials —
  and both indicators are explicitly labelled as indicators, not proof.

### Added (privacy and settings)
- **Privacy settings and a written policy.** Settings → Privacy carries the
  policy, a list of what LanFi never collects, and an **Allow anonymous usage
  statistics** switch that is off by default; when enabled, future builds may
  send anonymised counters (app and macOS version, which tools were opened, run
  outcome) with no SSIDs, addresses, host names, domains, paths or free text.
  Current builds transmit nothing. The full text ships as `PRIVACY.md`.
- **Toolkit settings.** Settings → Toolkit sets the default analysis target
  shared by every probe screen and manages the five-entry recent list, instead
  of leaving the value wherever the last tool left it.

### Added (resolver benchmark)
- **Compare DNS resolvers without switching them.** The DNS screen has a
  Benchmark card that resolves three names three times through the system,
  Cloudflare, Google and Quad9 resolvers, then ranks them by median lookup time
  and shows the range and failed lookups. It only measures: LanFi still never
  changes your DNS setting on its own.

### Added (Ethernet/Wi-Fi automation)
- **Turn Wi-Fi off while Ethernet is connected.** Off by default: when a
  physical Ethernet link comes up, LanFi turns Wi-Fi off once and restores it
  once when the cable goes away, with a master pause, a notification per change
  and a Settings card showing the link, the Wi-Fi power state and the last
  action. It is edge-triggered, so a manual Wi-Fi change always wins.

### Added (overview dashboard)
- **The app opens on an overview, not on the Wi-Fi table.** A new default screen
  summarises what LanFi already watches: the connected network with signal and
  quality, internet reachability and latency, gateway and DNS integrity, VPN and
  leak state, today's traffic, networks per band with a stacked bar, the six
  busiest channels, a live throughput sparkline, the first uptime targets and
  quick actions into the analyzer, Ping, DNS, Speed Test, Connections and the LAN
  Scanner. It reuses the shared services — no second poller, no extra scan — and
  the Wi-Fi analyzer is now one tool among them.

### Changed
- **Whois and GeoIP are one screen.** Both answer questions about the same
  target, so they share a tab strip, one input (typed in either tab and mirrored
  to the other) and one sidebar row; a `lanfi://tool/geoip` deep link still
  opens the GeoIP tab.
- **MTR is the Continuous tab of Traceroute.** The map and hop table keep the
  Route tab, MTR moved next to them instead of a separate sidebar entry, and a
  deep link to MTR still lands on its tab. The now-unused classic
  `TracerouteToolView` was deleted.
- **One button, one header, one list row across the toolkit.** Every tool
  screen now draws its actions with `AppButton` (plus `AppIconButton` for
  icon-only controls) and its header strip with `ToolkitHeaderBar`, so DNS,
  Ping, GeoIP, iperf3, the LAN Scanner, Uptime, Roaming and the connections
  screens share one control height, radius, stroke and padding, including the
  export, refresh, "check now", inspector and expand/collapse actions. Menus,
  context menus and confirmation dialogs keep native buttons, because a custom
  button style does not render inside them.
- **The DMG opens a folder instead of an installer.** The disk image mounts a
  window with `LanFi.app` next to an Applications alias and two read-me pages,
  English and Russian, that explain dragging the app in and opening it despite
  Gatekeeper on an unsigned build (`Control`-click → Open, System Settings →
  Open Anyway, `xattr -dr com.apple.quarantine`).
- **Help no longer ships screenshots.** The topic pages use a symbol banner and
  the existing caption, so the manual cannot expose anyone's SSIDs, addresses
  or device names.

### Fixed
- **Whois events, Path Check ports, the TLS chain and DNS answers sort from the
  column header.** Those four tables moved from `Table` + a separate
  `TableSortControl` menu to `AppTable`, so the sort menu is gone and the header
  behaves like the rest of the app.
- **The refresh-interval menu stays open.** The countdown used to re-lay out its
  label twice a second while the native menu was tracking, which made the list
  jump and could dismiss it. The control is now a button with an explicit
  popover: the `TimelineView` stops while the list is open, the figure is whole
  seconds in a fixed-width monospaced slot, and a chevron plus a hover tint keep
  the element looking clickable.
- **Enabling Ethernet/Wi-Fi automation now asks for notification permission.**
  The feature's only output is a banner, so turning the switch on requests
  authorization once, and a refused prompt shows an inline warning with a
  shortcut to Notification settings instead of switching Wi-Fi silently.
- **Signal and quality bars no longer squeeze their label.** The bar width is
  computed from the measured text width (`SignalBarMetrics`, capped at 60% of
  the column, 12 pt minimum bar) instead of `intrinsicContentSize`, which
  returns -1 before layout and the pre-truncation width after it — the value
  stayed legible in a narrow inspector column and the bar grew back in a wide
  one. Covered by five unit tests.
- **The shared target history now records every run, not just Return.** Ping,
  Traceroute, MTR, DNS, Whois, GeoIP, Port Scan, TLS, Path Check and iperf3
  store the address they probed, so the Recent menu fills up no matter how the
  run was started; the field shows a labelled "Recent" control instead of a
  lone clock glyph.
- **MTR plots its hop chart again.** Average latency is a line and packet loss
  bars on one hop axis, drawn on a Canvas instead of the Swift Charts view that
  came out empty.
- **Site Survey accepts taps on the plan again** (samples, walls, rooms, access
  points, calibration) via `SpatialTapGesture`; the coverage heat grid is built
  once per change on a background task, with a "Computing coverage…" note while
  it runs.

### Changed
- The analyzer's countdown pill is now a working menu: it sets the scan
  interval (1, 3, 5, 10, 30, 60 s), opens the custom-interval sheet, and pauses
  or resumes auto-scan, instead of being a read-only label.
- `MonitorNotifier` is the single shared notification delegate; the connectivity
  watchdog posts through it instead of installing a second one.
- **Traceroute and Visual Traceroute are one screen.** The map view now carries
  the classic controls (probes, timeout, resolve names) plus a sortable hop
  table — address, hostname, latency, location — and the separate Traceroute
  entry is gone from the sidebar.
- **Window minimum raised to 1160 × 700** so the sidebar, table and inspector
  fit together, and **LAN Scanner now shows device names** learned from reverse
  DNS. On the Devices tab the All / In network / Favourites filter sits above
  the search field.

## 5.4.0 — 2026-11-18

### Changed
- **One analysis target across the whole toolkit.** The address you type in
  Ping, MTR, Traceroute, Visual Traceroute, Port Scan, TLS, DNS, GeoIP, Whois,
  Path Check or iperf3 is now shared by every tool, and each field remembers the
  last five submitted values in its drop-down. Type `example.com` once and open
  another tool to use it without retyping.
- **DNS Lookup and DNS Propagation are one tab.** The DNS screen gained a
  Lookup/Propagation switch; both sections share the analysis target and the
  resolver table, instead of living as two sidebar entries.
- **One traceroute engine.** Visual Traceroute no longer runs its own ICMP
  stream with a UDP retry; it uses the same `SystemTracerouteRunner().trace`
  call as the plain screen, which is the path that resolved a single host
  reliably. Both screens can copy the hop list, and the visual list includes
  the city/country for public hops.
- **Connections group by application.** Renderers and helpers of one app now
  share a row instead of appearing as separate applications, a click anywhere
  on a group row expands or collapses it, and every table row has a context
  menu (copy, block rule, terminate). The Rules tab is aligned to the top like
  the other two tabs.
- **LAN Scanner layout and device details.** The All/Online/Favourites filter
  moved to its own line so it no longer overlaps the search field; the device
  table gained a Hostname column, and right-clicking a device offers rename,
  copy name/IP/MAC/details, Wake on LAN and Forget.
- **Shared table sorting.** `Views/TableSorting.swift` adds `SortValue`,
  `SortColumn` and `TableSorter`, a single comparator and stable ordering used
  by the LAN Scanner and device shelf; the rest of the toolkit keeps using the
  same `TableSortControl` component.
- **`project.yml` stops repeating the shared sources.** The 67 model/service
  files that both the test bundle and the CLI compiled are declared once in a
  `SharedToolchainSources` target template.

- **The analyzer and the MCP toolkit are split into focused files.**
  `AnalyzerViewModel` keeps dependencies, published state and initialisation in
  a 279-line core file; scanning, filtering, workspace queries, sessions,
  export and persistence live in six extensions under `ViewModels/Analyzer/`
  (125–383 lines each). `MCPToolkit` keeps the catalogue and handler switch in
  73 lines, with definitions, argument helpers, scan analysis, probes, service
  tools and shared encoding in five extensions.
- **One registry for view routing and MCP specs.** `ToolDescriptor` now carries
  `screen: ToolScreen` and `mcpTools`, so the detail screen switches on a route
  instead of raw tool ids (Sockets and Traffic share `.connections`) and the
  MCP catalogue lives in `MCPToolRegistry` (`Models/MCPToolSpec.swift`) instead
  of the CLI handler. New tests check every tool has a route, every screen is
  reachable, sidebar entries do not collide, every listed MCP name exists, and
  every advertised spec is well formed.

### Added
- **Every preference is a typed setting.** `AppSettingsKey` in `LanFiCore` is
  now the single catalogue of the 73 persisted keys, so no call site spells a
  `LanFi.*` string any more. `AppSettings` gained typed sections for scanning,
  alerts, monitor, capture, survey, reports, MCP, automation, display,
  interface and layout, each migrated from its legacy key and mirrored back so
  `@AppStorage` readers stay live. Values an older screen still writes directly
  are re-read before every save, so changing the theme no longer rolls back a
  report or MCP setting; import stays authoritative.
- **Dependency seams and a Swift 6 core.** `LanFiCore` now compiles in the
  Swift 6 language mode with an injectable clock, settings storage,
  notification poster and file store, and `AppSettingsStore` gained
  `export(to:)`/`importSettings(from:)`. The app mirrors the pattern: the
  analyzer takes any `WiFiScanning`, the monitor takes a clock and any
  `MonitorNotifying`, on top of the existing `UserNotifying` seam.
- **Connections became a firewall console.** Sockets group by local endpoint
  or process, Traffic groups by app or process, both with disclosure rows, and
  every row can terminate its owning process (SIGTERM, own processes only) or
  create a local block rule by application, process, PID, port, remote host or
  user. Rules are persisted in `~/Library/Application Support/LanFi/` and mark
  matching sockets; LanFi installs no packet filter or root helper, and the
  screen says so. The tool now lives under Monitoring, not Network Tools, and
  gained a Rules tab.
- **Sortable columns everywhere.** Every toolkit table — DNS answers and
  propagation, port scan (TCP and UDP), path check, traceroute, MTR, ping,
  TLS chain, uptime checks, speed-test and iperf3 history, Whois events, HTTP
  requests, roaming transitions, routing table, client analytics, live client
  discovery, remote sensors, controller access points, and offline capture
  beacons/clients/security — now exposes all its columns through the sort
  control. The comparison grid and Offline Capture's management table sort from
  clickable headers.
- **Seeded screenshot harness.** `scripts/visual-check.sh` now launches the
  Debug snapshot harness with `--demo`, which seeds deterministic Wi-Fi,
  survey and uptime fixtures (`Utils/DemoData.swift`, Debug-only, never
  written to disk) and blocks live scans, so screenshots no longer depend on
  Location access or the reviewer's network. It also captures the README/site
  gallery at a fixed 1180×760 pt window and exports `docs/images/*.webp` plus
  `site/assets/*.webp` with cwebp (ffmpeg fallback).
- **Task-oriented Help.** The Help window now answers six "what do you want to
  do" questions — first scan, inspect connections, diagnose a slow link,
  measure coverage, find the app using bandwidth, and set up/automate — instead
  of listing product areas. Each topic opens with one bundled screenshot of the
  screen it uses (`Resources/help-*.png`, captured in English from the snapshot
  harness) and task steps; search matches titles, steps and screenshot captions
  in both English and Russian.
- **Chart explainer.** The All Bands chart has a "What is this?" popover that
  decodes bar width, height, overlap shading, the recommended-channel marker and
  click-to-select, using the same swatches as the legend.
- **Passive and directed scanning (P0.2).** A scan-mode picker adds monitor-mode
  passive listening and per-channel directed listening beside the normal active
  scan. The plan is 6 GHz aware: PSC channels come first, Reduced Neighbor
  Report channels are promoted ahead of a blind sweep, non-PSC 6 GHz channels
  that active scans skip are included, and 6 GHz entries are labelled LPI/SP
  while 5 GHz DFS entries are marked. The sheet shows dwell per channel, total
  sweep time, live progress and an explanation when Apple N1 hardware cannot
  switch channels reliably. Passive rows merge into the same table, history and
  analysis as active scans.
- **All-band RF overview.** A new bottom-panel tab draws every nearby access
  point as a frequency span on 2.4, 5 and 6 GHz side by side, shades the
  regions where two or more networks collide and marks the recommended channel
  for each band; clicking a span selects the network. Fresh installs open on it,
  existing layouts keep their stored tab.
- **Design tokens.** Shared spacing, radius, stroke and semantic colour tokens
  plus `AppCard`, `SectionLabel`, `StatusPill`, `StatTile` and `BandChip`. The
  RF overview is the first screen built on them.
- **Menu-bar live meter.** The menu-bar item can show a Canvas sparkline of the
  last 60 throughput samples, a live number (throughput, signal, quality or
  latency) or the icon alone, in bit/s or byte/s. The popover adds a throughput
  block, a connected-link block with band, channel and width, a latency strip
  from diagnostics, an on-demand public IP with country, and the existing
  alerts and uptime rows. Counters come from `getifaddrs` for the primary and
  Wi-Fi interfaces and the sampler slows to one tick every 30 s in the
  background.
- **Table presentation.** Compact/standard/roomy density now drives the AppKit
  row height and cell font; signal and quality cells paint a colour bar in its
  own gutter beside the number (never underneath it), and the header marks the
  active grouping. Band and security stay text-only.
- **Column-driven sort menu.** The sort menu is generated from the visible table
  columns in column order and skips identity columns (network name, BSSID, AP
  name, annotations), so new and renamed columns appear without a second list.
- **Single sort indicator.** The header no longer appends its own arrow; only
  AppKit's sort indicator is shown.

- **Signal history shows noise.** The history chart has a Signal / Noise /
  Both switch; noise is dashed so it never competes with the signal trace and is
  hidden in percent mode, where it has no meaning.
- **First run and empty states.** A fresh install opens on one screen explaining
  what LanFi shows, why macOS needs Location Services and that nothing leaves
  the Mac. The workspace now names its state instead of showing an empty table:
  no scan, no networks, no permission, no Wi-Fi hardware, failed scan, stale
  data or over-filtering, each with the action that fixes it.
- **Why a network is hard to see.** The inspector explains 6 GHz PSC and
  non-PSC channels, DFS sharing and hidden SSIDs, and lists the other radios of
  the same access point when LanFi infers them.
- **Chart style tokens.** `ChartStyle` now defines the axis, grid, cursor and
  tooltip look used by the history and occupancy charts.
- **Roaming Test.** A new Wi-Fi tool shows the connected BSSID's 802.11k/v/r
  support, the BSSID transitions and failed roams from the Wi-Fi Monitor, and
  sticky-client and band-steering verdicts. A walk test starts a fresh window.
- **Known Networks and Wi-Fi QR.** The toolkit lists the network names saved in
  System Settings (names only — never passwords), shows which are in range, and
  turns a user-typed password into a guest QR code.
- **Shortcuts and App Intents.** Scan summary, connected network and speed test
  are available to Shortcuts, with suggested phrases.
- **Link inspector block.** The inspector starts with the live connected link:
  transmit rate with min/avg/max over 60 samples, channel and width, noise, PHY
  and the beacon's NSS capability (labelled as capability, since CoreWLAN does
  not expose live MCS/NSS).
- **Combined report.** `Data → Export Combined Report…` writes one HTML file
  with the scan and quality, survey summary, security findings, diagnostics,
  recent speed tests and monitor events.
- **6 GHz power mode.** The HE Operation element's 6 GHz Operation Information
  is decoded, so a 6 GHz network now shows whether its AP runs Low Power Indoor,
  Standard Power or Very Low Power (regulatory info is domain-dependent; the
  labels follow the US/FCC meaning).
- **Security Watch.** A new Wi-Fi tool flags a possible evil twin (one BSSID of
  an SSID open/WEP while another uses WPA2 or better, unless the radios are
  proven co-located), security downgrades to legacy WPA, randomized BSSIDs next
  to registered hardware, and deauth bursts observed by a packet capture in the
  last 15 minutes. Read-only heuristics with an "Open Capture" action; macOS
  offers apps no passive deauth feed.
- **Reduced Neighbor Report.** Element 201 is decoded into neighbour operating
  class, channel, BSSID, short SSID, BSS parameters, 20 MHz PSD and MLD
  parameters, listed in the raw IE view.
- **One toolbar treatment.** `ToolbarIconButton` and `appToolbarChrome` give the
  Wi-Fi workspace and the toolkit header the same control height, radius,
  stroke and icon+label rule; refresh/pause, settings, export, inspector,
  diagnostics, location and Help use them.
- **Scanning interface label.** The workspace toolbar shows
  "Scanning with <interface>" beside the scan controls, resolving the
  Settings → Wi-Fi choice or the system default to match the scanner.
- **Sparkline geometry.** The menu-bar sparkline is drawn from the pure
  `SparklineGeometry` and shared `ChartStyle` sparkline tokens and covered by
  geometry tests.
- **Per-network speed-test history.** Each speed test records the connected
  SSID/BSSID and the History tab groups tests by network with a picker, latest
  down/up, latency delta, averages and bufferbloat grade. Older history entries
  without a network still load and appear as "Not recorded".

### Changed
- **Menu-bar label legibility.** The `MenuBarExtra` label renders monochrome as
  a template image and VoiceOver reads one combined label instead of separate
  glyphs.
- **Icon audit.** Icon-only controls in the chart toolbars, filter bar,
  spectrum/history zoom, device shelf, remote sensors, uptime, controllers and
  notification banner now carry tooltips and accessibility labels, and the
  toolkit status tones follow the semantic palette.
- **One chart language.** The Canvas spectrum uses the shared chart tokens for
  its grid, labels, hover cursor and readouts, and the Uptime and Ping latency
  charts share the same axes as the history charts.
- **Pinned Link block.** The inspector keeps the live Link block above the
  scrolling detail sections and adds cipher and BSSID to it.
- **Menu-bar Open.** "Open LanFi" now lands on the all-band RF overview.

### Added
- **802.11 IE decoder depth.** Extended BSS Load (193) reports MU-MIMO station
  count, stream underutilization and secondary 20/40/80 MHz utilization;
  Multiple BSSID (71) lists non-transmitted profiles and their BSSID indices.
- **Distribution guide.** `DISTRIBUTION.md` documents why ad-hoc updates can
  reset Location Services and how to recover, plus the signing/notary checklist.
- **Colour-blind-friendly palette (D7).** Settings → Appearance switches
  status, quality and band colours to the Okabe–Ito blue/amber/magenta set,
  with a live swatch preview.
- **MCP actions for the new tools (P1.6).** `lanfi_client_analytics`,
  `lanfi_survey_plan` and `lanfi_open_connections` join the CLI catalogue, with
  schema/definition and handler tests; the CLI target now compiles the shared
  analytics, survey and connection models.
- **Accessibility labels (D7, partial).** Shared status pills, metrics and tab
  bar expose combined labels; Survey's icon-only controls and the GPX map have
  explicit VoiceOver labels and values.
- **Open Connections (P1.8).** Read-only `lsof -nP -iTCP` inventory: process,
  PID, user, protocol, local/remote endpoint and state, optional listening
  sockets, filtering and copy. No shell, no privileges, no telemetry.
- **Client Analytics (P1.3).** Per-AP advertised client load, channel
  utilization, optional monitor-captured clients (MAC/vendor/frames/RSSI/probes)
  and plain-language insights. New Wi-Fi toolkit tool with tests.
- **GPS survey map (P1.9).** Import/export GPX walks, optional per-sample
  latitude/longitude, a MapKit sheet with track and sample markers, and tagging
  the newest sample with the current (Wi-Fi-derived) location.
- **Survey Planning 2.0 + Active Survey (P1.4).** Free-space AP layout planning
  with a coverage estimate and one-click placement, plus a gap grid, next-target
  hint and completion percentage for the walk-through.
- **Launch at login and updates.** General settings gained `SMAppService` login
  item control, Sparkle auto-check toggle, last-check time, release notes and
  Homebrew helpers.
- **Design system.** Shared `appSheet`, `AppSheetHeader`, `AppColumnWidth` and
  `appTableSurface` replace per-screen sheet sizes, table surfaces and column
  widths; settings now use reusable cards and spacing tokens.

### Changed
- **Settings sidebar.** Settings moved from eleven tabs to a grouped sidebar;
  the last section is remembered.
- **Live row density.** The row-density setting now drives one shared table
  style across the toolkit and Settings through a live `@AppStorage` modifier;
  no relaunch is needed.
- **One tab strip.** The Wi-Fi workspace's bottom tabs now use the reusable
  `AppTabBar`, so tab type, spacing and selection styling have a single source.
- **Known Networks detail.** Saved networks are selectable rows with a detail
  pane (live radio details or a "not in range" explanation); the guest QR sheet
  was rebuilt so the code, fields and payload fit without clipping.
- **Blank survey plans.** Site Survey can now create an image-less plan from
  real metre dimensions and draw on a labelled grid, instead of requiring an
  imported floor-plan image.
- **GPX route drawing.** The survey map now renders imported/bundled GPX walks
  as a real MapKit polyline with coloured RSSI markers, a bundled demo walk and
  current-location tagging.
- **Column-aware bars.** Signal and quality bars scale with their column width
  and the number sits directly beside the bar, closing the gap in wide columns.
- **Unified tabs.** LAN Scanner and survey planning now use the same `AppTabBar`
  as the Wi-Fi workspace; the old segmented and private tab styles are gone.

- **Relative seen times.** First Seen and Last Seen read "5 minutes ago" under
  a day and fall back to an absolute date-time after that.
- **SSID overhead in the inspector.** Beacon airtime as a share of airtime is
  now visible in the inspector's technical specs, not only as a column.
- **Column header tooltips.** Every column explains its domain terms in plain
  language (BSS Load, PMF, puncturing, wide channels).

### Changed
- **Roadmap.** The November gap analysis now includes a design and presentation
  track (tokens and shared components, all-band RF overview, table density,
  menu-bar meter) and new items taken from a review of NetWorker Pro,
  AirRadar 8, PeakHour 6 and an Unstore buyer's guide, recorded in
  `docs/REFERENCE_APPS_REVIEW_2026-11.md`.

## 5.3.0 — 2026-11-15

### Added
- **Wi-Fi Monitor.** The Wi-Fi workspace now keeps a rolling monitor for the
  connected link and all visible access points: 1 h / 24 h / 7 d / 30 d
  retention, RSSI timeline, min/avg/max/p95, peer aggregates, CSV export and a
  before/after comparison for 1 h / 6 h / 24 h.
- **Monitor events and alerts.** Connect, disconnect, roaming, channel change,
  security downgrade, PMF loss, WPS enabled and weak-signal crossings are
  recorded. Optional macOS notifications support per-kind toggles, quiet hours
  (including overnight), a cooldown and foreground banners.
- **Access point grouping.** Scans can be grouped by advertised AP name so the
  2.4/5/6 GHz radios of one AP collapse into a single group; unnamed radios stay
  separate BSSID groups.
- **History statistics.** Signal and utilization inspectors show min/avg/max/p95
  for the rolling window.
- **Typed settings export/import.** General, display and toolbar preferences
  are stored as a typed `AppSettings` model and can be exported or imported as
  JSON. Legacy `LanFi.*` keys are written through for compatibility.

### Changed
- **Faster scans.** Custom OUI overrides are cached, the analyzer indexes
  networks by band and id instead of rescanning the full list, and rolling
  history is published once per scan instead of once per network.
- **Toolkit structure.** `ToolkitViewModel` is split into 15 focused tool-model
  files; tool metadata now lives in one `ToolRegistry` table.
- **Build structure.** The first local SwiftPM module, `LanFiCore`, now owns the
  typed settings store and runs its own `swift test` suite. CI runs the core
  tests and `swift-format` is blocking.

### Fixed
- Monitor alerts are presented while LanFi is frontmost.
- Older `monitor.json` files without peer or PMF/WPS fields decode instead of
  discarding history.

## 5.2.0 — 2026-11-14

### Added
- **Asset register in the Device Shelf.** Each device now carries a serial
  number, location, purchase date and warranty end, editable in the inspector.
  The shelf derives the warranty state from the single date, flags devices that
  expire within 30 days (or already have), and adds a Warranty filter, metric
  and table column. CSV, JSON and `lanfi_devices` exports include the fields.
- **Printed device labels.** Every device gets an opaque `LF-…` asset tag on
  first sight; a QR label sheet (PDF) and single PNG codes encode
  `lanfi://device/<tag>` instead of a MAC address, and opening such a link
  selects that device on the shelf.
- **Wake-on-LAN.** The shelf sends a standard magic packet to any device with a
  known MAC.
- **HTTP Traffic analysis.** A new Network Tools screen reads a HAR archive
  exported by browser DevTools, Proxyman, Charles or Rockxy and reports the
  slowest requests, failures, p95 latency, transferred and uncompressed bytes
  per host, cache hits and the dominant timing phase. LanFi analyzes the
  recording only — it does not proxy, intercept or decrypt traffic.
- **Shareable HTTP reports.** Copy any request as a cURL command, export CSV or
  a Markdown report; `lanfi-cli har` and the `lanfi_har` MCP tool expose the
  same analysis to scripts and agents.
- **Credential redaction.** Authorization, cookie and token values are masked
  in exports, the inspector and copied cURL commands, and JSON bodies lose
  password/token fields, while the loaded capture stays untouched.
- **Capture security audit.** Offline packet analysis now decodes EAPOL-Key
  frames and reports, per BSSID, whether a 4-way handshake or a PMKID is in
  the capture and whether the network is still offline-crackable. Findings use
  the same graded severity as the live security audit, appear in the beacon
  table, a dedicated Security sheet, JSON/CSV exports and `lanfi_capture`.
- **Management-frame counters.** Deauthentication and disassociation frames are
  counted per BSSID with their 802.11 reason codes; a burst within five seconds
  is flagged as a possible management-frame flood. Beacon floods with many
  randomized BSSIDs on one SSID are reported too.
- **Richer capture clients.** The client list shows OUI vendor, best RSSI,
  last-seen time, management/data frame mix, EAPOL activity and the SSIDs each
  client probed for, can be filtered to the selected network, and matches MACs
  against the Device Shelf.
- **Channel plans for capture profiles.** Profiles store a channel list, and the
  live capture form fills it from 2.4/5/6 GHz band buttons or a comma-separated
  list; one channel pins the interface.

## 5.1.0 — 2026-11-13

### Added
- **Faster LAN discovery.** The scanner now overlaps ARP nudging, an ICMP
  sweep, TCP probes, Bonjour, SSDP/UPnP and reverse DNS, with shorter
  timeouts and higher concurrency. Devices report advertised names, models,
  services and guessed roles instead of bare addresses.
- **Device Shelf enrichment.** The shelf inspector shows advertised services,
  type, vendor, hostname, model, latency trend, risk findings and history;
  exported and copied rows include the new fields.
- **Streaming port scans.** Results appear as each port answers through a
  sliding concurrency window, so one hung port no longer blocks the rest.
- **In-app installs.** iperf3 and blueutil install from a single button via
  Homebrew, with live output and a copyable fallback command.
- **Uptime defaults.** A fresh Uptime Monitor starts with Cloudflare DNS,
  Google and GitHub HTTP checks every five minutes.
- Site Survey gains a floor-project picker with the unsaved project, point
  undo/removal, wall/room/AP tools, onboarding cards and a coverage inspector.
- Survey PDF exports respect the selected network filter and wall/room
  attenuation.

### Changed
- GeoIP loads this Mac's public address as soon as the tool opens.
- Traceroute, DNS, DNS propagation, port scan, UDP scan and uptime tables keep
  a useful minimum height instead of collapsing on launch.
- Site Survey coverage interpolation no longer discards sparse samples.
- DNS propagation rows join multiple records on one line so long answers are
  no longer clipped.

### Fixed
- The new Toolkit screens, Device Shelf, risk findings, Site Survey and
  installer UI are fully localized in Russian, English, German, French and
  Simplified Chinese.
- Boolean metrics such as DNS consistency and traceroute reachability honor
  the active locale.

## 5.0.3 — 2026-11-12

### Fixed
- **Visual Traceroute now traces.** macOS `traceroute` sends UDP probes by
  default, and many routers and VPNs silently drop them, so every hop came
  back as `*` and the map had nothing to show. The runner now probes with
  ICMP first and retries with UDP when no hop answers; Traceroute and MTR use
  the same fallback.
- Visual Traceroute no longer waits for the whole trace before showing
  anything. Hops stream in as `traceroute` prints them, so the hop list,
  progress card and map fill in live.

### Added
- The Visual Traceroute map is always visible: the local egress point and the
  target are geolocated when the trace starts, and the route is drawn hop by
  hop with RTT-coloured segments, numbered hop pins, a highlight on the hop in
  flight and an RTT legend.

## 5.0.2 — 2026-11-12

### Fixed
- **Local Network gating.** LanFi now requests macOS Local Network access
  in-process before scanning; reading the ARP table through the `arp`
  subprocess never triggered the permission prompt, so the app stayed
  unauthorized. The scanner reports when the ARP table is unavailable and
  shows an actionable gate (Open Settings, Request access, Rescan) instead of
  a passive note, and the shelf no longer ingests identity-free fallback rows.

### Docs
- `docs/mcp.md` documents the Device Shelf tool in full: storage location,
  every argument, the row schema and a runnable example.

### Tooling
- Removed a stale local `post-commit` hook that pointed at a deleted
  `scripts/autopush.sh` outside the repository.

## 5.0.1 — 2026-11-12

### Added
- MCP `lanfi_devices`: read the Device Shelf with optional `online`,
  `favourite`, `risky`, `search` and `limit` filters, including risk findings
  and scores per device.

### Changed
- Removed the duplicate "Wi-Fi Networks" sidebar item — it opened the same
  screen as the Wi-Fi Analyzer. Old selections migrate automatically.
- The Device Shelf Risks filter and counter now only consider medium-and-above
  findings, so ordinary HTTP admin pages and UPnP no longer mark every device
  as risky.
- Alias edits are debounced before the shelf is written to disk.

### Fixed
- An empty sweep (denied Local Network access, interface down) no longer marks
  the whole shelf offline or counts against availability.
- Devices with no identity signal at all (no MAC, hostname, vendor, ports or
  gateway role) are no longer added to the shelf from a bare ICMP sweep.
- The Devices tab no longer floats in the middle of an empty window.

## 5.0.0 — 2026-11-12

### Added
- **Device Shelf** in the LAN Scanner: a persistent device inventory that
  survives rescans. Every device keeps a name (alias), a guessed type, vendor,
  MAC, open ports, availability over all scans, latency trend, security
  findings with a risk score, an event history (joined / back online / left /
  ports changed) and CSV/JSON export.
- Refresh countdown in the Wi-Fi analyzer toolbar next to Refresh/Pause, so the
  next automatic scan is always visible.
- MCP `lanfi_spectrum` for hardware spectrum CSV traces (span, noise floor,
  peak, per-band maxima, share of the trace above −70/−60/−50 dBm).
- `--bottom-tab` debug flag for toolkit snapshots.

### Changed
- The Network Toolkit is the app's main window; the Wi-Fi analyzer lives inside
  it, the separate toolkit window is gone.
- Wi-Fi filters moved from the collapsible sidebar into a taller top filter bar
  with wider band chips and a prominent Filters button; active filters tint
  their control instead of relying on a status line.
- The bottom status strip in the network list was removed; the network count
  stays in the toolbar and filter bar.
- Toolkit sidebar width, inspector width and bottom panel height persist across
  launches.
- Hardware Spectrum, Analyze Capture and Remote Sensors open as full-size
  sheets from the analyzer's Wi-Fi Tools menu; Capture/Spectrum/History stay in
  the bottom tabs without duplicate toolbar entries.
- Live capture scrolls its form and keeps Start Capture pinned in the short
  bottom panel.
- MCP grew to 25 tools and its protocol core is unit tested.

### Fixed
- iperf3 deadlock while reading pipes.
- DNS mail lookup stuck in a running state after cancellation.
- Cancelled port scans overwriting newer results.
- Stale LAN Scanner service banners after a rescan.
- Network Monitor route cache never refreshing.

## 4.13.0 — 2026-11-11

### Added
- Network Toolkit sidebar search and a persisted Recent list.
- DNS Propagation across six public resolvers, with expected-value matching.
- Whois reports over RDAP for domains and IPs, without shelling out to `whois`.
- GeoIP lookup with hostname resolution, country flag, ASN/ISP and Maps link.
- Visual Traceroute with a MapKit route, public-hop GeoIP and per-hop RTT.
- Ping continuous mode and TCP port presets.
- Traceroute probe count, per-probe timeout and optional name resolution.
- MTR latency-by-hop chart, standard deviation and continuous mode.
- DNS Lookup tabs: Records, Mail (MX/SPF/DMARC/DKIM) and a copyable posture report.
- Speed Test Result/History tabs; Internet Check Quick/Full with a speed pass.
- Subnet Calculator accepts IP + netmask and has a “This Mac” network shortcut.
- Path Check probes up to 32 ports per run, with presets and per-port results.
- Port Scan detects HTTP/SSH/FTP/SMTP service versions and optional UDP probes.
- iperf3 stores up to 12 servers and a persisted 50-entry measurement history.
- Network Monitor has Overview/Routes tabs; Routes parses the IPv4 `netstat` table.
- LAN Scanner detects service versions for a selected device.
- Uptime Monitor targets for HTTP, TCP, TLS, DNS and mail posture (MX/SPF/DMARC).
- New screens localized across all five shipped languages.

### Changed
- The Network Toolkit button sits next to the main search field with a prominent
  bordered style; duplicate toolbar entries were removed.
- Site Survey / heatmap is a separate toolkit sidebar item again, embedded in
  the detail pane. Its toolbar is split into two compact rows, with icon-only
  secondary actions and tooltips.
- Removed the duplicate Site Survey sheet from the Wi-Fi Analyzer workspace.
- Consistent tool header (icon, name, section), transparent-proxy warning in
  Port Scan, and iperf3 control/error layout fixes.

### Fixed
- Survey controls no longer clip in the toolkit; Russian labels fit the new
  two-row toolbar.
- Localized Internet Check titles/summaries, LAN Scanner status, Wi-Fi redirect
  copy and diagnostic warnings.

## 4.12.1 — 2026-11-11

### Changed
- The Tools menu and its dropdown are gone. The main toolbar opens the Network
  Toolkit directly, and the toolkit command lives under Layout (⇧⌘T).
- Site Survey, Hardware Spectrum, Live Capture, offline capture analysis,
  Remote Sensors and the specialised system tools now live inside the toolkit
  as sheets or embedded screens; their separate Tool/Survey/Spectrum windows
  and the old toolbar submenu were removed.
- Advanced Tools joins Network Tools and embeds the previous ToolConsole
  instead of opening a Tool window. LinkLiar and Wireshark are links there.
- The duplicate live-capture toolbar button was removed; Capture is a single
  control.

### Fixed
- Site Survey sheets now request enough space and the heatmap takes the
  remaining height instead of being clipped by the window.

## 4.12.0 — 2026-11-11

### Added
- Network Toolkit window (Tools → Network Toolkit…, ⇧⌘T): grouped sidebar
  with Internet Check, Ping, Traceroute, Speed Test, DNS Lookup, SSL
  Certificate, Port Scan, Path Check, Subnet Calculator and Network Monitor.
- Native probe layer behind the toolkit: unprivileged ICMP and TCP ping,
  a UDP DNS client with A/AAAA/MX/TXT/NS/SOA/CNAME/SRV/CAA records, a
  bounded-concurrency TCP port scanner, TLS chain inspection, and a
  traceroute runner/parser. 49 new headless tests.
- Internet Check now returns a plain-language verdict — Wi-Fi, router,
  provider, DNS or web — with a path diagram and supporting checks.
- Speed Test shows a bufferbloat grade derived from Apple's responsiveness.
- Deep link `lanfi://toolkit/<tool>` for opening a named tool.
- MTR: repeated traceroute with per-hop loss, last/avg/best/worst and jitter.
- Speed Test: persisted 50-run history and an hourly, 6-hour or daily schedule.
- Uptime Monitor: HTTP/HTTPS and TCP targets, seven-day history, outage
  counts, UserNotifications on down/recovery and status in the existing menu
  bar. No second menu-bar item.
- LAN Scanner: ARP when macOS exposes it, plus an ICMP/TCP fallback, Bonjour
  host names, OUI vendors, open ports and Network Guard for new devices.
- iperf3 client: upload/download/bidirectional runs against your own server,
  parsed from iperf3 JSON with an install hint when the binary is missing.
- Sidebar: Wi-Fi is the top section and Wi-Fi Analyzer is selected by default;
  its workspace hosts Site Survey, Hardware Spectrum, Live Capture, offline
  capture analysis and Remote Sensors. Monitoring follows, then Diagnostics,
  DNS & Domains and Network Tools.
- Network Monitor is now the toolkit's embedded Interfaces view; Interfaces and
  Diagnostics were removed from the main window's bottom tabs. The Tools menu
  keeps a single Network Toolkit entry, and Diagnostics shortcuts open the
  toolkit.
- Toolkit static strings are localised in English, Russian, German, French and
  Simplified Chinese (697 keys per language, no duplicates).
- 20 new headless tests (244 total).

## 4.11.1 — 2026-10-31

### Fixed
- Removed the duplicate band quick-filter chips from the toolbar: the
  sidebar filter panel already carries the same 2.4/5/6/Wi-Fi 7/Other
  chips, so the toolbar copies were redundant (and the toolbar "Band
  chips" preference is gone with them).

## 4.11.0 — 2026-10-31

### Added
- Hardware spectrum window (Tools → Hardware Spectrum, ⇧⌘Y): live RF
  sweeps from an RF Explorer analyzer over its USB-serial port (official
  UART protocol: `#C2-F:` config, `$S/$s/$z` sweep packets), with
  max-hold, peak marker, Wi-Fi channel guides and CSV export.
- Wi-Spy device detection over USB (I/O Registry): the app reports the
  connected MetaGeek model; Chanalyzer CSV traces import into the
  hardware spectrum view.
- Spectrum CSV import: Chanalyzer exports and any frequency/dBm table.
- Toolbar: band quick-filter chips (2.4/5/6 GHz — the toolbar toggle in
  settings was wired but never rendered), pause/resume auto-scan button,
  and a Hardware Spectrum shortcut.
- Survey heatmap: continuous red→green palette replaces the four hard
  bins, and the interpolated grid is memoised — hover and layout redraws
  no longer re-run IDW interpolation over every cell.

## 4.10.0 — 2026-10-30

### Added
- Wi-Fi 7 preamble puncturing: the EHT Operation element now decodes the
  Disabled Subchannel Bitmap and reports which 20 MHz subchannels are
  punctured (new "Puncturing" column, inspector detail and analyzer fact).
- `lanfi-cli pcap --json` now includes `mloGroups` with per-link BSSID,
  channel and RSSI, and prints MLO group lines in text mode.
- Opt-in automatic OUI vendor database update: when enabled in Vendor
  settings, the app refreshes the vendor list weekly in the background
  (default off; the app's first and only network request).
- German, French and Simplified Chinese localizations (application is now
  available in 5 languages, matching WiFi Explorer Pro).
- Accessibility labels on the remaining icon-only buttons (delete filter,
  remove condition, delete sensor, delete coloring rule, delete expression
  column, delete controller account) and the decorative Wi-Fi indicator is
  hidden from VoiceOver.

## 4.9.0 — 2026-10-30

### Added
- Complete MLO link sets in offline capture analysis: beacons sharing one AP
  MLD are merged into MLO groups with per-link BSSID, channel, RSSI and a
  captured/not-captured flag (new MLO… sheet and `mloGroups` in JSON export).

### Fixed
- Removed 33 duplicate keys from the Russian localization; duplicate `.strings`
  keys have undefined lookup behavior and could show the wrong translation.
- Disambiguated colliding Russian translations: open-network count
  ("Open networks"), interface count ("Interfaces Up") and the remote-sensor
  scan button ("Scan Remote") now use their own keys.
- Protocol coverage/distribution cards and diagnostics snapshot/throughput
  labels now render through `LocalizedStringKey`, so "PHY generations",
  "Security modes", "Bands", "Link rate", "Download", "Upload", "Latency" and
  "Responsiveness" are actually localized (they were always shown in English).
- Per-STA Profile BSSID in the Multi-Link element was read one byte early
  (the STA Info Length octet was mistaken for the first MAC byte).

## 4.8.0 — 2026-10-30

### Spectrum
- Clip network polygons to the plot so channel 1 shapes no longer spill into
  the left ruler.
- Added a live hover readout (band/channel/dBm), selected-network summary,
  band counts and noise floor.
- Added a Capture shortcut in the Spectrum header.

### Context menu
- Rich network menu header now includes model/AP name, SSID, band, channel,
  width, security, signal, noise, SNR and quality.

### Version
- 4.8.0 (build 53).


## 4.7.0 — 2026-10-29

### UI
- Primary toolbar buttons for Capture, Diagnostics, Survey and Tools; a
  compact Actions menu replaces them when the window is narrow.
- Rich right-click menu on networks: header with model/band/channel, quality,
  signal/noise/SNR, Show Details, Spectrum, History, Channel recommendation,
  copy actions.
- Capture moved to a main-window tab with channel selection, profiles,
  triggers, BPF, auto-open in Wireshark and Wireshark action.
- Removed paid Airtool link; clean-room capture workflow lives in LanFi.
- Human-readable tool names and grouped tool menu.

### Version
- 4.7.0 (build 52).


## 4.6.2 — 2026-10-29

### Fixed
- Visible **Tools** menu in the main toolbar with grouped network tools,
  Site Survey, capture, remote sensors and external tools.
- Tool windows open from the toolbar and can be full-screened.

### Version
- 4.6.2 (build 51).


## 4.6.1 — 2026-10-29

### Fixed
- Controller-supported channel plans are cached by AP MAC and consumed by the
  channel advisor before Country IE/regulatory fallback.
- Channel advisor source precedence: controller → Country IE → wireless-regdb →
  generation.

### Version
- 4.6.1 (build 50).


## 4.6.0 — 2026-10-29

### Channel capability providers
- Country IE (IE 7) parsing adds AP-advertised channel constraints.
- Bundled wireless-regdb country regulatory database (ISC) as fallback.
- Channel advisor applies country IE, regulatory, generation and DFS filters.
- UniFi controller inventory exposes supported channel lists when the API
  returns them.

### Tool platform
- Reusable ToolConsole windows with availability detection, argument editing,
  copy/save, timeout and full-screen toggling.
- Toolbar Tools menu for wdutil, networkQuality, ping, traceroute, mtr, dig,
  dscacheutil, arp, nmap, blueutil, airport, captive portal, iperf3,
  hostapd_cli, SSH iw phy and custom commands.

### Version
- 4.6.0 (build 49).


## 4.5.0 — 2026-10-29

### Spectrum
- Corrected dBm-to-Y mapping (higher dBm is higher on screen) and added a
  full -100…-10 dBm ruler.
- Added a top margin so peaks and labels stay inside the plot.
- Full-screen Spectrum/History opens in a dedicated window.

### Channel advisor
- Connected/selected network now gets a same-band channel recommendation.
- Recommends a less loaded channel only when it improves by >=10 points;
  otherwise Keep current channel.
- Filters candidates by Wi-Fi generation (no 6 GHz for 11n), avoids DFS when
  the current channel is non-DFS, and surfaces the advertised router model.
- Channel advice shows current score, target channel/width, DFS warning and
  reason.

### Version
- 4.5.0 (build 48).


## 4.4.1 — 2026-10-29

### Fixed
- Spectrum capabilities are refreshed on each scan, so switching CoreWLAN
  interfaces (including external adapters) updates the available channel lanes.

### Version
- 4.4.1 (build 47).


## 4.4.0 — 2026-10-29

### Spectrum
- Spectrum lanes are generated from CoreWLAN `supportedWLANChannels()`
  instead of hard-coded 2.4/5/6 ranges, including an Other lane for future bands.
- Available channels are sampled per adapter capability; lanes adapt to the
  active Wi-Fi interface.
- Band filters include an explicit Other filter and are persisted in filter
  profiles.

### Version
- 4.4.0 (build 46).


## 4.3.0 — 2026-10-29

### Fixes
- Spectrum vertical scale no longer clips labels at the top; both charts zoom
  in and out (0.5×–4×/8×).
- Band filters moved from the toolbar into the left filter sidebar; they are
  shared by table, Spectrum and History.
- Spectrum/History full-screen uses dedicated windows and no longer nests
  sheets; the window opens full-screen and can be toggled.
- Network table security is parsed from RSN/WPA information elements instead
  of CoreWLAN support masks (WPA2/WPA3/OWE/transition/PMF).
- Removed the redundant Raw Data “Network fields” tab.
- Vendor icons, toolbar status/survey action and PCAP search/JSON/Wireshark
  controls completed.

### Version
- 4.3.0 (build 45).


## 4.2.0 — 2026-10-29

### UI and workflows
- Network context menu: copy cell, copy visible row, copy BSSID; targets fixed.
- Spectrum shows all bands with 2.4/5/6 GHz labels and channel ticks; band
  picker removed. Top-band filter is shared by Spectrum and History.
- Spectrum/History: zoom, fullscreen, PNG/SVG/CSV export.
- Vendor icons in the vendor column.
- Raw Data: Network fields / Information elements switch; more fields.
- Smooth expand/collapse animation in Raw Data.
- Inactive interfaces visible by default without the grey disclosure panel.
- Diagnostics buttons enlarged; speed test moved above checks and enlarged.
- All text selectable where SwiftUI supports it.
- External tools menu: LinkLiar, Wireshark, Airtool, iPerf3, networkQuality.
- English source localization template and localization docs.

### Version
- 4.2.0 (build 44).


## 4.1.0 — 2026-10-27

### License
- Relicensed new source and releases from MIT to **FSL-1.1-ALv2**
  (Functional Source License, Apache-2.0 future license).
- Added trademark policy for the LanFi name/logo.
- Existing MIT releases remain MIT; the new terms apply going forward.

### Version
- 4.1.0 (build 43).


## 4.0.0 — 2026-10-27

### Changed — full LanFi identity
- Bundle identifier changed from `ru.zheltukheen.WiFA` to
  `ru.zheltukheen.LanFi` (app, tests, CLI).
- All `Wifa.*` preference keys, Application Support paths, queue labels,
  URLs, docs, scripts and cask references renamed to `LanFi`/`lanfi`.
- GitHub repository renamed to `zheltukheen/lanfi`; release/appcast URLs updated.
- Removed obsolete pre-rename migration blocks.
- Build 42, ad-hoc re-signed.


## 3.2.1 — 2026-10-27

### Changed
- Spectrum and History show all networks when 0 or 1 network is selected,
  and only the selected set when 2+ networks are selected.

### Version
- 3.2.1 (build 41).


## 3.2.0 — 2026-10-27

### Changed
- Sidebar filters now follow visible table columns directly. Hiding a column
  removes its filter; showing a column adds it. Only SSID is excluded.
- Shared comparison table used by both the side inspector and bottom panels.
- Custom OUI override fields have labels and placeholders.
- Toolbar is configurable: band chips, search, export and capture can be hidden.
- General settings include theme, row density and scan-on-launch.
- OUI/settings/top bar cleanup.

### Fixed
- Stale quick filters no longer survive hiding their column.
- Duplicate comparison implementations removed.

### Version
- 3.2.0 (build 40).


## 3.1.3 — 2026-10-27

### Added
- UniFi controller RF telemetry in the AP inventory: channel, clients,
  TX power and channel utilization when exposed by the controller.

### Changed
- Version 3.1.3 (build 39).


## 3.1.2 — 2026-10-27

### Added
- Scheduled scan reports can now be exported as PDF as well as CSV.
- PDF scan report with visible columns, title, timestamp and paginated rows.

### Changed
- Version 3.1.2 (build 38).


## 3.1.1 — 2026-10-27

### Added
- Import a scan from an HTTP(S) URL (LanFi JSON or CSV).
- High-contrast styling extended to About/Help and sidebar cards.

### Changed
- Version 3.1.1 (build 37).


## 3.1.0 — 2026-10-27

### Added
- SNMP controller inventory via /usr/bin/snmpwalk (host + OID + community,
  community stored in Keychain).
- Floor-to-floor 3D coverage prediction: floor levels, vertical distance,
  12 dB/floor attenuation, predictive overlay in the 3D multi-floor view.
- New floors get monotonic floor levels automatically.

### Changed
- Version 3.1.0 (build 36).


## 3.0.0 — 2026-10-27

### Added
- Sidebar filters now derive from table columns (single source of truth);
  non-filterable SSID is excluded and new categorical columns are included.
- Multi-network comparison in the bottom Profile and Raw Data panels.
- Per-graph visibility toggles for channel recommendations, security audit
  and channel occupancy.
- Interactive multi-floor 3D stack view.
- BSSID-appearance triggered capture.
- Two-point plan-scale calibration.
- Wi-Fi 7/MLO inspector with AP MLD, link IDs, per-link BSSIDs and 320 MHz.
- Scheduled CSV reports while LanFi is running.
- On-demand live client discovery via a short monitor capture.
- UniFi and Meraki controller inventory with Keychain-stored API tokens.

### Changed
- Version 3.0.0 (build 35).


## 2.9.3 — 2026-10-26

### Added
- Per-link MLO BSSID extraction from Multi-Link per-STA profiles; link BSSIDs
  are shown in the IE details.
- Additional accessibility labels on survey and capture controls.

### Changed
- Version 2.9.3 (build 34).


## 2.9.2 — 2026-10-26

### Added
- Remote capture over SSH: run tcpdump on a saved remote sensor, copy the pcap
  back, with interface/duration/monitor/BPF options and passwordless-sudo error
  reporting.
- Remote capture command validation and tests.

### Changed
- Version 2.9.2 (build 33).


## 2.9.1 — 2026-10-26

### Added
- High contrast mode (Settings → General), stronger row tint and accessibility
  labels on table cells.
- Capture start delay as a simple trigger primitive (0/5/10/30 seconds).

### Changed
- Version 2.9.1 (build 32).


## 2.9.0 — 2026-10-26

### Added
- Offline IE detail panel with copy; client MAC discovery from pcap/pcapng.
- Predictive survey AP placement and coverage model; predictive APs in PDF.
- USB hardware inventory (spectrum analyzers, WLAN Pi, SDR, 802.15.4) in Settings.
- 6 GHz/DFS/regulatory and Zigbee/Thread availability inspectors.
- Custom expression columns, generic scan importer, capture profiles with BPF,
  IE copy and hide-empty-graphs setting.
- Expanded Russian localization for the new workflows.

### Changed
- Version 2.9.0 (build 31).


## 2.8.1 — 2026-10-26

### Added
- Offline PCAP client discovery: unique client MACs, associated BSSID and frame
  counts from monitor captures, with a dedicated Clients sheet.
- Zigbee/Thread and 6 GHz regulatory/DFS inspector sections.

### Changed
- Version 2.8.1 (build 30).


## 2.8.0 — 2026-10-26

### Added
- Predictive survey: place virtual APs on the floor plan and render a
  log-distance/wall-aware coverage heatmap; APs and predictions appear in PDF.
- 6 GHz/DFS/regulatory inspector and an explicit Zigbee/Thread availability
  section.
- Custom expression columns, generic JSON/CSV scan import, BPF capture profiles,
  PCAP IE/client counts, IE copy and hide-empty-graphs settings.

### Changed
- Version 2.8.0 (build 29).


## 2.7.0 — 2026-10-26

### Added
- Survey walking mode with throttled automatic sampling.
- Room obstacle polygons with attenuation; scale, client/title/notes metadata.
- Branded PDF reports and an all-floors portfolio PDF.
- Generic scan importer for LanFi JSON and CSV.
- Capture profiles and BPF filter expressions.
- PCAP IE decoding and BSS-Load client counts in offline analysis.
- Custom expression columns with tokens and Settings editor.
- Copy all/selected information elements.
- Hide empty graphs setting.

### Changed
- Version 2.7.0 (build 28).


## 2.6.0 — 2026-10-26

### Added
- Custom filter builder: field/operator/value rules, AND/OR combinators,
  automatic presets (open, weak, 6 GHz, Wi-Fi 7, WPA3, hidden) and persistence.
- Coloring rules with automatic row tint and manual per-network color.
- Unified workspace profiles: filters, bands, columns, coloring rules, custom
  filters and active rule in one profile.
- Per-network Issues inspector, signal/noise/SNR history chart and channel
  utilization history.
- iBeacon proximity inspector and BSS-Load client count inspector.
- Detailed multi-select comparison (band, width, SNR, security, quality).
- Settings Colors tab; About/Help windows.

### Changed
- Sidebar filters support multiple values per category and larger rows.
- Sidebar sort popover, Wi-Fi 7 chip, rule picker and custom filter editor.
- Version 2.6.0 (build 27).


## 2.5.4 — 2026-10-26

### Added
- Multi-select values inside every sidebar filter category (network, mode,
  channel, width, security, access point, vendor). Values within a category
  are ORed; categories are ANDed. All clears one category.
- Larger filter rows and a clearer selected state.

### Changed
- About/Help windows included in the shipped build.
- Layout menu avoids collision with the localized system View menu.


## 2.5.3 — 2026-10-26

### Added
- Dedicated branded **About LanFi** window with app icon, version, feature
  summary, links and ad-hoc signing disclosure.
- Searchable **LanFi Help** window with 10 topics (English/Russian), keyboard
  shortcut reference and README/issue links.
- Help menu entry (⌘?) and About menu entry now open these windows.

### Changed
- Renamed the custom Display menu to Layout to avoid colliding with the
  system-localized View menu.
- Help sidebar width increased for long topic names.


## 2.5.2 — 2026-10-26

### Changed
- Sidebar section headers now toggle by clicking the entire row, not only the
  disclosure arrow.
- Sort picker replaced by a larger custom popover with hover states and
  checkmarks.
- Band filters are capsule chips with distinct colors; added the Wi-Fi 7
  (802.11be) chip alongside 2.4/5/6 GHz.
- Wi-Fi 7 filter persists in preferences and filter profiles.


## 2.5.1 — 2026-10-26

### Fixed
- Wi-Fi monitor captures that produce only a 24-byte header now fail with a
  clear explanation instead of surfacing tcpdump’s “listening” log as an error.
- Non-802.11 pcap/pcapng files (RAW IP/Ethernet) are rejected with the detected
  link type and a hint to select a monitor interface.
- Sidebar filter/sort controls redesigned into cards with hover states, count
  badges, checkmarks and a dedicated sort direction control.
- Duplicate View menu removed by renaming the custom menu to Display.


## 2.5.0 — 2026-10-26

### Added
- Multi-select comparison grid (signal/channel/quality) and bulk alias/notes
  editing for every selected network.

### Changed
- Version 2.5.0 (build 22).


## 2.4.1 — 2026-10-26

### Fixed
- Live capture now records the tcpdump PID, sends SIGTERM, waits with a
  bounded loop, then SIGKILL, and only then reaps the process. This replaces
  the SIGINT-only path that could leave a root tcpdump writing for hours.
- Unique output/error paths and the capture lock remain in place.


## 2.4.0 — 2026-10-26

### Fixed
- Live capture now uses a unique output/error file per run, serializes captures,
  escalates INT→TERM→KILL and waits for tcpdump, so a capture actually stops and
  the next run cannot write into the previous file.
- Captured files can be opened directly in the offline analyzer.

### Changed
- Overview replaces Insights; Profile replaces Protocols; NETWORK sits directly
  after OVERVIEW, before RF.
- Inactive/unused interfaces are collapsed under “Inactive interfaces”.
- Signal history dynamically scales the RSSI range with padding.
- Diagnostics now has a health score, category grouping, SNR/IPv6 checks and
  actionable recommendations.
- Top menus consolidated into Scan, View, Tools and Data.
- Settings is now a tabbed app window: General, Alerts, Wi-Fi, Vendors,
  Diagnostics; includes ad-hoc/notarization explanation, update check, crash
  logs and support bundle export.
- Version 2.4.0 (build 20).


## 2.3.0 — 2026-10-26

### Added
- Dynamic technical localization for generated protocol/diagnostic/interface
  values using an SSID-safe phrase catalog.
- Additional VoiceOver labels on icon-only controls.

### Changed
- Version 2.3.0 (build 19); 108 tests.


## 2.2.0 — 2026-10-26

### Added
- Per-STA Multi-Link profile decoding: AP MLD address and per-link IDs.
- Accessibility labels on icon-only toolbar, diagnostics, settings and remote
  sensor controls; localized protocol detail/interface values.

### Changed
- Version 2.2.0 (build 18); 106 tests.


## 2.1.0 — 2026-10-26

### Added
- Decode the IEEE 802.11be Multi-Link extension element (Basic / Probe /
  Reconfiguration control types), in addition to EHT Operation/Capabilities and
  320 MHz detection. Full per-link BSSID sets still require offline capture.


## 2.0.0 — 2026-10-26

### Added
- **Offline capture analysis** for pcap and pcapng (radiotap or bare 802.11),
  with beacon/probe-response SSID, BSSID, channel, RSSI, security and EHT flags.
- **PCAPNG export** alongside classic pcap.
- **Multi-select** table with bulk copy and selected CSV/JSON export.
- **CLI** `lanfi-cli` with `summary`, `protocols`, `pcap` and JSON output;
  built and smoke-tested in CI/release.
- **Deep links** (`lanfi://tab/...`, `lanfi://search?q=...`,
  `lanfi://diagnostics/run`).
- **Filter profile import/export**.
- **Menu-bar alerts** for weak signal, open networks and connected-channel
  change, with Settings toggles.
- **Vendor database updater** (Wireshark manuf) and custom OUI overrides.
- **Survey floor projects**, PDF report export and IDW heatmap in the report.
- **Throughput test** through Apple `networkQuality`.
- **Remote-sensor auto-refresh** every 60 seconds.
- **Diagnostics bundle export** with report/history/interfaces/system info and
  recent local crash logs; local-only uncaught-exception logging.
- **Notarized release pipeline**: conditional Developer ID import, app/DMG
  notarization, headless release smoke test, CI smoke test.
- EHT Operation/Capabilities decoding and 320 MHz detection from IEs.
- Signature/accessibility polish: reduce-motion support, high-contrast card
  borders, chart descriptors and selected-tab VoiceOver trait.

### Changed
- Wi-Fi interface can be selected in Settings (external adapters exposed by
  macOS/CoreWLAN).
- Release uploads a `LanFi-CLI-<version>.zip` asset.
- Version 2.0.0 (build 16).

## 1.9.0 — 2026-10-26

### Added
- Diagnostics history is persisted across launches (last 12 reports); history
  capsules can restore a report and history can be cleared.
- VoiceOver chart descriptors for signal history and channel occupancy, plus
  combined accessibility cards for protocol blocks and interfaces.

### Changed
- Expanded Russian localization for remaining static UI: diagnostics, panels,
  filters, commands, profiles, empty states and status labels.
- Homebrew tap now points at the main repository, so every cask update is
  immediately installable via
  `brew tap zheltukheen/lanfi https://github.com/zheltukheen/lanfi`.


## 1.8.0 — 2026-10-26

### Added
- **Remote sensors over SSH.** Save sensors, run `system_profiler
  SPAirPortDataType -json` on another Mac, and inspect its visible networks
  (SSID, band, channel, width, RSSI, SNR, PHY, security). Host/user input is
  validated against option injection; key-based login is required.
- Local Network usage description and Russian strings for the remote UI.

### Changed
- Remote sensor results are deduplicated and displayed in a dedicated sheet
  under **Data → Remote Sensors…**.


## 1.7.0 — 2026-10-26

### Added
- **Interfaces analysis for every BSD network interface on the Mac.** Physical,
  virtual, VPN, bridge, AWDL, cellular and loopback interfaces are enumerated
  with addresses, MTU, link speed, MAC, traffic counters, primary route, DNS
  and Wi-Fi association details. Live auto-refresh and copy-to-clipboard.
- **Live PCAP capture** via macOS `tcpdump`/BPF, with interface, duration,
  monitor-mode/radiotap option and a one-off administrator authorization.
  Synthetic beacon export remains available.
- **Survey interpolation and walls.** Inverse-distance-weighted heatmap replaces
  radial blobs; two-click wall drawing attenuates samples that cross a wall.
  Walls persist with the survey project and old projects decode unchanged.
- **Column profiles.** Save, apply, reset and persist named column layouts.
- **AP name detection** from printable vendor-specific IE payloads, shown in the
  AP Name column and protocol vendor block.
- **Wi-Fi 7 / MLO protocol block** with EHT IE count, 320 MHz visibility and an
  explicit note where CoreWLAN does not expose MLO link sets.
- **Developer ID / notarization tooling** (`scripts/notarize.sh`,
  `docs/DISTRIBUTION.md`) and `CODESIGN_IDENTITY` support in `build.sh`.
- Russian localizations for the new interface, capture, survey and protocol
  labels.

### Changed
- Bottom panel NETWORK category now contains Protocols, Interfaces and Raw Data.
- Tab layout migrates the 1.6 order to the new seven-tab order.
- Protocol analysis now has seven ordered blocks.
- The survey status moved into the map overlay so the toolbar fits at 900 pt.


## 1.6.0 — 2026-10-26

### Changed
- **Renamed the app from LanFi to LanFi.** The product, executable, Xcode project, scheme, cask, DMG/ZIP names, menus, About panel, appcast and documentation now use the LanFi brand. The internal bundle identifier remains `ru.zheltukheen.LanFi` so existing preferences, Location permission and Sparkle updates continue to work.
- **New bold app icon** (radar/Wi-Fi mark with an L monogram) across Dock, Finder, About panel and release bundles.
- **Bottom panel is taller** (460 pt by default, capped to 60% of the window) and tabs are grouped into Overview, RF, Network and Troubleshoot categories.
- **Insights scope is explicit**: a banner states that insights cover all visible networks and shows the currently connected network.
- **Protocols is explicitly scoped to the selected network**, with a six-block order (radio, security, spectrum, roaming, format, vendor), numbered cards and a fixed card height so blocks no longer jump in size.
- Localized bottom-panel categories and new scope labels; migrated annotations, sessions and surveys from the old `LanFi` Application Support directory.

### Fixed
- Tab layout migration maps the 1.5 order (Raw Data/Protocols) to the new order.
- Protocol cards with little advertised information keep the same size as full cards.
- App icon is now included from the asset catalog in every build (Dock, Finder, About).


## 1.5.0 — 2026-10-26

### Added
- **Protocols tab** with six block-oriented views per network: radio/PHY, security, roaming, spectrum, network format and vendor capabilities, plus an all-network coverage summary.
- **Network diagnostics** engine and tab: Wi-Fi radio/link, signal, security, IPv4/IPv6, gateway ICMP, DNS resolution, captive-portal/HTTPS check and public latency, with automatic 60-second monitoring and report copying.
- **Editable annotations** per BSSID: alias, comma-separated tags and free-form notes, persisted locally and reflected in the network name/annotations columns.
- **Grouping** by SSID, band, vendor or security, with group summaries and preservation of the current sort order.
- **Saved scan sessions**: save locally, reopen without scanning, pause live refresh and resume when ready.
- **Synthetic PCAP export** of rewritten 802.11 beacon frames for offline inspection (clearly labelled as synthetic; live frame capture is still on the roadmap).
- **Site Survey window** with floor-plan import, click-to-record RSSI samples and a heatmap overlay.
- **Sparkle 2 auto-updates** with a signed appcast, plus a Homebrew cask and cask update automation.
- Russian localization for the primary navigation, columns, Insights, Protocols and Diagnostics surfaces.
- VoiceOver summaries for signal history, spectrum, channel occupancy and survey heatmaps.

### Changed
- Bottom tabs are now Insights, Spectrum, History, Raw Data, Protocols, Diagnostics.
- The command bar includes Data → Save/Open Session and Export PCAP, Survey → Open Site Survey, and Diagnostics → Run/Monitor.
- Network details now include editable label and notes.
- Build actions were updated to checkout@v7, upload-artifact@v7 and action-gh-release@v3 after review.

### Fixed
- Group rows now render their headers and keep network selection/row indexing correct.
- Annotation edits immediately refresh the table and persist with a debounce.
- Survey projects store floor plans in per-project directories and reload the latest project.
- Session timestamps retain millisecond precision so recent sessions sort correctly.

### Engineering
- New pure models/services: `ProtocolProfile`, `ProtocolAnalyzer`, `DiagnosticsModel`, `DiagnosticsEngine`, `NetworkGrouping`, `NetworkAnnotation`, `ScanSession`, `PcapExporter`, `Survey`.
- Expanded test suite to 63 tests covering protocol blocks, diagnostics scoring/parsing, grouping, annotations, sessions, survey persistence and PCAP headers.
- Sparkle private key is stored as a GitHub Actions secret; release builds generate and attach `appcast.xml`.


## 1.4.0 — 2026-10-26

### Added
- **Insights is now the first and default tab**, with a one-time migration for existing layouts.
- **Commercial gap analysis and prioritised roadmap** in `docs/COMMERCIAL_GAP.md`, based on current WiFi Explorer Pro, NetSpot, inSSIDer, Acrylic and survey tools.
- **Full column coverage tests** for every declared column, including minimal/unknown networks and sort comparators.
- **Vendor database expanded to 58,407 prefixes** from IEEE MA-L, MA-M, MA-S and the Wireshark manufacturer registry, with longest-prefix lookup for 24/28/36-bit assignments.
- **Filtered empty state** explaining that filters hide results, with a Clear Filters action.
- All table columns now go through a pure, testable `NetworkColumnFormatter`; column metadata lives in `Models/ColumnCatalog.swift`.

### Changed
- Table rows are taller (30 pt) and raw-data rows use 28 pt.
- Vendor fallback list now contains verified IEEE names and no fabricated mappings.
- Vendor update script can ingest multiple IEEE/Wireshark sources and reports prefix coverage.
- Tab shortcuts and menu order are now Insights, Spectrum, History, Raw Data (⌘1–⌘4).

### Fixed
- Column resizing no longer fights SwiftUI updates: widths are committed after a short debounce and ignored while a divider is dragged.
- “No networks found” is replaced by “No matching networks” when only filters/search hide the results.
- Invalid MAC-like strings no longer produce bogus hex prefixes in vendor lookup.
- App builds with Xcode 16.4 / the macOS 15 SDK while still detecting Wi-Fi 7 at runtime (raw `CWPHYMode` value).

### Engineering
- Added tests for the longest-prefix vendor lookup, column metadata, all 43 column renderers and all column comparators.
- CI remains green on macOS 15; the Dependabot actions branch was rebased and now passes.


## 1.3.0 — 2026-10-26

### Added
- **Insights panel** with 0–100 quality scores, ranked channel recommendations per band, a grouped security audit, and channel-occupancy charts.
- **Quality and congestion columns** plus a quality inspector with signal, SNR, congestion, security, overlap counts and actionable issues.
- **Channel recommendations** weighted by overlap, signal strength and reported channel utilization for 2.4 GHz, 5 GHz and 6 GHz, including DFS labelling.
- **Security audit** for open/WEP/legacy WPA networks, WPS, PMF (802.11w) and weak-signal/congestion warnings.
- **Per-band spectrum view** with a band selector and correct 2.4/5/6 GHz channel labelling.
- **JSON export** with metrics, recommendations and issues; CSV export now uses RFC 4180 line endings and a UTF-8 BOM.
- **Menu bar extra** showing connection, quality, recommended 5 GHz channel and quick actions.
- **Wi-Fi 7 (802.11be)** generation detection with one-stream rate estimates.
- **Location permission onboarding**, empty-scan state and a live status bar.
- **Automatic push automation** (`scripts/autopush.sh`) with a post-commit hook, debounced watch mode, safety checks and retries.
- Unit tests for scoring, overlap math, recommendations, security findings, RSN/WPS parsing and IE decoding.
- CI test/lint/build workflow, release DMG packaging, Dependabot, issue/PR templates and a privacy manifest.
- MIT license, privacy policy, security policy, contributing guide and code of conduct.

### Changed
- Default column layout now starts with Network Name, Signal, Quality, Band, Channel, Width and Security; advanced fields remain available from the column menu.
- Signal sorting defaults to strongest-first.
- UI, filter and panel preferences persist across launches.
- The default bottom panel is shorter so the network table gets more room.
- Spectrum and signal-history charts now follow light/dark appearance and the spectrum view switches to the selected network's band.
- The project is generated from `project.yml` with a shared scheme and a test target.
- The Xcode project now enables hardened runtime and uses a stable bundle identifier (`ru.zheltukheen.LanFi`).

### Fixed
- Sorting no longer has undefined ordering when two rows compare equal.
- The header context menu no longer exposes a misleading “Show Text Only” action; it now toggles connected-network highlighting.
- “Align Text” and “Rename Column” context-menu commands now update the correct column.
- CSV export reports write errors instead of silently failing.
- WPS/PMF data from beacon information elements is surfaced in security scoring.
- The duplicate ~700 KB `oui.csv` resource was removed and randomized MACs are labelled correctly.
- The parser was split out of the CoreWLAN scanner into a testable `InformationElementParser`.

### Engineering
- Added `swift-format` configuration and formatted the Swift sources.
- CI runs `swift-format lint`, XCTest and a universal Release build on macOS 15.
- Release workflow verifies the tag against `project.yml`, runs tests, builds a universal app, packages ZIP + DMG + SHA-256, and publishes release notes from this changelog.
- Build scripts fail fast, produce an ad-hoc signed universal app, and print the resulting architectures/version.


## 1.2.1 — 2026-02-08
- Added a new AppIcon asset catalog with a redesigned macOS icon set.
- Updated About panel credits to include author name.
- Updated build resources to include the asset catalog.

## 1.2.0 — 2026-02-07
- Added macOS menu bar commands for scanning, filters, display controls, panels, and export.
- Introduced shared table cell components and applied consistent header padding/alignment.
- Rebuilt Raw Data into a table that expands by inserting detail rows (Element ID, Length, decoded fields).
- Expanded Information Element decoding, including HE/RSN/WPS details and vendor-specific parsing.
- Improved sidebar layout, tab labels, and panel controls.
- Updated About panel metadata and bumped version/build.
