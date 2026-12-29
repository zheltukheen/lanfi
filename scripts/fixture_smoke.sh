#!/usr/bin/env bash
# Run the fixture pass on an already built Debug binary, outside the quick smoke.
set -euo pipefail
cd "$(dirname "$0")/.."
bin="${1:-build/DerivedData/Build/Products/Debug/LanFi.app/Contents/MacOS/LanFi}"
out="${2:-build/fixture-smoke}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
sha="${LANFI_FIXTURE_SHA:-}"
if [[ -z "$sha" ]]; then
    sha="$(git rev-parse HEAD)"
    if [[ -n "$(git status --porcelain)" ]]; then sha="$sha-dirty"; fi
fi
for scenario in ru-light-min en-light-standard de-dark-wide fr-light es-light ja-light zh-Hans-light; do
    extra=(--all)
    case "$scenario" in
        ru-light-min) language=ru; locale=ru_RU; width=1280; theme=light ;;
        en-light-standard) language=en; locale=en_US; width=1440; theme=light ;;
        de-dark-wide) language=de; locale=de_DE; width=1700; theme=dark ;;
        fr-light) language=fr; locale=fr_FR; width=1280; theme=light; extra=(--dialogs-only) ;;
        es-light) language=es; locale=es_ES; width=1280; theme=light; extra=(--dialogs-only) ;;
        ja-light) language=ja; locale=ja_JP; width=1280; theme=light; extra=(--dialogs-only) ;;
        zh-Hans-light) language=zh-Hans; locale=zh_CN; width=1280; theme=light; extra=(--dialogs-only) ;;
    esac
    mkdir -p "$out/$scenario"
    LANFI_FIXTURE_SHA="$sha" LANFI_FIXTURE_WIDTH="$width" LANFI_UI_PREVIEWS="$out/$scenario" \
        "$bin" --fixture-smoke --demo "${extra[@]}" --appearance "$theme" -AppleLanguages "($language)" \
        -AppleLocale "$locale" >"$out/$scenario.json"
done
