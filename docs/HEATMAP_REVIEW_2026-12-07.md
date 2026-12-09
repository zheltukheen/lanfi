# Heatmap review and overhaul — 7 December 2026

Status: **audit; delivered in this pass** (see §6). Baseline: LanFi 5.11.0
(build 126). Scope: the survey heatmap from the sample grid to the drawn pixel
and the PDF report:

- `Services/SurveyHeatmap.swift` (request, grid, layer estimates)
- `Models/SurveyHeatLayer.swift` (layer catalogue and per-point values)
- `Services/HeatPalette.swift` (ramp, measured window, grid type)
- `Services/SurveyInterpolator.swift` (IDW and wall loss)
- `Models/SurveyAccessPoint.swift` (`SurveyPredictor`, antenna patterns)
- `Models/SurveyThroughputCurve.swift` (measured rate-vs-RSSI curve)
- `Models/SurveyRequirement.swift` (pass/fail judgement)
- `Views/SurveyPlanRenderer.swift` (Canvas drawing)
- `Views/SurveyLegendBar.swift` (legend)
- `Views/SurveyView.swift` (heatmap state and controls)
- `Services/SurveyReportExporter.swift` (PDF heatmap)

The question is not "what is missing from the survey" (that backlog lives in
`COMPETITOR_GAP_2026-11-26.md`); it is **whether the heatmap tells the truth,
whether every surface draws it the same way, and what a user can do with it.**

## 1. What exists today

Nine layers, one per heatmap pick: signal, noise floor, SNR, AP count,
interference, band, throughput, latency, issues.

- **Signal** is the only layer that works in both measured and predictive
  mode: measured uses IDW over the walk with wall/room attenuation, predictive
  uses free-space path loss from the placed APs (tx power, frequency from band
  and channel, antenna pattern and heading, walls, rooms, calibration).
- **Noise and SNR** are measured-only and interpolated without wall loss.
- **AP count and interference** are predictive-only, from the per-AP
  predictions at a cell.
- **Band** is categorical: the strongest predicted AP's band, or the nearest
  survey point's band.
- **Throughput** is measured (interpolated measured downloads) or, in
  predictive mode, read from a measured Mbps-vs-RSSI curve that refuses to
  extrapolate outside what the walk covered.
- **Latency** is measured-only and interpolated without wall loss.
- **Issues** is a binary nearest-point layer judged by the survey requirement.
- The grid is memoised by a string key; the view builds it off the main thread
  and draws it through `SurveyPlanRenderer`; the legend is a separate strip;
  the PDF report draws its own signal-only heatmap.

Tests: `SurveyHeatmapTests`, `SurveyHeatLayerTests`, `HeatPaletteTests`,
`SurveyInterpolatorTests`, `SurveyPredictorTests`, `SurveyThroughputCurveTests`,
`SurveyValidationTests`, `SurveyReportTests`.

## 2. What NetSpot does (the reference)

From the vendor's public pages (<https://www.netspotapp.com/> and
`/features.html`, read 7 December 2026, NetSpot 6.0):

- **20+ heatmap visualisations.** Passive: signal level, secondary signal
  level, SNR, noise level, quantity of access points, signal-to-interference
  ratio, frequency-band coverage, PHY-mode coverage. Active: throughput
  (iPerf 3 or a custom speed-test server), upload/download speed, wireless
  transmit rate, iPerf upload/download and jitter.
- **Hybrid surveys**: active and passive measurements in one walk.
- **Multi-level projects** with zones for floors/areas and **zone variations**
  (snapshots) for comparing configurations.
- **Survey configuration** matters as much as the layers: detection proximity
  for APs, AP indicator detail, SSID/BSSID grouping, a range guessed from the
  area type, a visible boundary of the actually surveyed area, and per-band,
  AP-by-AP reports.
- **Export**: the active visualisation to PDF, heatmaps as PNG, a report
  builder, optionally only the surveyed part of the map, CSV for all data,
  BSSID aliases import/export.
- Planning previews coverage in real time and reports 2.4/5/6 GHz separately.

Conclusion for LanFi: the layer *set* is already respectable (LanFi has nine
against NetSpot's twenty, and the missing ones are mostly active-test metrics),
but NetSpot treats the heatmap as a **presentation system** with a readable
legend, a controllable range, an export of exactly what is on screen, and a
report that shows the same thing as the app. LanFi's weakest area is that last
sentence, not the number of layers.

## 3. Defects

Severity: **critical** = the map lies about good/bad; **high** = a user cannot
trust the output or the report disagrees with the screen; **medium** = visible
inconsistency; **low** = polish or a documented limit.

### H1. The colour ramp points the wrong way for "lower is better" layers (critical)

`HeatPalette.rgb` maps a low value to red and a high value to green. That is
right for signal, SNR, throughput, AP count (more APs is more coverage) and
interference (a high SIR is good). It is **wrong** for:

- **noise floor** — a quiet −95 dBm floor paints red, a noisy −45 dBm floor
  paints green;
- **latency** — 10 ms paints red, 400 ms paints green;
- **issues** — a passing point (0) paints red, a failing point (1) paints
  green.

The legend makes it worse: its gradient is always red → green, regardless of
the layer, so it agrees with the map only by accident.

**Fix.** Give each layer a `higherIsBetter` semantic, reverse the ramp (and the
legend gradient) for the false ones, and paint the issues layer with explicit
pass/issue swatches rather than a continuous ramp.

### H2. The grid cache key omits inputs the grid depends on (high)

`SurveyHeatmapRequest.key` appends `s:id:x:y:rssi` per sample. It ignores
`noiseDbm`, `band`, `downloadMbps` and `latencyMilliseconds`, so measuring a
point again, importing a walk that added noise floors, or changing a point's
band leaves the old grid on screen. For APs it appends id/x/y/band/channel/tx
power but not `pattern` or `headingDegrees`, so rotating a directional antenna
does not repaint. `apCountThresholdDbm` is also absent.

`SurveyThroughputCurve.signature` has the same class of hole: it carries the
buckets and band but not `pairCount`, `rssiRange` or `spreadDb`, so a curve that
changes from refused to usable with identical buckets is not recognised.

**Fix.** Include every field a layer reads (a small `fingerprint` per value
type), and test that each one changes the key.

### H3. The measured window can be set by extrapolated cells, and non-dBm layers fall back to the dBm ramp (high)

`SurveyView` builds the scale from `built.cells.compactMap { $0 }`:
`HeatPalette.measured(...)`. Two problems:

1. The grid contains IDW extrapolation. With wall attenuation a far cell can
   read below every measured point, so the window can be wider than the data.
   The window should come from the measured sample values, not from the
   interpolated field.
2. `HeatPalette.measured` returns `.standard` (−90…−40 dBm) when it has fewer
   than four values. For latency that window is meaningless: a 20 ms reading
   lands at the green end, a 100 ms reading also lands at the green end, and a
   2000 ms reading is merely clamped. Throughput and SNR share the flaw.

**Fix.** Resolve the scale per layer: fixed scale where the layer has one,
otherwise a measured window from the layer's own sample values, otherwise a
layer-specific fallback (`snr` 0…40 dB, `throughput` 0…1000 Mbps, `latency`
0…200 ms, signal/noise the dBm range). Never hand a non-dBm layer to the dBm
ramp.

### H4. The PDF report is a different heatmap from the screen (high)

`SurveyReportView` draws its own signal-only heatmap. It ignores the selected
layer, the legend, the measured scale and the confidence fade; its legend is the
fixed text `-90 dBm (red) → -40 dBm (green)`; its predictive path passes only
`planWidthMeters` to `SurveyPredictor` (so a stretched plan gets the wrong Y
distance); it has no unmeasured grey, no cutouts and no requirement rings.
Worse, it chooses predictive whenever any AP exists, even if the user has a
measured walk and is looking at measured heat.

**Fix.** Export the layer that is on screen (pass it and the requirement into
the exporter), build the grid with the same `SurveyHeatmapRequest`, apply the
same confidence rule, clip cutouts, draw the requirement rings, and print a
legend that matches the scale and the layer. Keep the report's AppKit drawing,
but stop it from owning a second definition of the heatmap.

### H5. The confidence falloff does not match its documentation (low)

`SurveyPlanRenderer.heatConfidence` says it falls to zero "around eight metres
away" and divides by `5`. The value is a product decision (NetSpot exposes a
detection proximity), but the comment and the code must agree and the same rule
must apply in the report.

**Fix.** One named constant and one shared pure function, used by both
surfaces; document the chosen radius.

### H6. The right and bottom edges can be left unpainted (medium)

`columns = Int(sheet.width / cell)` truncates. The renderer then draws
`cell`-wide rectangles, so a sheet 1001 pt wide with a 6 pt cell loses the last
5 pt column (and the same at the bottom). The grid resolution and the drawn
geometry are also allowed to disagree, which makes any later change to the
renderer subtly wrong.

**Fix.** Draw each cell as `rect.width / columns` × `rect.height / rows`, so
the grid always fills the plan exactly.

### H7. Empty layers give no explanation (medium)

In predictive mode, noise/SNR/throughput/latency/issues produce no cells, and
the renderer's `showUnmeasured` is false in predictive mode, so the plan is
simply blank. In measured mode, AP count and interference are blank. The legend
still says "from survey points" or "from placed APs" without saying that the
layer cannot be computed. `issues` without a requirement is the one case that
has a hint.

**Fix.** A per-layer availability state (`available`, `needsRequirement`,
`needsPlacedAPs`, `needsWalkMeasurements`, `needsPredictiveMode`) that disables
or annotates the layer and prints one sentence in the legend.

### H8. The legend is a static picture of a dynamic scale (medium)

- The gradient is a fixed four-colour strip, not the palette actually used.
- The wall note "walls/rooms -8 dB" prints for every layer, including noise,
  SNR, throughput, latency, band and issues, where walls are not applied, and
  the "-8 dB" is only the default wall preset.
- `issues` prints `0` and `1` as if they were a measurement.
- The band swatches are the only categorical legend; the binary issue layer has
  no equivalent.

**Fix.** Build the legend from the layer's presentation: ramp stops from
`HeatPalette` in the correct direction, swatches for categorical/binary layers,
the unit only where one exists, the wall note only when wall loss applies, and
the active requirement summary for issues.

### H9. Predictive signal silently falls back to measured interpolation (medium)

In `SurveyHeatmapRequest.estimate`, `.signal` predicts only when
`predictiveMode && !accessPoints.isEmpty`; otherwise it falls through to the
measured walk. Every other predictive layer returns nil when it cannot predict.
A user in predictive mode with no placed APs sees a measured heatmap and may
believe it is a prediction.

**Fix.** In predictive mode, signal is either predicted or empty (with the
availability hint), never the measured walk.

### H10. The heatmap cannot be hidden or faded (medium, feature)

NetSpot lets the user control what is drawn over the plan. LanFi always draws
the heat at a fixed 46 % opacity (42 % predicted), with no toggle and no
opacity control. A dense heatmap can hide the floor plan and the sample dots.

**Fix.** A visibility toggle and an opacity control, persisted with the other
survey display settings.

### H11. Sample dots do not follow the layer's own semantics (low)

`drawSample` colours every dot with the current layer's ramp, but for layers the
point did not measure it draws a neutral dot of the same size, and the binary
issue layer draws a dot whose colour now depends on the requirement. There is
no visual distinction between "measured, no issue" and "not measured".

**Fix.** Draw a filled dot for a measured value, a hollow small dot for a
missing one, and the requirement ring for a failing point.

### H12. Prediction details are inconsistent with the plan geometry (low)

- `SurveyPredictor.frequencyMHz` computes 2.4 GHz as `2400 + channel × 5`;
  channel 1 is 2412 MHz, so the model is 7 MHz low (and channel 14 is a special
  case). The effect on FSPL is tiny but the formula is simply wrong.
- `SurveyPredictor.estimate3D` passes `planHeightMeters: planWidthMeters` to
  the antenna-loss calculation, so a stretched multi-floor plan computes the
  bearing with the wrong Y scale.

**Fix.** Correct the frequency mapping; give `estimate3D` both plan scales (or
document why it has only one).

### H13. The aggregate heatmap cache is dead code in the app (low)

`HeatGridCache` (the class) is now used only by its tests; the app uses the
nested `HeatGridCache.Grid` value and builds grids through
`SurveyHeatmapRequest`. Either the report should use the cache, or the class
should go and `Grid` should become a top-level value type.

**Fix.** Move `Grid` out (e.g. `SurveyHeatGrid`) and delete the unused cache,
or use it in the report path. No third option.

### H14. Test coverage does not pin the properties that were wrong (high)

There is no test for:

- ramp direction per layer (noise, latency, issues);
- the cache key changing with each sample field and antenna field;
- the measured scale on a non-dBm layer with few points;
- the report's layer choice or legend;
- cell geometry filling the plan;
- the confidence rule;
- the availability states.

**Fix.** Add these as pure tests. The existing tests are good at the grid maths
(`SurveyHeatLayerTests`), the palette endpoints (`HeatPaletteTests`) and the
throughput curve; the missing ones are exactly the classes of bug above.

## 4. What to build in this pass

Ordered by value, all software-only:

1. **Layer semantics** (`SurveyHeatLayer`): `higherIsBetter`, `appliesWallLoss`,
   `legendStyle` (ramp / band swatches / pass-issue), `fallbackScale`,
   `availability(context)`.
2. **Scale resolution** (`SurveyHeatScale`): one pure function returning the
   scale for a layer from sample values, predicted cells and fixed windows.
3. **Ramp direction** (`HeatPalette.rgb(..., reversed:)` and the legend stops).
4. **Complete fingerprints** for the request and the throughput curve.
5. **Shared presentation** (`SurveyHeatPresentation`): legend title, unit,
   gradient stops or swatches, hint, wall note, requirement note. Used by the
   legend, the report and the tests.
6. **Renderer geometry and confidence**: stretched cells, one shared
   confidence constant.
7. **Report parity**: layer, requirement, scale, confidence, cutouts, rings and
   a matching legend; hybrid surveys keep the chosen mode.
8. **UI controls**: show/hide heatmap, opacity, disabled layers with a reason.
9. **PNG export** of the current heatmap (the active visualisation, as NetSpot
   does), via `ImageRenderer` over the same renderer.
10. **Tests** for every item above, plus the existing suites kept green.

## 5. Deliberately not in this pass (future)

- ~~The remaining active-test layers (upload, jitter, transmit rate, secondary
  signal).~~ Upload, jitter, transmit rate and PHY mode shipped on 2026-12-08;
  secondary signal shipped on 2026-12-09 as a measured layer.
- Zone variations/snapshots: worth doing, but a project-model change rather
  than heatmap correctness. Manual range editing shipped on 2026-12-08.
- A configurable detection proximity: the radius becomes one constant now so
  it can become a setting later without touching the renderers.
- Report builder and CSV export of every layer: the PDF already carries the
  data; the builder is a separate design.
- Multi-band heatmaps side by side (NetSpot reports 2.4/5/6 separately): the
  data exists (per-sample band), the comparison UI does not.

## 6. Delivered 2026-12-07

- **H1** `SurveyHeatLayer.higherIsBetter` drives `HeatPalette.rgb(..., reversed:)`
  and the legend gradient, so noise, latency and issues now read red = bad,
  green = good. The issue layer uses pass/issue swatches instead of a ramp.
- **H2** The request key carries every sample field a layer reads (RSSI, noise,
  band, download, latency), the antenna pattern and heading, the AP-count
  threshold, and the throughput curve's pair count, range, spread and refusal.
- **H3** `SurveyHeatLayer.scale(from:)` resolves a fixed window, a measured
  window in the layer's own unit, a centred window for a handful of non-dBm
  readings, or a layer fallback. A latency reading can no longer land on the
  dBm ramp.
- **H4** `SurveyReportExporter` now receives the layer and the measured /
  predictive mode, builds its grid with `SurveyHeatmapRequest`, resolves the
  same scale, applies the same confidence fade, skips cutouts, draws the
  requirement rings, uses both plan scales for prediction, and prints a legend
  that matches the layer. A hybrid survey keeps the mode the user chose.
- **H5** `SurveyHeatConfidence` is one constant and one function used by the
  plan, the report and the export; the radius is 5 m and the comment says so.
- **H6** `SurveyHeatGeometry` maps the grid onto the rect; cells stretch to the
  right and bottom edges instead of leaving a strip.
- **H7** `SurveyHeatAvailability` explains an empty layer: needs survey points,
  a placed AP, measured mode, predictive mode, or a requirement.
- **H8** The legend is built from the layer: ramp direction from the palette,
  band swatches, pass/issue swatches, the wall note only where wall loss is
  applied, the requirement summary for issues, and the availability hint.
- **H9** Predictive signal no longer falls back to the measured walk when no AP
  is placed.
- **H10** Heatmap visibility and opacity are controls in the legend and are
  persisted in `SurveySettings` (`showsHeatmap`, `heatmapOpacity`).
- **H11** A sample dot is filled when the layer measured it and hollow when it
  did not.
- **H12** 2.4 GHz frequency uses the real channel plan (1 = 2412 MHz, 14 =
  2484 MHz), and the 3D predictor takes the plan height for antenna bearings.
- **H13** `HeatGridCache` is gone; `SurveyHeatGrid` is a plain value and its
  two cache tests are removed with it.
- **H14** New tests cover ramp direction, wall-loss semantics, legend styles,
  scale fallbacks, availability, key completeness, predictive signal, cell
  geometry, confidence in both plan axes, reversed palette stops, window
  centring, curve signatures and the channel plan.
- **New:** “Export Heatmap PNG…” writes the active layer as a 1600 pt-wide PNG
  through `ImageRenderer`, with the same renderer and scale as the plan.
- **New:** the detection radius is a persisted survey setting (2, 5, 8 or
  12 m), and a predictive plan with several APs can be read AP by AP.
- **New:** a PHY-mode layer (a category per 802.11 generation, recorded with the
  sample and painted from the nearest point), and the Points list now colours
  its rows by the selected layer rather than always by RSSI.
- **Zoom (2026-12-08):** the plan no longer scales the whole overlay. A pure
  `SurveyPlanViewport` maps the sheet through zoom and pan; the renderer draws
  geometry in that rect while strokes, dots, labels and AP badges keep their
  screen size. Clicks and walk samples go back through the inverse transform,
  the plan is centred in its pane, and the heat grid is rebuilt at the zoomed
  resolution (capped at two million cells) so zooming in adds detail rather
  than stretching the same blocks. `SurveyPlanViewportTests` pin the transform,
  the inverse and the pan clamp.
- **SVG export (2026-12-08):** `SurveySVGExporter` writes the plan as separate
  vector groups (heat, rooms, cutouts, walls, APs, samples, requirement rings,
  legend) with the floor plan embedded as a PNG data URI. It shares the layer
  colour semantics and the legend with the screen, and `SurveySVGExporterTests`
  checks well-formed XML, the groups, the data URI, the rings and the reversed
  issue ramp.
- **Manual range (2026-12-08):** a per-layer window is stored in
  `SurveySettings.heatmapRanges` (JSON in one key), edited from a popover on the
  legend and applied to the plan, the dots, the PDF, the PNG and the SVG.
- **Upload, responsiveness, jitter and band scope (2026-12-08):** the
  networkQuality upload rate and round trips per minute, plus the jitter of
  five gateway pings, are stored on the point and painted as their own measured
  layers, and the heatmap
  can be narrowed to 2.4, 5 or 6 GHz while the lists and the verdict keep the
  whole walk. `SurveyBandScopeTests` pin the scope matching, and the layer
  tests cover the upload readings and their measured-only availability.
- **Band comparison and zone variations (2026-12-08):** a sheet draws the walk
  as three per-band heatmaps with per-band counts, averages and ranges
  (`SurveyBandComparison`, `SurveyBandComparisonTests`), and named survey
  variations (up to 50) can be saved, diffed against the current floor and
  restored (`Models/SurveySnapshot.swift`, `SurveySnapshotStore`,
  `SurveySnapshotsView`, `SurveySnapshotTests`).
- **Colour-blind-safe ramp (2026-12-08):** the heat ramp follows the app's
  existing accessibility palette flag: red–green becomes a cividis-like
  blue–grey–yellow ramp with monotonic luminance, everywhere the palette is
  used. `HeatPaletteTests` pins the monotonic lightness and that the ramp
  actually changes.
- **Self-review of the earlier G35/G9 work** found and fixed three defects: a
  latency threshold could mark a skipped probe as failed (and could add a
  second failure to an already failing run), an email address containing a line
  break passed validation, and a centred window around two small latency or
  throughput values could go negative. Each has a test now.

- **Secondary signal (2026-12-09):** the strongest other BSSID heard at a
  point is stored with the sample and painted as its own dBm layer, so the
  second radio a client could roam to is visible without spoiling the serving
  level. It is measured-only, interpolated without wall loss, exported and
  imported with the CSV, and covered by `SurveyHeatLayerTests`,
  `SurveyHeatmapTests` and the CSV round-trip.

- **Co-channel layer (2026-12-09):** each point now stores how many other
  BSSIDs the scan heard on the serving radio's own channel at or above -82 dBm
  (`SurveySample.coChannelNeighbors`, threshold `SurveyHeatLayer.coChannelThresholdDbm`).
  The "Co-channel" layer paints that count from the nearest point, because a
  count is not a field, and reverses the ramp: overlap is bad. Two radios on
  channel 36 share airtime even when both read -45 dBm, which the level map
  cannot show. Measured mode only, no wall loss, carried through the CSV and the
  grid key. This closes the last G9 residue item (a measured interference
  source).
- **Channel load (2026-12-09):** each point also stores an estimated airtime
  load on the serving channel (`SurveySample.channelUtilization`, percent).
  macOS exposes no airtime counter, so `SurveyChannelUtilization` models it:
  every neighbour the scan heard on that channel at or above -82 dBm adds a
  share that grows with its level, up to 25 % at -70 dBm, and the sum is capped
  at 100 %. It is written to the CSV (`channelUtilization`) and averaged into
  the Channels report, so a clean channel and a crowded one with the same RSSI
  no longer read alike. A point on an unknown channel stores nothing.
- **Per-channel report (2026-12-09):** each survey point now stores the channel
  the serving radio used, and Report ▸ Channels writes a plan page plus one
  appendix page: channel, band, points, average and weakest level, failures.
  A per-band average hides a busy 5 GHz channel, so this page answers which
  channel a building should prefer with measured points. Points from older
  walks have no channel and are counted in a footnote instead of being dropped
  silently. `SurveyChannelReport` is pure; `SurveyChannelReportTests` covers
  grouping order, averages, the unrecorded count, the failure rule and the two
  PDF pages.
- **Slab materials (2026-12-09):** the multi-floor sheet names the material of
  each floor's slab instead of offering bare numbers: Drywall 3, Wood 6,
  Concrete 15 and Metal deck 25 dB, plus Custom… for a hand-typed loss. The
  project stores both the name and the loss, a custom number clears the name,
  and a floor saved before materials existed still shows a name when its dB
  matches a preset. `SurveySlabMaterial` owns the table; `SurveySlabMaterialTests`
  pins the values, the match and both project formats.
- **Zones (2026-12-09):** named areas inside one floor (`SurveyZone`), drawn
  with the new Zone tool and named in a prompt when the outline is finished.
  Each zone reports the points inside it, the average and weakest level, its
  area in square metres and its own requirement verdict, so a floor that passes
  overall can still name the area that fails. The PDF verdict line prints
  "zones n/m pass"; zones carry no attenuation, because walls and rooms already
  own that. Covered by `SurveyZoneTests` (containment, area, per-zone verdict,
  project round-trip and an older file without the `zones` key).
- **Packet loss (2026-12-09):** the five gateway pings the measure action
  already runs now also record loss, painted as its own percent layer (lower is
  better) and carried through the CSV. It reuses the ping result, so a measured
  point gains a second active reading without a second network test.
- **AP-by-AP report (2026-12-09):** `SurveyAPReport` walks a 40 × 40 plan grid,
  asks the same `SurveyPredictor` the map uses, and attributes each cell to the
  strongest radio at or above −70 dBm. The plan PDF menu now has "AP by AP":
  the plan page plus one appendix page listing every placed AP with its band,
  channel, tx power, the share of the plan it wins and the mean level in those
  cells. An AP that wins nothing keeps a row with zero coverage, because a
  missing row would hide a misplaced radio. Covered by `SurveyAPReportTests`
  (even split, weak AP, cutouts, unnamed APs, the two-page PDF).

The remaining §5 items are now closed: manual range editing, upload, jitter,
transmit rate, PHY mode, secondary signal, zone variations, side-by-side
2.4/5/6 GHz comparison and the AP-by-AP report all ship. The configurable
detection radius already ships as `SurveySettings.heatmapRadiusMeters` (2–20 m,
shared by the plan, the PDF, the PNG and the SVG). The heatmap screens were
exercised by the headless UI smoke test, not by a human in a GUI session; the
new layer and the AP appendix were not clicked.
