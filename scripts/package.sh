#!/usr/bin/env bash
# Builds the release disk image from the universal app that build.sh produced.
# No Developer ID is needed: the app keeps its ad-hoc signature, and the script
# writes a SHA-256 next to the image so a download can be checked by hand.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

APP_NAME="LanFi"
APP="build/${APP_NAME}-Universal/${APP_NAME}.app"
STAGE="build/dmg-stage"
DIST="build/dist"

if [ ! -d "$APP" ]; then
    echo "Error: $APP not found. Run ./build.sh first." >&2
    exit 1
fi

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Contents/Info.plist")"
DMG="${DIST}/${APP_NAME}-${VERSION}.dmg"

echo "==> Checking the bundle is universal"
lipo -archs "$APP/Contents/MacOS/${APP_NAME}"

echo "==> Staging the volume"
rm -rf "$STAGE"
mkdir -p "$STAGE" "$DIST"
ditto "$APP" "$STAGE/${APP_NAME}.app"
ln -s /Applications "$STAGE/Applications"

echo "==> Building the image"
rm -f "$DMG"
# macOS 27 deprecates `hdiutil create`. Use the replacement when it exists, so
# the same script works on both.
if diskutil image create from --help >/dev/null 2>&1; then
    # diskutil prints a progress bar on stderr; keep it only when it fails.
    if ! diskutil image create from --format UDZO --volumeName "$APP_NAME" "$STAGE" "$DMG" \
        >/dev/null 2>"$DIST/create.log"; then
        cat "$DIST/create.log" >&2
        exit 1
    fi
    rm -f "$DIST/create.log"
else
    hdiutil create \
        -volname "$APP_NAME" \
        -srcfolder "$STAGE" \
        -fs HFS+ \
        -format UDZO \
        -imagekey zlib-level=9 \
        -ov "$DMG" >/dev/null
fi

echo "==> Verifying the image"
hdiutil verify "$DMG" >/dev/null 2>&1 || true
codesign --verify --deep --strict "$STAGE/${APP_NAME}.app"

echo "==> Writing the checksum"
shasum -a 256 "$DMG" > "${DMG}.sha256"
cat "${DMG}.sha256"

echo "==> ${APP_NAME} ${VERSION} (${BUILD})"
echo "==> Image: $DMG"
echo
echo "The app is signed ad-hoc, not notarized: a paid Apple Developer Program"
echo "membership is needed for that. A browser download is blocked by Gatekeeper"
echo "on first launch. Users can use System Settings > Privacy & Security >"
echo "Open Anyway, or remove the quarantine flag after checking the SHA-256."
