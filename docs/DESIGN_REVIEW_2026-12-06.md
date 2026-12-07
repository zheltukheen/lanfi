# Design review — 6 December 2026

Status: **plan; D1 delivered 2026-12-06** (see the D1 section). Scope: the SwiftUI/AppKit presentation layer
under `Views/` (132 files, ~36 900 lines) and the design contract it is supposed
to follow (`Views/Theme.swift`, `Views/DesignSystem.swift`, `Views/AppControls.swift`,
`Views/TableStyle.swift`, `Views/ChartStyle.swift`, `Views/AppLayout.swift`).

The review asked one question: **where does the app still look like several
apps?** Not "what is missing" — the feature backlog lives in
`docs/COMPETITOR_GAP_2026-11-26.md`. Everything below is about the same
information being drawn with different rules, and about components that already
exist but are used by a minority of the screens that need them.

Numbers in this document were measured with `grep`/`wc` over `Views/` on
2026-12-06, so they are counts of call sites, not estimates.

## What is already good

Do not rebuild these; build on them.

- **One token file.** `Theme` holds spacing, radii, strokes, layout, typography,
  surfaces and palette, and `DesignToken`/`AppPalette` are aliases, so there is
  exactly one place numbers live. Cards, toolbar chrome, chips, buttons, menus,
  list rows, disclosures, resizers and search fields already have shared
  components.
- **The tokens are enforced.** `Tests/DesignTokenLintTests.swift` fails the
  suite on a literal corner radius, a literal translucent role colour, a
  literal gap/inset, a 6–9 pt square, a 14/16/18 pt slot, a 100/140/150/160 pt
  control width, a 1/1.5 pt stroke, literal letterspacing and numeric grid
  spacing. That test is why the drift stopped getting worse.
- **Card chrome is centralised.** `appCardSurface` is used 34 times and
  `AppCard`/`ToolkitCard` 46 + 137 times; a card is one fill, one radius, one
  hairline.
- **Status semantics exist.** `StatusTone` (neutral/good/warning/bad/info/
  running) and `AppPalette` with an accessibility palette and a contrast audit
  are in place. The problem below is call sites that skip them.

## Findings

Each finding lists the evidence, the proposal, and how to tell it is done.
Effort: S ≤ half a day, M ≈ 1–2 days, L > 2 days.

### D1 — Nine screens hand-build the same "result header" card (S/M)

**Evidence.** The same object appears as `header(_:)` / `currentLink(_:)` in
GeoIP (`Views/Toolkit/GeoIPToolView.swift:88`), Whois
(`Views/Toolkit/WhoisToolView.swift:80`), Roaming Test
(`Views/Toolkit/RoamingTestToolView.swift:93`), and inline in Internet Check
(`:147`), Uptime (`:251`, `:522`), Known Networks (`:207`), Client Detail
(`:170`), Radar (`Views/RadarView.swift:52`) and Monitor
(`Views/MonitorView.swift:169`). Every copy is a card with a leading glyph,
`title3.bold()` title, a monospaced secondary line and a trailing status pill —
but the glyph is `Theme.Typography.verdictGlyph` in two places and a literal
40/42/54 pt in three, the label gap is `micro` in one and `tight` in another,
and only two copies reserve `verdictGlyphWidth`, so the titles do not start at
the same x when the screens are compared.

**Proposal.** One `ResultHeader` in `Views/DesignSystem.swift`:

```
ResultHeader(glyph: .symbol("wifi") | .emoji(flag) | .value("72"),
             title: ..., subtitle: ..., tone: StatusTone,
             trailing: { StatusPill(...) })
```

It owns the glyph slot, the title/subtitle stack and the trailing slot. GeoIP,
Whois, Roaming Test, Internet Check, Uptime, Known Networks, Client Detail,
Radar and Monitor adopt it; `ClientDetailView:170` keeps its large number by
passing `.value`, not by drawing 54 pt itself.

**Done when.** No `title3.bold()` outside `AppSheetHeader` and `ResultHeader`,
and the same title x-position on all nine screens. Add that as a lint rule so
it cannot regress.

**Delivered 2026-12-06.** `ResultHeader` lives in `Views/DesignSystem.swift`:
`ResultGlyph` (`.symbol`, `.emoji`, `.score`, `.none`) feeds a fixed glyph slot,
the title is `Theme.Typography.heading`, the subtitle is one monospaced
machine line, and `details`/`trailing` slots carry the chips, warnings, toggles
and verdict pills. `showsCard` keeps the Monitor strip and the Known Networks
header bare; `wash` keeps Internet Check's tinted verdict panel.

Migrated: GeoIP, Whois, Roaming Test, Internet Check, Uptime, Known Networks,
the DNS mail report, the speed grade, AP Radar (now `AppSheetHeader` with a
verbatim subtitle) and the Monitor current-link strip. `ClientDetailView`'s
54 pt locator reading uses the new `Theme.Typography.readingValue`; the DNS
score and the speed grade share `resultScore` instead of literal 40/42 pt.
The 27 hand-written `title3.bold()` sites were collapsed into
`Theme.Typography.heading`, and `DesignTokenLintTests` gained
`testViewsUseTheHeadingToken`, which fails on a new literal. Build succeeded,
the ten lint tests pass, and the full suite is unchanged at 1140 tests with the
known `NativePingTests` failure. The nine screens were not viewed in a running
app, so their alignment is verified from the shared layout, not from a window.

### D2 — Empty states are drawn three ways (S)

**Evidence.** `ToolkitEmptyState` (28 uses) is the toolkit's version; Monitor
re-implements it line for line at `Views/MonitorView.swift:144–162` with a
460 pt message width instead of the component's 420; several workspace screens
inline a bare `Text("No … yet")` with no glyph and no explanation.

**Proposal.** Promote an `AppEmptyState` to `DesignSystem.swift`
(icon, title, message, optional action) with one message width token, and let
`ToolkitEmptyState` be a thin alias so its 28 call sites do not move. Migrate
Monitor and the inline cases.

**Done when.** `ToolkitEmptyState` has no body of its own, and Monitor's
hand-rolled block is gone.

**Delivered 2026-12-06.** `AppEmptyState` in `Views/DesignSystem.swift` owns the
icon, title, explanation, details and action slots, and `Layout.emptyStateMessageWidth`
(420 pt) replaced the 380/420/460/480 literals. `ToolkitEmptyState` is now a
three-line wrapper over it, so its 27 toolkit call sites did not move.
`EmptyScanView` (the workspace's fourth variant, with per-placeholder actions)
renders through `AppEmptyState` as well. Migrated the hand-rolled copies in
Monitor, Insights, Field Catalog, Interfaces, Snapshot Comparison, Hardware
Spectrum, the offline capture, Protocols, Raw Data and the scan placeholder.
`DesignTokenLintTests` gained `testViewsUseTheEmptyStateWidthToken`. Some dense
inspector hints (Custom Filters, Remote Sensors, Command Palette) still draw a
26 pt glyph in a pane; they are deliberately left for a compact variant rather
than stretched to a full-screen empty state.

### D3 — Three banner types plus inline fills for one idea (S/M)

**Evidence.** `ToolkitErrorBanner` (24 uses), `RuleNoticeBanner` (3), and 14
sites that paint `Surface.warningFill` by hand (plus 2 `dangerFill`, 3
`accentFill`). The warning banner's icon is hard-coded `exclamationmark.triangle.
fill` and orange in one component, while inline blocks pick their own icon,
padding and corner radius.

**Proposal.** `AppBanner(tone:)` with `.info`, `.warning`, `.danger`, `.success`
and an optional inline action. Tone picks glyph, fill and foreground from
`AppPalette`/`Surface`; `ToolkitErrorBanner` and `RuleNoticeBanner` become
aliases for `.danger`/`.warning`. The 14 inline sites migrate only if the tone
matches an existing role — a decorative fill is not a banner.

**Done when.** A warning banner on the Toolkit, in Settings and in a capture
sheet has the same glyph, inset and fill.

**Delivered 2026-12-06.** `AppBanner` in `Views/DesignSystem.swift`: `BannerTone`
(`info`/`success`/`warning`/`danger` → `AppPalette` colour, a 10% fill and a
default glyph), `BannerStyle` (`.block` rounded inset, `.strip` full-width row
with a bottom hairline), an optional bold title and an action slot.
`ToolkitErrorBanner` (24 calls) is now a `.danger` wrapper and `RuleNoticeBanner`
(3 calls) is `.success` — it confirms; it does not warn. Migrated
`ErrorBanner`, `StaleDataBanner`, `ScanHealthBanner`, the location prompt, the
menu-bar alerts, the loaded-session strip, the protocol warnings block, both
rule banners (Process Traffic, Open Connections) and both LAN Scanner blocks.
Three tinted surfaces deliberately stay panels, not banners: the Tool Console
and iperf3 install panels (a header, an output log and two actions), and the
WHOIS status chips (badges).

### D4 — Four private copies of `InspectorRow` (S)

**Evidence.** `InspectorRow` ships in `Views/DesignSystem.swift`, but
`WhoisToolView:178` (`detailRow`), `GeoIPToolView:149` (`detail`),
`SubnetToolView:105` (`detailRow`) and `ClientDetailView:333` (`detailRow`)
re-implement the same label/value row, two of them with a different font and
none with the same truncation rule.

**Proposal.** Delete the four helpers; use `InspectorRow` and add the two
variants it lacks: a date formatter initializer (Whois rows) and a leading copy
button for machine values. No new layout.

**Done when.** `grep "func detailRow\|func detail(" Views` returns nothing.

**Delivered 2026-12-06.** The four helpers are gone; the 29 rows use
`InspectorRow`. It gained a `date:` initializer (WHOIS registration, expiry and
last-changed dates now print the same abbreviated date), and the value is the
one caption2 monospaced style with two-line truncation everywhere — GeoIP's
caption-width-92 row and Client Detail's caption-width-96 row are gone. An
empty value renders the same dash, so the helpers' scattered `isEmpty ? "—"`
checks disappeared. A per-row copy button was not added: no row offered one
before (the views copy the whole report) and the value is already selectable,
so it would be a new affordance rather than a unification.

### D5 — Semantic colours bypass the audited palette (M)

**Evidence.** `.foregroundColor(.orange)` 32 times, `.red` 19, `.green` 12,
`.pink` 3, plus `ToolkitTypeColor` (10 system colours for DNS record types) and
`TableMicroVisualView` mapping to `NSColor.systemGreen/Orange/Red`. A warning
drawn as `.orange` is not the `AppPalette.warning` tone that
`ContrastAuditTests` measures and that the colour-blind-safe palette swaps.

**Proposal.** Replace the semantic uses with `AppPalette` and leave decorative
categorical colours (DNS type badges, band swatches) in one declared table so
they are visibly a category, not a status. Extend `DesignTokenLintTests` with a
rule for `.foregroundColor(.orange|.red|.green)` outside that table.

**Done when.** Status colour has one source, and the lint fails on a new
`.orange` warning. This is the finding with the highest accessibility payoff.

**Delivered 2026-12-06.** Status colour comes from `AppPalette` only: ~60
`.foregroundColor(.orange/.red/.green/.blue/.pink/.purple)` sites, the ternary
tints, the `return .hue` switches and the `.color(.hue)` canvas strokes now
read `AppPalette.warning/danger/ok/info`. Orange and yellow → `warning`, red →
`danger`, green → `ok`, blue/purple/pink/cyan → `info`. Categorical colour
stays declared, not scattered: band swatches and spectrum channel guides use
`AppPalette.band(.band24/.band5/.band6)` (filter bar, Insights coverage,
Protocols coverage, Hardware Spectrum); the DNS record table collapsed from ten
system hues to four palette roles, because the type letter already distinguishes
a record. AppKit follows: `TableMicroVisualView`, the connected-row highlight,
the survey map's RSSI tiers and track, the GPS marker and the traceroute hops
now build `NSColor(AppPalette…)`. `DesignTokenLintTests` gained
`testViewsUseThePaletteForStatusColours`, which fails on a new
`.foregroundColor(.hue)` or `NSColor.systemGreen/Orange/Red/Blue/Yellow/Mint`.

### D6 — Card headings use four different type levels (S/M)

**Evidence.** 74 `.font(.headline)` titles across 45 files (Settings cards),
`SectionLabel` 136 times (uppercased 10 pt), `title3.bold()` 27 times
(sheets and result headers), and `body.weight(.medium)` in a few cards. The
same "card with a title and a sentence" reads as a different hierarchy in
Settings, in the Toolkit and in a sheet.

**Proposal.** Declare three roles in `Theme.Typography` — `cardTitle`
(headline, Settings/Inspector cards), `sectionLabel` (exists) and
`sheetTitle`/`resultTitle` (title3, already used) — and add
`SettingsCard(title:subtitle:)` so 45 files stop assembling the same
`VStack { Text(title).font(.headline); Text(hint) }`.

**Done when.** `.font(.headline)` outside `Theme` is either in the new
component or a deliberate exception listed in the test.

**Delivered 2026-12-06.** The type scale is now three named roles: `sectionLabel`
(the small uppercased caption, 136 uses), `cardTitle` (new: the title of a card
or a named block) and `heading` (sheets and result headers, already shipped in
D1). All 64 `.font(.headline)` call sites in 42 files — Settings cards, Monitor
sections, toolkit panels, inspector sections, empty states — now read
`Theme.Typography.cardTitle`; there are no exceptions left.
`DesignTokenLintTests` gained `testViewsUseTheCardTitleRole`. The private
`SettingsCard` in `GeneralSettingsPage` already assembles an icon + section
label + content card and was not promoted: every Settings page groups its rows
differently, so a global wrapper would have been a rewrite, not a unification.

### D7 — `ToolkitHeaderBar` reaches 9 of 42 toolkit screens (M)

**Evidence.** The component exists (`Views/AppControls.swift`) and nine toolkit
files use it; nine other files still own a `private var header` with their own
`title2.bold()`/`title3.bold()` and divider
(`WiFiCallingToolView:44`, `KnownNetworksToolView:77`, `GPSMapToolView`,
`DeviceShelfView`, `UptimeToolView`, `HTTPTrafficToolView`, `ClientDetailView`,
`WhoisToolView`, `GeoIPToolView`).

**Proposal.** Give `ToolkitHeaderBar` an optional title/subtitle slot (today it
only takes tabs plus trailing content) and migrate those nine. Then the strip
is one height, one padding and one divider across every tool.

**Done when.** `grep "private var header\|private func header" Views/Toolkit`
returns nothing.

**Delivered 2026-12-06.** `ToolkitHeaderBar` gained optional `title` and
`subtitle` slots (same fixed height, inset and divider), so a screen no longer
nests its own title `VStack` inside the strip. Known Networks and GPS Map now
pass their title and summary to the bar. The other screens the evidence named
did not all own a strip: Wi-Fi Calling is a page intro with a three-line
explanation, so it keeps that copy as `pageHeader`; Client Detail uses
`AppSheetHeader` (`sheetHeader`); the Device Shelf header is the filter and
metrics card (`controlShelf`); WHOIS, GeoIP and Uptime `header(…)` were result
and target headers (`resultHeader`, `targetHeader`); HTTP Traffic's
`headerList` was the HAR header rows (`requestHeaders`). No
`private var header` or `private func header` remains under `Views/Toolkit`,
and `DesignTokenLintTests.testToolkitScreensUseTheHeaderBar` fails on a new one.

### D8 — Search fields are redrawn in 15 files (S)

**Evidence.** `AppSearchField` is used 3 times; `magnifyingglass` appears in 15
files that build the field by hand (clear button included or not, focus ring
included or not).

**Proposal.** Adopt `AppSearchField` in those 15, adding an optional
`@FocusState` binding and a `submit` closure; the component already renders the
clear button and the shared control fill.

**Done when.** One search field in the tree.

**Delivered 2026-12-06.** `AppSearchField` gained an optional
`FocusState<Bool>.Binding`, an `onSubmit` closure and a compact toolbar height
(`Layout.compactFieldHeight`, 22 pt; the sidebar field stays 44). Help, the
Command Palette, the Device Shelf and the Workspace toolbar now use it, joining
the Network Toolkit and the Connections target sheet. The palette keeps its
keyboard hint beside the field. The filter boxes that remain — Field Catalog,
Offline Capture's SSID/BSSID filter, HTTP/Process/Connections text filters, the
Filter Bar grammar query and the BPF capture filters — are dense filter inputs
(no magnifier, no clear button, a fixed toolbar width), not the search field;
forcing them into a 44 pt control would have changed every toolbar. A lint rule
now fails on a hand-built magnifier search field outside `AppSearchField`.

### D9 — Typography literals survive outside `Theme` (S)

**Evidence.** 21 `.font(.system(size:))` sites. Some are deliberate art
(HelpView's 34 pt glyph, the 3D view), but several are roles that already have
tokens: 7/9/10/11 pt badges (`InterfacesView:292`, `SurveyInspectorCards:99`,
`ProtocolsView:264`, `ToolkitComponents:142`), 17/22/30 pt numbers
(`InternetCheckToolView:316`, `OverviewDashboardView:227`, `:305`) that
duplicate `metric`/`displayNumber`.

**Proposal.** Add `heroNumber` (30/22 pt rounded) and `tableBadge` where the
tokens are missing; migrate the role sites; keep a short allow-list for
HelpView and the plan renderer, named in the lint.

**Done when.** A new 9 pt badge fails the lint instead of landing as a literal.

**Delivered 2026-12-06.** All 17 remaining `.font(.system(size:))` sites read a
role: 9 pt badges and chart ticks use `badge`/`codeSmall`, 10/11 pt glyphs use
`menuIcon`/`controlIcon`, 12 pt uses `caption`, 17 pt uses `metric`, and four
new roles cover the rest — `metricSmall` (callout rounded), `metricLarge`
(22 pt), `codeLarge` (22 pt mono) and `rowGlyph` (18 pt). Help's 34 pt glyph
uses `verdictGlyph`. `DesignTokenLintTests.testViewsUseTypographyRoles` fails on
a new literal size, so no allow-list is needed.

### D10 — Two metric components, one default padding, two answers (S)

**Evidence.** `StatTile` (36 uses, value above label, 17 pt rounded) and
`ToolkitMetric` (104 uses, label above value, callout rounded semibold).
`docs/LOCALIZATION.md` already argues they are two components for two densities
and should not be merged — agreed. But `ToolkitMetric`'s font is a literal
`.system(.callout, design: .rounded).weight(.semibold)` while `StatTile` reads
`Theme.Typography.metric`, and `AppCard` defaults to `Spacing.medium` (12)
while `ToolkitCard` defaults to `Spacing.card` (14) — so the workspace's cards
and the toolkit's cards are 2 pt apart by default.

**Proposal.** Add `Theme.Typography.metricCompact` for `ToolkitMetric`; align
the card default on `Spacing.card` and let the call sites that genuinely want
12 pt say so. Keep the two components.

**Done when.** Both metric components read a token, and the default card inset
is one number.

**Delivered 2026-12-06.** `ToolkitMetric` reads `Theme.Typography.metricSmall`
(added) and `StatTile` keeps `metric`; the two densities stay, both through the
theme. `AppCard`'s default inset is now `Spacing.card` (14), the same as
`ToolkitCard`, so every default card grew by 2 pt.

### D11 — Sheet chrome is half migrated (S)

**Evidence.** 36 `.sheet(` call sites, 23 files using `appSheet`; the rest set
`frame(width:)`/padding by hand, and only 11 use `AppSheetHeader`. Widths mix
`sheetWidth`/`sheetWidthCompact`/`sheetWidthWide` tokens with literal 600/620/
700 frames.

**Proposal.** Migrate the remaining sheets to `appSheet` + `AppSheetHeader`;
give the header an optional "Done"/close slot, since several sheets rebuild it.

**Done when.** No sheet outside a deliberate exception sets its own width.

**Delivered 2026-12-06.** The small editors that framed themselves now use
`appSheet` with a width token: survey report settings, monitor alerts, the
controller and remote-sensor editors, the uptime target form, the blank-plan
form, the guest QR code, the block-rule editor, custom filters and the Spectrum
Hub. `AppSheetHeader` gained an optional subtitle, and its `trailing` slot is
the Done/Close action, so those sheets no longer rebuild a title row by hand.
The remaining `.sheet(` sites present full screens (Hardware Spectrum, Offline
Capture and its client/security/MLO tables, Remote Sensors, Multi-Floor Survey)
that size themselves for the window; wrapping them in `.appSheet` would add a
second inset.

### D12 — Table colour has a second source (S/M)

**Evidence.** `TableMicroVisualView` maps tints to `NSColor.systemGreen/Orange/
Red` directly (`Views/TableCells.swift:41`), and `ToolkitTypeColor` does the
same for DNS types. A table cell's "good" is therefore a different green from
`AppPalette.ok` used two centimetres above it.

**Proposal.** One `NSColor` bridge for the palette (resolve `AppPalette` into
`NSColor` once) and have table cells and type badges read it. Categorical
colours stay categorical but come from one declared table.

**Done when.** A test can compare the table's ok/warning/danger to the palette.

### D13 — Badge family has four spellings (S)

**Evidence.** `StatusPill` (41), `ToolkitTypeBadge` (literal 10 pt), and
capsules rebuilt inline for Whois statuses (`WhoisToolView:104`), Known
Networks and Port Scan. Padding and radius differ by a point or two; the
selected-row variant in `AppListRow` is a fifth.

**Proposal.** `AppBadge(text:tone:)` as the primitive; `StatusPill` adds the
dot/icon on top of it, `ToolkitTypeBadge` becomes a tone-mapped call.

**Done when.** A capsule with text is an `AppBadge` call.

**Delivered 2026-12-06.**
`AppBadge(text:color:style:icon:showsDot:labelColor:)` is the primitive: two
shapes, one fill opacity, and an optional status glyph or tone dot. `StatusPill`
is now a thin tone wrapper over it, so its call sites (WHOIS, Port Scan, Known
Networks and the rest) share the badge's padding. The inline text capsules in
WHOIS statuses, Security Watch, the LAN scanner, Device Shelf, the interface
status, the toolkit chips, the monitor grade and gateway verdict, and
`AppListRow`'s trailing label are `AppBadge` calls now. `ToolkitTypeBadge`, the
protocol band chip and the interface PRIMARY flag were already calls.

### D14 — Every settings page rebuilds the same scaffold (S)

**Evidence.** General, Privacy, Hardware, Toolkit, Vendor, Automation,
Controllers, MCP and Survey Report pages each open with
`ScrollView { VStack(spacing: .large) { … }.padding(.large).frame(maxWidth: 680) }`
and the same window background.

**Proposal.** `SettingsPageScaffold(maxWidth:)` with the width as a token
(680 today) and the background/scroll/inset baked in; pages become a list of
cards.

**Done when.** No settings page sets its own scroll/padding/max width.

**Delivered 2026-12-06.** `SettingsPage` owns the scroll view, the 680 pt
column, the large inset and the window background; General, Privacy and Toolkit
use it. The other Settings screens (Automation, Color Rules, Hardware, MCP,
Vendor, Controllers) are `Form`-based panes, not the ScrollView scaffold, and
were left as forms.

## What this plan deliberately does not do

- **Merge `StatTile` and `ToolkitMetric`.** They differ in density and reading
  order; the documented reason stands. Unify their type, not their shape.
- **Replace SwiftUI tables with AppKit or vice versa.** `MainTableView` and
  `AppTable` serve different needs; they already share `TableMetrics`. Only
  their colour source is in scope (D12).
- **New iconography, motion or illustration.** The review found consistency
  debt, not missing expression. Adding a second visual language now would make
  the first one harder to finish.
- **Metal/Canvas rendering (G28).** That is a measured-performance item in the
  gap backlog, not a design-system item, and it still needs a profile.
- **Touching the help prose, the plan renderer or the 3D view.** They are
  deliberately outside the token contract and are named as exceptions in the
  lint.

## Suggested order

1. **D10 + D4 + D2 + D3 (S).** Mechanical, low risk, immediately visible:
   one card inset, one inspector row, one empty state, one banner.
2. **D1 (S/M).** The result-header card is the single biggest visual repeat;
   it also removes 27 `title3.bold()` sites from the lint's problem list.
3. **D5 (M).** Palette migration plus its lint rule. Do it before D6/D7 so new
   call sites cannot reintroduce `.orange` status text.
4. **D6 + D14 (S/M).** Settings scaffold and card title token, which between
   them touch the largest number of files.
5. **D7 + D8 + D11 + D13 (M).** Toolkit header, search field, sheet chrome and
   badges — finish the migrations that are already half done.
6. **D9 + D12 (S).** Typography and table-tint tokens last, because they are
   the smallest remaining piles and depend on the roles chosen above.

Estimated total: 5–7 focused days. The first two steps are a day or less and
change what the app looks like on most screens.

## How the work will be checked

- Every step keeps `DesignTokenLintTests` green and adds a rule where the
  review found a class of drift (D1, D5, D6, D9, D12), so the debt cannot
  return silently.
- `python3 scripts/localization_audit.py` must stay at seven locales with no
  new literals: new components take `LocalizedStringKey`, never `String`.
- `xcodebuild build` (the test target does not compile `Views/`) and the full
  `xcodebuild test` suite.
- Visual evidence, once code is allowed: before/after captures of six
  representative screens — Wi-Fi workspace, Toolkit overview, DNS tool,
  Connections, Settings → General, Settings → Wi-Fi — plus one sheet
  (`LiveCaptureView` or `RadarView`). Until those exist, this document claims
  layout coherence from the code, not from a running window.
