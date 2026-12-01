#!/usr/bin/env bash
# Repeatable visual check: builds the Debug app and captures the screens the
# review docs reference in light and dark. Uses the in-app snapshot harness, so
# no Screen Recording permission is needed. `--demo` seeds deterministic
# fixtures (DemoData, Debug-only, never saved), so screenshots do not depend on
# Location access, the current radio or the reviewer's survey files.
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$(pwd)"

xcodegen generate
xcodebuild build \
  -project LanFi.xcodeproj \
  -scheme LanFi \
  -configuration Debug \
  -derivedDataPath build/DerivedData \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO >/dev/null

APP=build/DerivedData/Build/Products/Debug/LanFi.app
BIN=$APP/Contents/MacOS/LanFi
test -x "$BIN" || { echo "Missing app binary: $BIN" >&2; exit 1; }

# The bundle must be started through LaunchServices. Executing the binary
# directly no longer realizes the SwiftUI window scene on macOS 26+, so the
# in-app harness never runs and no PNG appears; `open -W` waits for the app to
# exit after it wrote its capture. `-n` keeps each capture in its own instance
# and `-g` keeps it in the background so a review run does not steal focus.
run_app() {
  open -g -W -n "$APP" --args "$@"
}

# LaunchServices sets the app's working directory to `/`, so capture paths must
# be absolute. The target is removed first: a failed capture then fails here
# instead of silently passing on the previous run's file.
capture_to() {
  local file="$1"
  shift
  rm -f "$file"
  run_app "$@"
  test -s "$file" || { echo "Snapshot missing: $file" >&2; exit 1; }
}

# Fixed launch arguments: skip onboarding, use seeded data, keep English UI so
# the help window and README read the same. The Material caveat is documented
# in docs/VISUAL_CHECK_2026-11.md.
BASE_ARGS=(-LanFi.hasCompletedFirstRun YES -AppleLanguages '(en)' -AppleLocale en_US --demo)

# Toolkit screens: "<file>:<tool id>" as passed to --tool.
TOOL_SHOTS=(
  "main:wifiAnalyzer"
  "client-analytics:clientAnalytics"
  "site-survey:siteSurvey"
  "open-connections:openConnections"
)

capture() {
  local theme="$1"
  local out="$2"
  mkdir -p "$out"

  local shot
  for shot in "${TOOL_SHOTS[@]}"; do
    local name="${shot%%:*}"
    capture_to "$ROOT/$out/$name.png" "${BASE_ARGS[@]}" --appearance "$theme" \
      --snapshot-toolkit "$ROOT/$out/$name.png" --tool "${shot##*:}" --delay 5
  done
  capture_to "$ROOT/$out/settings-general.png" "${BASE_ARGS[@]}" --appearance "$theme" \
    --snapshot-settings-page "$ROOT/$out/settings-general.png"
  capture_to "$ROOT/$out/survey-offscreen.png" "${BASE_ARGS[@]}" --appearance "$theme" \
    --snapshot-survey "$ROOT/$out/survey-offscreen.png"
  capture_to "$ROOT/$out/survey-map.png" "${BASE_ARGS[@]}" --appearance "$theme" \
    --snapshot-map "$ROOT/$out/survey-map.png"
}

# The top-level set stays the reference used by the docs; dark lives alongside.
capture light screenshots
capture dark screenshots/dark

# Accessibility variant of the settings page: colour-blind palette preview.
capture_to "$ROOT/screenshots/settings-colorblind.png" \
  "${BASE_ARGS[@]}" -LanFi.colorBlindSafe YES --appearance light \
  --snapshot-settings-page "$ROOT/screenshots/settings-colorblind.png"

# --- README and site gallery -------------------------------------------------
# 1180×760 points captures 2360×1520 pixels on a Retina Mac, matching the
# width/height attributes in site/index.html. Live probes (ping, port scan, DNS)
# fill the tools; uptime uses the seeded history.
GALLERY_SHOTS=(
  "lanfi-toolkit-ping:ping"
  "lanfi-toolkit-ports:portScan"
  "lanfi-toolkit-dns:dnsLookup"
  "lanfi-toolkit-uptime:uptimeMonitor"
)

to_webp() {
  local source="$1"
  local target="$2"
  if command -v cwebp >/dev/null 2>&1; then
    cwebp -quiet -q 82 "$source" -o "$target"
  elif command -v ffmpeg >/dev/null 2>&1; then
    ffmpeg -y -loglevel error -i "$source" -c:v libwebp -quality 82 "$target"
  else
    printf 'Gallery export needs cwebp or ffmpeg (brew install webp).\n' >&2
    exit 1
  fi
}

mkdir -p build/gallery docs/images site/assets
for shot in "${GALLERY_SHOTS[@]}"; do
  name="${shot%%:*}"
  tool="${shot##*:}"
  capture_to "$ROOT/build/gallery/$name.png" \
    "${BASE_ARGS[@]}" --appearance light --window-size 1180x760 \
    --snapshot-toolkit "$ROOT/build/gallery/$name.png" --tool "$tool" --run --delay 9
  to_webp "$ROOT/build/gallery/$name.png" "$ROOT/docs/images/$name.webp"
  cp "$ROOT/docs/images/$name.webp" "$ROOT/site/assets/$name.webp"
done

printf 'Visual check written to %s/screenshots (light, dark/, colour-blind)\n' "$ROOT"
printf 'Gallery written to docs/images and site/assets (%d images)\n' "${#GALLERY_SHOTS[@]}"
