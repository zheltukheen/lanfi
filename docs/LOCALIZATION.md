# Localization

LanFi uses standard `.lproj/Localizable.strings` files. English source keys live in
`Resources/en.lproj/Localizable.strings`; Russian is in
`Resources/ru.lproj/Localizable.strings`. German, French and Simplified Chinese
live alongside in `de.lproj`, `fr.lproj` and `zh-Hans.lproj`; all five locales
are declared in `CFBundleLocalizations` in `project.yml`.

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
English string as the key. As of 1 December 2026 the catalogue holds 2774 keys
in each of `en`, `de`, `fr`, `ru` and `zh-Hans`, with no missing or extra keys.

`python3 scripts/localization_audit.py` is the parity and coverage check: it
compares key sets across locales and lists UI string literals in `*.swift` that
have no catalogue entry. Use `--list` for the full list and `--strict` in CI-like
runs. Current backlog: **0 literals**. The sweep of 1 December 2026 added the
last 183 keys (German, French, Russian and Simplified Chinese translations of
every literal that had been falling back to English), and the audit now ignores
two kinds of source it cannot judge: test fixtures under `Tests/` and
`Views/HelpView.swift` (see the exception below).

### What the audit can and cannot see

The check reads string literals that reach SwiftUI's own localized initializers
(`Text`, `Button`, `Label`, `Link`, …), the `title:`/`message:`/`subtitle:`/
`placeholder:` parameter labels, and `SectionLabel`, which takes a
`LocalizedStringKey`. It cannot see literals passed to parameters that are typed
`String`: those are rendered verbatim and no catalogue entry can reach them.
Today that is the remaining gap in German, French and Simplified Chinese — about
33 stat and action labels such as `Across APs`, `Walk length`, `Tagged samples`
and `Toggle inspector`, because `StatTile.label` and a few menu titles are
`String`. Closing it means changing those parameters to `LocalizedStringKey`
(and `Text(verbatim:)` where a value really is data) and adding the keys; that
is the next localization step, not a finished one.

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
`localization_audit.py` run before every commit that touches resources.
