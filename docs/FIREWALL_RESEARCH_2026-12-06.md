# How real macOS firewalls work — research, 6 December 2026

Scope: what shipping macOS firewalls actually install, which Apple API does the
enforcement, what they can and cannot match, and what that means for LanFi's
block rules (currently a marker plus process termination, not a filter).

Read 6 December 2026. Every claim about a product comes from its vendor docs,
its source code or Apple's documentation; where something is a field report
rather than documentation it is marked as such.

## The short list

1. macOS has **four** places where traffic can be stopped: the Application
   Firewall (ALF, inbound only, per app), **pf** (packet filter, per
   address/port/user, no app identity), a **Network Extension content filter**
   (per flow, per app, allow/drop), and a **Network Extension packet filter**
   (per packet, allow/drop). Kernel extensions are gone.
2. Every third-party app firewall worth the name — Little Snitch 5+, LuLu,
   Vallum, Scudo/Firewally — is a **content filter system extension**, not a
   kernel extension and not a `pf` frontend.
3. A content filter needs the **Network Extension entitlement**
   (`com.apple.developer.networking.networkextension`), must be packaged as a
   **system extension** on macOS (10.15+), and in practice is distributed with
   **Developer ID signing + notarization** — plan for a route outside the Mac
   App Store.
4. The user must approve it twice: allow the **system extension**, then allow
   the app to **filter network content**. Both live in System Settings; without
   them the provider never runs.
5. The filter runs in a **sandboxed** provider with no UI and no network
   export; rules arrive through a **control provider** (or a shared app group),
   and the UI lives in the containing app / a per-user agent.
6. The verdict API is **allow / drop / pause**, plus "inspect more data" and
   "need rules". Filter providers **cannot modify** traffic; they only judge
   it.
7. App identity comes from the **audit token** (and signing metadata), not from
   the executable path. Real firewalls match a **code requirement / designated
   requirement**, so moving or updating an app does not break its rules and a
   renamed binary cannot steal them.
8. **pf cannot match an app or a PID.** It matches addresses, ports, protocols,
   interfaces and (for outbound) uid/gid. Apple says pf is **not API** and
   tells products to migrate to Network Extension.
9. **ALF is inbound only.** `socketfilterfw --blockapp` stops an app from
   *receiving* connections; it never blocks the app's outbound traffic.
10. Content filters do **not see every packet**. Apple's framework decides what
    reaches the provider; Little Snitch documents that the TCP handshake can
    complete before a verdict is applied, and LuLu documents that traffic not
    routed through Network Extension is never seen. It is a policy control
    rather than a kernel-level security boundary.

## The four enforcement layers

| Layer | Who enforces | What it can match | What it cannot | Used by |
| --- | --- | --- | --- | --- |
| Application Firewall (ALF) | `socketfilterfw` / kernel socket filter | inbound connections, per app, code-signature identity, allow/block/prompt, block-all, stealth | any outbound traffic; ports or hosts; no per-connection rules | macOS default; MDM `com.apple.security.firewall` |
| pf (Packet Filter) | kernel, `pfctl`, `/etc/pf.conf` + anchors | address, port, protocol, interface, direction; outbound uid/gid | application or PID; no UI; rules are global and can collide | Murus; hand-written configs; Apple's own `com.apple/*` anchors |
| NE content filter | system extension, `NEFilterDataProvider` | every TCP/UDP flow (and ICMP), per process/app identity, remote endpoint/hostname, direction, first bytes of data | modifying traffic; flows the framework does not route to it; no synchronous user prompt inside the provider | Little Snitch 5+, LuLu, Vallum, Scudo, Firewally |
| NE packet filter | system extension, `NEFilterPacketProvider` | raw Layer 2 packets; per-packet allow/drop | app-level policy by itself; still cannot modify | products that need packets, not flows |

Apple's own guidance is explicit: pf is "not considered API. Do not use Packet
Filter in a software product that you distribute to a wide audience", and
products that filter connections should become content filter providers
([TN3165](https://developer.apple.com/documentation/technotes/tn3165-packet-filter-is-not-api)).
Content filters on macOS are system extensions from 10.15, with no
App-Store-only restriction in Apple's deployment table
([TN3134](https://developer.apple.com/documentation/technotes/tn3134-network-extension-provider-deployment)).

## What the shipping products actually do

### Little Snitch 7 (Objective Development)

- Version 4 used a **Network Kernel Extension**; Apple deprecated NKEs, so
  version 5 and later use **Network Extension**. The vendor states this
  directly in its help centre and release notes
  ([support](https://www.obdev.at/support/littlesnitch),
  [release notes](https://obdev.at/products/littlesnitch/releasenotes5.html)).
- Components: a system-wide **daemon** (privileged, the communication hub), a
  per-user **agent** (alerts, Control Center) and the **Network Extension**
  system extension with the filter; an optional **Endpoint Security** system
  extension controls BPF access
  ([glossary](https://help.obdev.at/littlesnitch7/reference-glossary)).
- A rule is four parts: **condition** (process, host, port, protocol,
  direction…), **identity check**, **action**, and other properties; when
  several rules match, precedence decides
  ([anatomy of a rule](https://help.obdev.at/littlesnitch5/ref-rule-properties)).
- Identity is a **Code ID** derived from the code signature (usually Team ID +
  bundle identifier), so rules survive moves and updates; a process that does
  not satisfy the stored code requirement triggers a warning and its rules are
  not applied
  ([code identity](https://help.obdev.at/littlesnitch6/adv-code-identity),
  [identity checks](https://help.obdev.at/littlesnitch5/adv-code-identity-checks)).
- The vendor publicly documents the limits of the NE model: the framework, not
  the filter, decides what reaches user space, and initial handshake packets
  can pass before a verdict
  ([blog](https://obdev.at/blog/three-way-handshake-bypassing-little-snitch/)).

### LuLu (Objective-See, open source)

- A **content filter system extension**: the `FilterDataProvider` subclass
  receives each outbound flow, extracts the PID from
  `sourceAppAuditToken`, identifies the process (path, signing info, ancestors)
  and matches it against rules
  ([source](https://github.com/objective-see/LuLu/blob/master/LuLu/Extension/FilterDataProvider.m),
  [process identification](https://deepwiki.com/objective-see/LuLu/3.2-process-identification)).
- Rule keying: signing id when signed, path when unsigned; rule types include
  process, global, directory, Apple-signed and baseline rules
  ([Rules.m](https://github.com/objective-see/LuLu/blob/v4.5.7/LuLu/Extension/Rules.m)).
- Modes: **passive** (no alerts, apply rules, configurable default for new
  flows) and **block** (block everything except the allow list). Alerts are
  delivered to the user-space app over XPC.
- The vendor is candid about the gap: in block mode, "some network traffic may
  not be routed through Network Extensions (such as LuLu). As such, such traffic
  is never seen by LuLu, and cannot be blocked"
  ([product page](https://objective-see.org/products/lulu)).

### Vallum (Murus author)

- An **application-layer content filter** built on a system extension using
  `NEFilterDataProvider`: each flow is matched against a rule set and
  passed/dropped ([Vallum help](https://help.vallumfirewall.com/)).
- Rules match by **agent**: absolute path, app **fingerprint** (bundle
  identifier + designated requirement), apps group, Apple-signed apps; plus
  hostname/domain, ports, direction, and conditions on the current SSID or
  interface ([rule format](https://help.vallumfirewall.com/index.php?chapter=ruleformat),
  [flows](https://help.vallumfirewall.com/index.php?chapter=flows)).
- Distribution is a notarized DMG outside the App Store; the first run is a
  two-step "allow the blocked software" / "allow network filtering" flow
  ([install](https://help.vallumfirewall.com/index.php?chapter=installandupgrade)).

### Murus (pf frontend)

- Murus is a **GUI over pf**, not a content filter. It writes rule sets into its
  own anchors (`/murus.custom`, `murus.nat`, `murus.rdr`) and applies them with
  `pfctl`; the manual notes that editing the configuration does not change the
  running ruleset until "Start" is pressed
  ([manual](https://murusfirewall.com/Documentation/Murus%20Manual.pdf)).
- It is paired with Vallum for application-level rules; Murus's own comparison
  page explains that application firewalls identify *which app*, while pf does
  not ([comparison](https://murusfirewall.com/comparison)).

### macOS Application Firewall

- Inbound only, per app, decisions bound to the code signature; the CLI is
  `/usr/libexec/ApplicationFirewall/socketfilterfw` (`--blockapp`,
  `--unblockapp`, `--add`, `--setblockall`, `--setstealthmode`)
  ([man page](https://manp.gs/mac/8/socketfilterfw)).
- Block-all is a different mode: the per-app table is ignored for inbound
  decisions ([analysis](https://www.ssmacadmin.com/posts/2026-04-29-macos-firewall)).
- Outbound is never inspected: tests on macOS 27.2 show web requests passing
  under every firewall setting, including block-all
  ([guide](https://outboundfirewall.com/guides/mac-firewall-settings)).
- Stealth mode stops ICMP echo answers and silently drops probes to closed
  ports ([Apple support](https://support.apple.com/guide/mac-help/change-firewall-settings-on-mac-mh11783/mac)).

## Anatomy of a content-filter firewall

Real products converge on the same architecture. The list is useful as a
build plan:

1. **Containing app** — settings, rule editor, alerts, onboarding.
2. **Per-user agent / login item** — shows connection prompts and the menu-bar
   item, survives app quit if the product wants that.
3. **Privileged daemon** (optional) — owns state, talks to the agent and the
   extension; Little Snitch uses one as its communication hub. Required if the
   filter needs a trusted broker outside the sandbox.
4. **System extension** — subclass of `NEFilterDataProvider` (flows) or
   `NEFilterPacketProvider` (packets). No UI, no network egress, tight memory
   and latency budget.
5. **Filter configuration** — `NEFilterManager` creates one configuration per
   app, saves it to Network Extension preferences, and the system prompts the
   user to allow filtering
   ([NEFilterManager](https://developer.apple.com/documentation/networkextension/nefiltermanager)).
6. **Rule distribution** — a `NEFilterControlProvider` can fetch/refresh rules
   and place them in a shared app group the data provider reads; the split
   exists so the provider that sees content cannot export it
   ([content filter providers](https://developer.apple.com/documentation/networkextension/content-filter-providers)).
7. **Decision path** — `NEFilterNewFlowVerdict.allow()`, `.drop()`, `.pause()`,
   `.needRules()`, or "give me the first N bytes"
   ([verdict API](https://developer.apple.com/documentation/networkextension/nefilternewflowverdict)).
   Filter providers cannot rewrite traffic; WWDC25 repeats this
   ([WWDC25](https://developer.apple.com/videos/play/wwdc2025/234)).
8. **Identity resolution** — audit token → PID → `SecCode`/designated
   requirement. The flow exposes
   `sourceAppAuditToken` (macOS 10.15+), `sourceProcessAuditToken` (macOS 13+,
   for delegated sockets such as the system resolver), `sourceAppIdentifier`,
   `sourceAppUniqueIdentifier` (per build) and `sourceAppVersion`
   ([NEFilterFlow](https://developer.apple.com/documentation/networkextension/nefilterflow)).
9. **Flow metadata** — endpoints, socket family/protocol, direction, and
   `remoteHostname` (macOS 11+, only for flows created by name-based APIs such
   as `URLSession`); otherwise resolve the address yourself
   ([remoteHostname](https://developer.apple.com/documentation/networkextension/nefiltersocketflow/remotehostname)).
10. **Rule model** — condition + identity + action + scope (permanent,
    temporary until quit, profile/SSID), ordered by precedence, with defaults
    for unknown flows.
11. **Alerting** — the extension cannot show UI, so products hand the flow to
    the agent over XPC and apply a safe default while the user decides.
12. **Coexistence** — exclude the product's own traffic, tolerate other
    filters/VPNs, and fail in a defined direction (fail-open is friendlier,
    fail-closed is stricter).

## Rule-model patterns worth copying

- **Identity, not path.** Match a signed app by Team ID + bundle/designated
  requirement; fall back to path only for unsigned tools. Path rules break on
  updates and are easy to hijack.
- **Separate "who" from "where".** Process/app, host/domain, port, protocol,
  direction and (optionally) SSID/interface are independent conditions.
- **Precedence is explicit.** First-match or last-match must be documented in
  the UI; Little Snitch assigns precedence, Vallum documents rule position.
- **Defaults matter.** Unknown flows are the product's opinion: prompt,
  allow-and-log, or block. LuLu exposes passive-mode defaults; Little Snitch
  has silent mode and profiles.
- **Temporary actions.** "Allow until quit", "block for 15 minutes" and
  profile switches avoid permanent rules created in a hurry.
- **Visible state.** Enabled/disabled rules stay in place; show what matched,
  when, and why; keep a recent-rules view (LuLu has a 24-hour view).
- **Honest scope.** Say what the filter does not see (other tunnels, traffic
  before the verdict) instead of implying kernel-level completeness.

## Platform constraints (the part that decides feasibility)

- **Entitlement.** `com.apple.developer.networking.networkextension` with
  `content-filter-provider` (or the `-systemextension` variant for Developer
  ID); enabled on the App ID and in the provisioning profile; both the app and
  the extension signed
  ([entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.networking.networkextension),
  [Developer ID NE](https://developer.apple.com/forums/thread/737894)).
- **Packaging.** macOS content filter = system extension, 10.15+ (packet filter
  provider likewise). No app-extension route on macOS
  ([TN3134](https://developer.apple.com/documentation/technotes/tn3134-network-extension-provider-deployment)).
- **Distribution.** Developer ID + notarization; the macOS content-filter path
  is a system extension, so plan outside the Mac App Store rather than assuming
  an App Store submission exists.
- **User approval.** System extension approval, then "would like to filter
  network content"; products document the two-step prompt (e.g.
  [ESET KB](https://support.eset.com/en/kb7636-allow-system-extensions-for-your-eset-product-for-macos)).
- **Location.** Reports on Apple's forums show `sysextd` refusing activation
  when the app is not in `/Applications` ("no policy, cannot allow apps outside
  /Applications"), including a macOS 26.3 case; treat app location and signing
  as part of installation, not as an afterthought
  ([forum thread](https://developer.apple.com/forums/tags/networkextension)).
- **Privacy split.** The provider is deliberately unable to export content;
  do not design cloud lookups or disk writes into it.
- **Performance.** Verdicts gate application traffic; keep matching in memory
  and bounded, precompute indexes, never block on XPC or network.
- **Coverage.** Traffic not routed through the framework is invisible; the
  TCP handshake can precede the verdict; the product's own traffic must be
  excluded to avoid recursion.
- **OS drift.** macOS 26 added a URL filter provider (app extension, 26.0);
  macOS 27.2 changed Local Network privacy reset behaviour, and Local Network
  privacy itself is implemented as a Network Extension packet filter
  ([TN3179](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy),
  [eclecticlight](https://eclecticlight.co/2026/10/22/local-network-privacy-is-getting-better)).
  Budget for re-testing each major release.

## What pf can and cannot do (if it is considered anyway)

- Matches: addresses, CIDR, ports/ranges, protocol, interface, direction;
  outbound `user`/`group` (uid/gid).
- Cannot match: application, bundle id, PID, code signature. There is no
  per-app pf rule; the uid/group workaround means launching apps under a
  dedicated account, which is not a consumer feature
  ([pf notes](https://amikewilson.com/2023/09/11/notes-on-pfctl)).
- Configuration: `/etc/pf.conf` includes Apple's `com.apple/*` anchors; custom
  rules belong in their own anchor, loaded with
  `pfctl -a <anchor> -f <file>` and enabled with `pfctl -e`
  ([guide](https://danielcosenza.com/posts/mac-howto-pf-firewall-rules)).
- Requires root; in a packaged app that means a privileged helper
  (`SMAppService` daemon on macOS 13+), secure XPC, and careful restore of
  whatever was there before.
- Apple's position: not API, can clash with the user, macOS services and other
  products; migrate to Network Extension
  ([TN3165](https://developer.apple.com/documentation/technotes/tn3165-packet-filter-is-not-api)).
- Murus exists because pf has no UI, and it still cannot express "block app X".

## Endpoint Security and other dead ends

- **Endpoint Security** is for process, file and audit events; it is not a
  network-flow verdict API and cannot replace a content filter.
- **Kernel extensions** (the Little Snitch 4 model) are deprecated and do not
  load on Apple silicon; no new product should plan around them.
- **Packet tunnel / app proxy** route traffic through the product and change
  networking; that is VPN-shaped, not firewall-shaped.
- **DNS proxy / URL filter** can block domains, but not per-app traffic, IP
  literals or QUIC; a useful complement, not a firewall.

## Options for LanFi

Today `ConnectionBlockRule` is a **marker**: it highlights matching sockets,
feeds the "terminate matches" action, and is honest that no packet filter
exists (`Models/ConnectionRules.swift`, `Views/Toolkit/ConnectionRulesView.swift`).
The research supports four honest endpoints:

| Option | What it gives | Cost | Constraints |
| --- | --- | --- | --- |
| **A. Keep advisory rules** | no entitlement, no admin, no install friction; rules explain and bulk-terminate | none | not enforcement; a determined app keeps connecting |
| **B. pf anchor behind a helper** | real blocking by host/port/uid, system-wide | M–L (root daemon, XPC, pf lifecycle) | no app identity; clashes; Apple says not API; would fight Murus/VPN tools |
| **C. NE content filter** | real per-app, per-host, per-port allow/drop; prompts; profiles | L (new system extension target, entitlement, notarization, rule sync, tests) | Developer ID + notarization, two user approvals, not every packet, OS-version drift |
| **D. ALF bridge** | blocks *inbound* for chosen apps via `socketfilterfw` | S–M (admin helper) | inbound only; not what "block this app's traffic" means |

**Delivered 2026-12-06 (option A).** The Rules tab now shows an “Advisory”
badge, the one-line summary “Marks matching sockets; does not filter packets.”
and the existing explanation; the rule editor repeats the summary, and the
model exposes `ConnectionBlockRule.enforcement` (`RuleEnforcement.advisory`),
and one `RuleEnforcementBadge` plus `RuleEnforcement.summary/detail` feed the
Rules tab, the editor and both match banners, so a later enforcement path can
change the copy in one place. No pf helper and no entitlement were added.

**Delivered 2026-12-06 (option B, export half).** `PFAnchorExporter` writes a
deterministic pf anchor for enabled host, port and user rules, puts the exact
`pfctl -a com.lanfi.rules -f …` command and the required
`anchor "com.lanfi.rules"` reference for `/etc/pf.conf` in the header, validates every value
(no spaces, newlines or braces), deduplicates identical lines and reports the
application/process/PID rules that pf cannot express. The app never runs
`pfctl`, so no privileged helper or admin prompt was added.

**Recommendation.** If LanFi wants rules that actually stop traffic, the only
endpoint that matches the promise is **C**; **B** cannot express an app rule and
is explicitly discouraged for distributed products. Until C exists, keep A and
label rules as advisory in the UI (plus the existing termination action), rather
than shipping a pf helper that blocks the wrong thing.

### If C is attempted, the minimum credible slice

1. New system-extension target with `NEFilterDataProvider`; entitlement
   `content-filter-provider-systemextension`; Developer ID signing; notarized.
2. One filter configuration via `NEFilterManager`; enable/disable from
   Settings; surface the two system approvals and the current status.
3. Rule store moved to a shared app group; the extension reads a compiled
   snapshot; the app edits it; a control provider or app-group file refresh
   keeps them in sync.
4. Identity from `sourceAppAuditToken` → PID → `SecCode`; store designated
   requirements, not paths; verify at match time.
5. Verdicts allow/drop with a documented default for unknown flows; exclude
   LanFi's own traffic; log decisions as `NEFilterReport`-style records, not
   payload.
6. Fail-open by default, with an explicit fail-closed toggle; test VPNs, other
   filters, local network privacy, sleep/wake, extension upgrade and uninstall.
7. Tests that do not need the entitlement: pure rule matching, identity
   requirement parsing, snapshot encoding, verdict mapping, default policy.
   The extension itself is exercised manually on a signed build.

## Open questions to settle before building

- Is "block this app" a product goal, or is "show and terminate" enough? The
  current UI sells the latter.
- Does the project accept Developer ID-only distribution (no Mac App Store)
  and the two-step approval onboarding?
- Should rules apply per network (SSID) and per profile, as Vallum and Little
  Snitch do?
- Who owns fail-closed? A firewall that fails open is a monitor with extra
  steps.
- What is the support story for macOS upgrades that break extension
  activation (the `sysextd` "no policy" reports)?

## Sources

Apple:

- TN3134 Network Extension provider deployment —
  <https://developer.apple.com/documentation/technotes/tn3134-network-extension-provider-deployment>
- TN3165 Packet Filter is not API —
  <https://developer.apple.com/documentation/technotes/tn3165-packet-filter-is-not-api>
- TN3179 Understanding local network privacy —
  <https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy>
- Content filter providers, NEFilterDataProvider, NEFilterNewFlowVerdict,
  NEFilterFlow, NEFilterManager, Network Extensions entitlement —
  <https://developer.apple.com/documentation/networkextension/content-filter-providers>,
  <https://developer.apple.com/documentation/networkextension/nefilterdataprovider>,
  <https://developer.apple.com/documentation/networkextension/nefilternewflowverdict>,
  <https://developer.apple.com/documentation/networkextension/nefilterflow>,
  <https://developer.apple.com/documentation/networkextension/nefiltermanager>,
  <https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.networking.networkextension>
- Exporting a Developer ID Network Extension —
  <https://developer.apple.com/forums/thread/737894>
- WWDC19 "Network Extensions for the Modern Mac" —
  <https://developer.apple.com/videos/play/wwdc2019/714>; WWDC25 "Filter and
  tunnel network traffic with NetworkExtension" —
  <https://developer.apple.com/videos/play/wwdc2025/234>

Products:

- Little Snitch help: support, glossary, rule anatomy, code identity, release
  notes, handshake blog —
  <https://www.obdev.at/support/littlesnitch>,
  <https://help.obdev.at/littlesnitch7/reference-glossary>,
  <https://help.obdev.at/littlesnitch5/ref-rule-properties>,
  <https://help.obdev.at/littlesnitch6/adv-code-identity>,
  <https://obdev.at/products/littlesnitch/releasenotes5.html>,
  <https://obdev.at/blog/three-way-handshake-bypassing-little-snitch/>
- LuLu product page and source —
  <https://objective-see.org/products/lulu>,
  <https://github.com/objective-see/LuLu/blob/master/LuLu/Extension/FilterDataProvider.m>,
  <https://github.com/objective-see/LuLu/blob/v4.5.7/LuLu/Extension/Rules.m>
- Vallum help —
  <https://help.vallumfirewall.com/>,
  <https://help.vallumfirewall.com/index.php?chapter=flows>,
  <https://help.vallumfirewall.com/index.php?chapter=ruleformat>,
  <https://help.vallumfirewall.com/index.php?chapter=installandupgrade>
- Murus manual and comparison —
  <https://murusfirewall.com/Documentation/Murus%20Manual.pdf>,
  <https://murusfirewall.com/comparison>
- socketfilterfw man page —
  <https://manp.gs/mac/8/socketfilterfw>; Apple firewall settings —
  <https://support.apple.com/guide/mac-help/change-firewall-settings-on-mac-mh11783/mac>

Background:

- pf on macOS: anchors, uid/group limits —
  <https://amikewilson.com/2023/09/11/notes-on-pfctl>,
  <https://danielcosenza.com/posts/mac-howto-pf-firewall-rules>,
  <https://www.machardening.com/en/blog/macos-firewall-pf>
- ALF block-all behaviour —
  <https://www.ssmacadmin.com/posts/2026-04-29-macos-firewall>; outbound
  coverage test — <https://outboundfirewall.com/guides/mac-firewall-settings>
- Local Network privacy as a Network Extension packet filter —
  <https://eclecticlight.co/2026/10/22/local-network-privacy-is-getting-better>
- Network Extension operational risk reports —
  <https://developer.apple.com/forums/tags/networkextension>
