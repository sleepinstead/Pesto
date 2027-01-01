#!/bin/bash
# Packages Hash.app into build/dist: a disk image, a zip and their SHA-256 checksums. docs/releasing.md has the steps.
#   scripts/package.sh [path/to/Hash.app]
# With HASH_SIGN_IDENTITY ("Developer ID Application: …") the copy in them is signed with the hardened runtime, and with
# notarization credentials too (scripts/notarize.sh) Apple's ticket is stapled to it.
set -euo pipefail
cd "$(dirname "$0")/.."
SOURCE="${1:-Hash.app}"
[ -d "$SOURCE" ] || { echo "No app at $SOURCE. Run scripts/build.sh first." >&2; exit 1; }
VERSION="$(plutil -extract CFBundleShortVersionString raw "$SOURCE/Contents/Info.plist")"
IDENTITY="${HASH_SIGN_IDENTITY:-}"
DIST=build/dist
NAME="Hash-$VERSION"
mkdir -p "$DIST"
WORK="$(mktemp -d "$PWD/build/package.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
mkdir "$WORK/image"
APP="$WORK/image/Hash.app"
cp -cRp "$SOURCE" "$APP"
# Files that were once downloaded here keep this Mac's mark of it, which is nobody else's business.
xattr -dr com.apple.quarantine "$APP"

sign() { codesign --force --sign "$IDENTITY" --timestamp --options runtime "$@"; }
if [ -n "$IDENTITY" ]; then
  FRAMEWORK="$APP/Contents/Frameworks/Hash Chromium.framework"
  VERSIONED="$FRAMEWORK/Versions/$(readlink "$FRAMEWORK/Versions/Current")"
  # From the inside out: a signature covers what it contains.
  for item in "$VERSIONED"/Libraries/*.dylib "$VERSIONED"/Helpers/*; do
    entitlements="$(scripts/helper-entitlements.sh "$item")"
    sign ${entitlements:+--entitlements "$entitlements"} "$item"
  done
  sign "$FRAMEWORK"
  sign --entitlements resources/Hash.entitlements "$APP"
  scripts/check-hardened-runtime.sh "$APP"
fi
codesign --verify --deep --strict "$APP"

ZIP="$DIST/$NAME.zip" DMG="$DIST/$NAME.dmg"
rm -f "$ZIP" "$DMG"
notarize=0
if [ -n "$IDENTITY" ] && [ -n "${NOTARY_KEYCHAIN_PROFILE:-}${NOTARY_API_KEY_PATH:-}${APPLE_ID:-}" ]; then notarize=1; fi
# ditto keeps the links and attributes a signature covers.
ditto -c -k --keepParent "$APP" "$ZIP"
if [ "$notarize" = 1 ]; then
  scripts/notarize.sh "$ZIP" "$APP"
  ditto -c -k --keepParent "$APP" "$ZIP"
fi

# The disk image: a writable one is laid out while it is mounted, then compressed.
[ ! -e /Volumes/Hash ] || { echo "A disk named Hash is open. Eject it first." >&2; exit 1; }
ln -s /Applications "$WORK/image/Applications"
cp resources/Hash.icns "$WORK/image/.VolumeIcon.icns"
hdiutil create -quiet -volname Hash -srcfolder "$WORK/image" -format UDRW -fs APFS "$WORK/Hash.dmg"
trap 'hdiutil detach -quiet -force /Volumes/Hash 2>/dev/null || true; rm -rf "$WORK"' EXIT
hdiutil attach -quiet -nobrowse -noautoopen -mountpoint /Volumes/Hash "$WORK/Hash.dmg"
swift scripts/dmg-layout.swift /Volumes/Hash
xcrun SetFile -a C /Volumes/Hash
rm -rf /Volumes/Hash/.fseventsd /Volumes/Hash/.Trashes
hdiutil detach -quiet /Volumes/Hash || { sleep 3; hdiutil detach -quiet -force /Volumes/Hash; }
hdiutil convert -quiet "$WORK/Hash.dmg" -format ULMO -o "$DMG"
if [ -n "$IDENTITY" ]; then codesign --force --sign "$IDENTITY" --timestamp "$DMG"; fi
if [ "$notarize" = 1 ]; then scripts/notarize.sh "$DMG"; fi

# What people get, opened as they get it: the app inside is whole and is this version.
hdiutil attach -quiet -nobrowse -noautoopen -readonly -mountpoint /Volumes/Hash "$DMG"
codesign --verify --deep --strict /Volumes/Hash/Hash.app
[ "$(plutil -extract CFBundleShortVersionString raw /Volumes/Hash/Hash.app/Contents/Info.plist)" = "$VERSION" ]
[ -z "$(xattr -lr /Volumes/Hash/Hash.app | grep com.apple.quarantine)" ]
[ "$(readlink /Volumes/Hash/Applications)" = /Applications ]
[ -s /Volumes/Hash/.DS_Store ]
[ -s /Volumes/Hash/.background.tiff ]
hdiutil detach -quiet /Volumes/Hash || { sleep 3; hdiutil detach -quiet -force /Volumes/Hash; }
(cd "$DIST" && shasum -a 256 "$NAME.dmg" "$NAME.zip" > SHA256SUMS.txt && cat SHA256SUMS.txt)
if [ -z "$IDENTITY" ]; then echo "Not signed with a Developer ID: macOS warns before it opens this copy on another Mac."; fi
