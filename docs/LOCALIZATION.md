# Localization

LanFi uses standard `.lproj/Localizable.strings` files. English source keys live in
`Resources/en.lproj/Localizable.strings`; Russian is in
`Resources/ru.lproj/Localizable.strings`. German, French, Simplified Chinese,
Spanish and Japanese live alongside in `de.lproj`, `fr.lproj`, `zh-Hans.lproj`,
`es.lproj` and `ja.lproj`; all seven locales are declared in
`CFBundleLocalizations` in `project.yml`.

## Add a language

1. Copy `Resources/en.lproj/Localizable.strings` to
   `Resources/<language>.lproj/Localizable.strings`.
2. Translate only the right-hand side. Keep keys and format specifiers unchanged.
3. Add the language to the Xcode project resources and `CFBundleLocalizations`
   if needed.
4. Run `xcodegen generate`, build and check the UI.

Missing keys fall back to the English key. Do not machine-translate legal,
security or safety text without review.

## Current state

Every locale lives in `Resources/<locale>.lproj/Localizable.strings` with the
English string as the key. As of 6 December 2026 the catalogue holds 2961 keys
in each of `en`, `de`, `fr`, `ru`, `zh-Hans`, `es` and `ja`, with no missing,
extra or duplicated keys.

`es` and `ja` were added on 6 December 2026 (G25). Their values came from a
batch machine-translation pass, so the key set, the format specifiers and the
protected technical terms (SSID, BSSID, RSSI, dBm, WPA3, DNS, MCP, …) are
verified by the audit and by a placeholder check, but the wording has not been
reviewed by a native speaker. Short ambiguous labels (`Save`, `Open`, `History`,
`Deauth`, `Hop`, `BSS Load`…) carry hand-written replacements rather than the
machine's first guess, because a single word out of context is exactly where
machine translation picks the wrong sense. Treat the two catalogues as a
baseline to review, not as finished copy: legal, security and safety text in
particular should be reviewed before it is relied on.

`python3 scripts/localization_audit.py` is the parity and coverage check: it
compares key sets across locales, lists UI string literals in `*.swift` that
have no catalogue entry, and fails on a key that a locale defines twice. Use
`--list` for the full list and `--strict` in CI-like runs.

A repeated key is not a syntax error — `plutil -lint` accepts it and every
reader keeps the last entry — so the earlier copies are dead while still
looking editable: whoever fixes the first `"Clear"` saves a change that is
overwritten at load. The audit therefore reports duplicate keys per locale with
their line numbers and counts them as a problem under `--strict`. Twenty-one
keys had accumulated a second entry by 1 December 2026 (`Check`, `Clear`,
`Export`, `Filter`, `Gateway`, `Loss`, `MAC`, `Measuring…`, `Network`,
`Networks`, `Offline`, `Online`, `Open`, `Reachable`, `Service`, `Stop`,
`This Mac`, `Unknown`, `Up`, `Walk`, `Local network`); the sweep kept the first
entry in every locale. Two of them carried a second meaning and were split
instead of merged: the VPN/DNS leak badge `Clear` became `No leak` (the
button keeps `Clear`), and the GPS trip tile `Walk` (a distance in metres)
became `Distance walked` (the survey mode chip keeps `Walk`). Current backlog: **0 literals**. The sweep of 1 December 2026 added the
last 183 keys (German, French, Russian and Simplified Chinese translations of
every literal that had been falling back to English), then a second pass added
the 28 captions that the `String`-typed tile and detail rows rendered verbatim,
and the audit now ignores two kinds of source it cannot judge: test fixtures
under `Tests/` and `Views/HelpView.swift` (see the exception below).

### What the audit can and cannot see

The check reads string literals that reach SwiftUI's own localized initializers
(`Text`, `Button`, `Label`, `Link`, …), the `title:`/`message:`/`subtitle:`/
`placeholder:` parameter labels, `label:` in files under `Views/`, and
`SectionLabel`, which takes a `LocalizedStringKey`.

The `label:` pattern exists because `StatTile` and `DetailRow` typed their
caption `String` and drew it with `Text(verbatim:)`/`Text(String)`, which renders
verbatim: 28 captions — `Across APs`, `Walk length`, `Tagged samples`, `Toggle
inspector`, `Cipher`, `Rate` — could never have been translated, and the audit
could not see them either. Both components now take a `LocalizedStringKey`; a
site that really has data in that position wraps it explicitly. `label:` is
scanned only in view files because services pass Bonjour service types and
preference-suite identifiers through the same parameter name.

The general blind spot remains: a literal handed to a parameter typed `String`
is invisible to both the catalogue and this check. When a new component takes
copy, it takes a `LocalizedStringKey`, and `Text(verbatim:)` stays reserved for
values and identifiers.

### Why `StatTile` and `ToolkitMetric` stay two components

They are not one component spelled twice. `StatTile` prints the value first, in
the metric type scale, with the caption underneath; `ToolkitMetric` prints a
smaller caption above a rounded callout value and is the toolkit's dense row.
Merging them means choosing one of those two looks for 130-odd call sites, which
is a visual decision about the app, not a cleanup: the merge would change every
survey card or every toolkit header, and the localization problem it was
supposed to solve is one type annotation, already made. If they ever converge,
it will be because the two screens were redesigned to agree, and the call-site
rewrite would come with that redesign.

### Deliberate exceptions

- `Views/HelpView.swift` keeps its two hand-written help sets — English for every
  non-Russian locale and Russian for `ru` — and is an officially accepted
  exception, not a pending sweep. Six topics of long prose (a title, a summary, a
  caption and three sections each) would need native review in three more
  languages to be worth shipping; a catalogue of unreviewed prose is a worse
  outcome than English help that reads correctly. `scripts/localization_audit.py`
  therefore skips this file (`SKIP_FILES`) and its short chrome — search field,
  sidebar title, shortcut labels — is already in the catalogue, so only the topic
  prose stays outside it. Revisit the exception if a reviewer for `de`, `fr` or
  `zh-Hans` becomes available; the Russian set is the translation template.
- Technical identifiers stay identical in every locale: DNS record types (`A`,
  `AAAA`, `MX`, `NS`, `SRV`, `TXT`, …), standards names (`WPA2`, `OWE`, `EAPOL`),
  command names (`airport -I`, `blueutil`, `wdutil`, `hostapd_cli`, `iw phy`),
  vendor names (`Cloudflare`, `Google`) and URL/JSON fragments.
- Sample data in previews and placeholders (`AA:BB:CC:DD:EE:FF`, `10.0.0.1`,
  `%lld`, `%.1f`) is never translated; only the surrounding sentence is.

Format specifiers must keep their order and type. `plutil -lint` and
`localization_audit.py --strict` now run in the CI lint job as well, so a
missing key, an untranslated literal or a repeated key fails the build.
