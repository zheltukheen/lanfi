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
English string as the key. As of 28 November 2026 the catalogue holds 2589 keys
in each of `en`, `de`, `fr`, `ru` and `zh-Hans`, with no missing or extra keys.

`python3 scripts/localization_audit.py` is the parity and coverage check: it
compares key sets across locales and lists UI string literals in `*.swift` that
have no catalogue entry. Use `--list` for the full list and `--strict` in CI-like
runs. Current backlog: **175 literals**, mostly in views not yet swept.

### Deliberate exceptions

- `Views/HelpView.swift` keeps its two hand-written help sets — English for every
  non-Russian locale and Russian for `ru`. Its topics are long prose, so they are
  translated by hand rather than through the catalogue; the audit counts their
  `title:` literals until that content is moved into the catalogue.
- Technical identifiers stay identical in every locale: DNS record types (`A`,
  `AAAA`, `MX`, `NS`, `SRV`, `TXT`, …), standards names (`WPA2`, `OWE`, `EAPOL`),
  command names (`airport -I`, `blueutil`, `wdutil`, `hostapd_cli`, `iw phy`),
  vendor names (`Cloudflare`, `Google`) and URL/JSON fragments.
- Sample data in previews and placeholders (`AA:BB:CC:DD:EE:FF`, `10.0.0.1`,
  `%lld`, `%.1f`) is never translated; only the surrounding sentence is.

Format specifiers must keep their order and type. `plutil -lint` and
`localization_audit.py` run before every commit that touches resources.
