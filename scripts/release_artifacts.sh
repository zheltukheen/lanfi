#!/usr/bin/env bash
# Build every release asset locally, sign the appcast and leave a snapshot in
# release/ so a build can be audited offline. release/ is a generated, git-ignored
# directory: the published assets live in GitHub Releases, produced from a v* tag
# by .github/workflows/release.yml.
#
# Usage: ./scripts/release_artifacts.sh [version] [--skip-build]
#
# Environment:
#   SPARKLE_ACCOUNT          Keychain account holding the EdDSA key
#                            (default: ru.zheltukheen.wifa)
#   SPARKLE_PRIVATE_KEY_FILE Path to an exported EdDSA private key instead of
#                            the Keychain (wins over SPARKLE_ACCOUNT)
#   SIGN_UPDATE              Path to Sparkle's sign_update tool
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

VERSION=""
SKIP_BUILD=0

usage() {
    cat >&2 <<'EOF'
Usage: ./scripts/release_artifacts.sh [version] [--skip-build]

  <version>      SemVer without the leading "v" (default: project.yml)
  --skip-build   Reuse build/LanFi-Universal/LanFi.app from ./build.sh

Writes only into build/dist and the git-ignored release/ snapshot.
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --skip-build) SKIP_BUILD=1 ;;
        -h|--help) usage; exit 0 ;;
        -*) echo "Unknown option $1" >&2; usage; exit 1 ;;
        *)
            if [ -n "$VERSION" ]; then
                echo "Unexpected argument $1" >&2
                usage
                exit 1
            fi
            VERSION="$1"
            ;;
    esac
    shift
done

if [ -z "$VERSION" ]; then
    VERSION="$(awk '/^[[:space:]]*MARKETING_VERSION:/ {gsub(/"/, "", $2); print $2; exit}' project.yml)"
fi
BUILD="$(awk '/^[[:space:]]*CURRENT_PROJECT_VERSION:/ {gsub(/"/, "", $2); print $2; exit}' project.yml)"
APP="build/LanFi-Universal/LanFi.app"
DIST="build/dist"
STABLE="$DIST/stable"
RELEASE_DIR="release"

test -n "$VERSION" || { echo "Could not read MARKETING_VERSION" >&2; exit 1; }
echo "==> LanFi ${VERSION} (${BUILD})"

if [ ! -d "LanFi.xcodeproj" ]; then
    xcodegen generate
fi

if [ "$SKIP_BUILD" = "1" ]; then
    test -d "$APP" || {
        echo "--skip-build was passed but $APP does not exist; run ./build.sh first" >&2
        exit 1
    }
else
    ./build.sh
fi

echo "==> Packaging app"
rm -rf "$DIST" "$RELEASE_DIR"
mkdir -p "$DIST" "$STABLE" "$RELEASE_DIR"

ditto -c -k --sequesterRsrc --keepParent "$APP" "$DIST/LanFi-${VERSION}.zip"

# The disk image is a folder, not an installer: LanFi.app, an Applications
# shortcut to drag it into, and two read-me files that explain how to open an
# unsigned build. The window layout is set through Finder once the read-write
# image is mounted; if that fails (headless runner, no Finder) the plain folder
# layout is still correct.
mkdir -p "$DIST/dmg"
cp -R "$APP" "$DIST/dmg/"
ln -s /Applications "$DIST/dmg/Applications"
cp packaging/dmg/read-me-en.html "$DIST/dmg/Read me (English).html"
cp packaging/dmg/read-me-ru.html "$DIST/dmg/Прочтите меня (Русский).html"

DMG_RW="$DIST/LanFi-${VERSION}-rw.dmg"
DMG_OUT="$DIST/LanFi-${VERSION}.dmg"
hdiutil create \
    -volname "LanFi ${VERSION}" \
    -srcfolder "$DIST/dmg" \
    -ov -format UDRW \
    "$DMG_RW" >/dev/null

MOUNT_DIR="$(hdiutil attach "$DMG_RW" -nobrowse -readwrite -mountpoint "$DIST/dmg-mount" 2>/dev/null && echo "$DIST/dmg-mount" || true)"
if [ -n "$MOUNT_DIR" ]; then
    hdiutil detach "$MOUNT_DIR" >/dev/null 2>&1 || true
    hdiutil attach "$DMG_RW" -nobrowse -readwrite -noautoopen -mountpoint "$MOUNT_DIR" >/dev/null 2>&1 || true
    osascript <<APPLESCRIPT >/dev/null 2>&1 || echo "warning: could not set the Finder layout (headless?)" >&2
tell application "Finder"
    tell disk "LanFi ${VERSION}"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {200, 160, 860, 560}
        set viewOptions to the icon view options of container window
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 96
        set position of item "LanFi.app" of container window to {170, 200}
        set position of item "Applications" of container window to {470, 200}
        set position of item "Read me (English).html" of container window to {170, 350}
        set position of item "Прочтите меня (Русский).html" of container window to {470, 350}
        close
    end tell
end tell
APPLESCRIPT
    sync
    hdiutil detach "$MOUNT_DIR" >/dev/null 2>&1 || true
fi
hdiutil convert "$DMG_RW" -format UDZO -o "$DMG_OUT" >/dev/null
rm -f "$DMG_RW"

echo "==> Building universal CLI"
xcodebuild build \
    -project LanFi.xcodeproj \
    -scheme lanfi-cli \
    -configuration Release \
    -derivedDataPath build/DerivedData \
    ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
    CODE_SIGNING_ALLOWED=NO \
    -quiet
CLI="$(find build/DerivedData/Build/Products/Release -maxdepth 1 -name lanfi-cli -type f | head -1)"
test -n "$CLI" || { echo "lanfi-cli was not built" >&2; exit 1; }
ARCHS_FOUND="$(lipo -archs "$CLI")"
echo "$ARCHS_FOUND" | grep -q arm64 || { echo "lanfi-cli has no arm64 slice" >&2; exit 1; }
echo "$ARCHS_FOUND" | grep -q x86_64 || { echo "lanfi-cli has no x86_64 slice" >&2; exit 1; }
"$CLI" help >/dev/null
lipo -archs "$CLI"
mkdir -p "$DIST/cli"
cp "$CLI" "$DIST/cli/lanfi-cli"
(cd "$DIST" && zip -q "LanFi-CLI-${VERSION}.zip" cli/lanfi-cli)

echo "==> Stable names"
cp "$DIST/LanFi-${VERSION}.zip" "$STABLE/LanFi.zip"
cp "$DIST/LanFi-${VERSION}.dmg" "$STABLE/LanFi.dmg"
cp "$DIST/LanFi-CLI-${VERSION}.zip" "$STABLE/LanFi-CLI.zip"
(cd "$STABLE" && shasum -a 256 LanFi.dmg LanFi.zip LanFi-CLI.zip >LanFi.sha256)
printf '%s\n' "$VERSION" >"$STABLE/LanFi.version"

echo "==> Homebrew cask"
DMG_SHA="$(shasum -a 256 "$STABLE/LanFi.dmg" | awk '{print $1}')"
if [ -x scripts/update_cask.sh ] && [ -f Casks/lanfi.rb ]; then
    ./scripts/update_cask.sh "$VERSION" "$DMG_SHA"
fi

echo "==> Release notes"
python3 scripts/release_notes.py "$VERSION"

echo "==> Appcast"
SIGN_UPDATE="${SIGN_UPDATE:-}"
if [ -z "$SIGN_UPDATE" ]; then
    for candidate in "$HOME"/Library/Developer/Xcode/DerivedData/*/SourcePackages/artifacts/sparkle/Sparkle/bin/sign_update; do
        if [ -x "$candidate" ]; then
            SIGN_UPDATE="$candidate"
            break
        fi
    done
fi
if [ -z "$SIGN_UPDATE" ] || [ ! -x "$SIGN_UPDATE" ]; then
    echo "Sparkle sign_update not found; downloading Sparkle 2.10.1" >&2
    curl -sSL --max-time 180 \
        "https://github.com/sparkle-project/Sparkle/releases/download/2.10.1/Sparkle-2.10.1.tar.xz" \
        -o "$DIST/Sparkle.tar.xz"
    mkdir -p "$DIST/sparkle"
    tar -xf "$DIST/Sparkle.tar.xz" -C "$DIST/sparkle"
    SIGN_UPDATE="$DIST/sparkle/bin/sign_update"
fi

SIGN_ARGS=(-p)
if [ -n "${SPARKLE_PRIVATE_KEY_FILE:-}" ]; then
    SIGN_ARGS+=(--ed-key-file "$SPARKLE_PRIVATE_KEY_FILE")
else
    SIGN_ARGS+=(--account "${SPARKLE_ACCOUNT:-ru.zheltukheen.wifa}")
fi
SIGNATURE="$("$SIGN_UPDATE" "${SIGN_ARGS[@]}" "$STABLE/LanFi.zip")"
LENGTH="$(stat -f%z "$STABLE/LanFi.zip")"

python3 scripts/make_appcast.py \
    --version "$VERSION" \
    --build "$BUILD" \
    --url "https://github.com/zheltukheen/lanfi/releases/download/v${VERSION}/LanFi.zip" \
    --signature "$SIGNATURE" \
    --length "$LENGTH" \
    --notes release_notes.md \
    --output "$DIST/appcast.xml"
cp "$DIST/appcast.xml" "$STABLE/appcast.xml"

echo "==> Copying into $RELEASE_DIR/"
for name in appcast.xml LanFi.dmg LanFi.zip LanFi-CLI.zip LanFi.sha256 LanFi.version; do
    cp "$STABLE/$name" "$RELEASE_DIR/$name"
done
cp release_notes.md "$RELEASE_DIR/release-notes.md"

echo "==> Artifacts"
ls -lh "$RELEASE_DIR"
cat "$RELEASE_DIR/LanFi.version"

echo "==> $RELEASE_DIR/ is git-ignored; see .github/workflows/release.yml for the published assets"
