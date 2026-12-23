#!/bin/bash
# Builds Pesto.app on the prebuilt engine and puts it in the project's root.
#   scripts/build.sh            optimised, as it ships
#   scripts/build.sh debug      faster to build; the view tests in Tests/harnesses link to its objects
#   scripts/build.sh … --stage  leaves the app in its build folder and prints the path (last line)
# PESTO_VERSION overrides the VERSION file. PESTO_GOOGLE_API_KEY turns on Safe Browsing (docs/releasing.md).
set -euo pipefail
cd "$(dirname "$0")/.."
CONFIG=release STAGE_ONLY=0
for arg in "$@"; do
  case "$arg" in
    debug|release) CONFIG="$arg" ;;
    --stage) STAGE_ONLY=1 ;;
    *) echo "usage: scripts/build.sh [debug|release] [--stage]" >&2; exit 2 ;;
  esac
done
VERSION="${PESTO_VERSION:-$(cat VERSION)}"
if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then echo "Not a version: $VERSION" >&2; exit 2; fi
export PESTO_ENGINE_FRAMEWORKS="${PESTO_ENGINE_FRAMEWORKS:-$PWD/vendor/engine}"
ENGINE="$PESTO_ENGINE_FRAMEWORKS/Pesto Browser.framework"
[ -x "$ENGINE/Pesto Browser" ] || scripts/fetch-engine.sh
source scripts/swift-sdk-args.sh
STAGE="$(mktemp -d "$PWD/build/compat-XXXXXXXX")"
# The translated sources and their objects stay here between builds, so only what changed is compiled again.
WORK="$PWD/build/existing"
echo "$STAGE"
mkdir -p "$STAGE/Packages/PestoCore/Sources" "$WORK"
cp -cRp Packages/PestoCore/Sources/PestoCore "$STAGE/Packages/PestoCore/Sources/"
cp -cRp Sources Package.swift "$STAGE/"
ln -sfn "$PWD/vendor" "$WORK/vendor"
# The prebuilt engine's names are three letters long where the sources have five: PstBrowser for PestoBrowser.
python3 - "$STAGE" <<'PY'
import pathlib,re,sys
root=pathlib.Path(sys.argv[1])
header=root/'Sources/PestoEngine/include/PestoEngine.h'
pattern=r'\bPesto[A-Z]\w*'
names=set(re.findall(pattern,header.read_text()))-{'PestoEngine','PestoCore','PestoBrowserApplication'}
for base in [root/'Sources',root/'Packages']:
    for p in base.rglob('*'):
        if p.suffix not in {'.swift','.h','.m'}: continue
        s=p.read_text()
        t=re.sub(pattern,lambda m:'Pst'+m[0][5:] if m[0] in names else m[0],s)
        t=t.replace('Pesto Framework','Pesto Browser').replace('isEaselCapture','isAgent').replace('initEaselCaptureWithURL','initAgentWithURL')
        t=re.sub(r'Pesto\.(?=autoPictureInPicture|discard|getFreezingState|getHistory|getProcessInfo|installFromWebStore|load\b|mediaSession|pauseMedia|reclaimMemory|setFreezingVote)','Pst.',t)
        t=t.replace('PestoStartup.configure()', '''for key in ["DATA_DIR", "TEST_BACKGROUND", "TEST_PASTEBOARD", "AUTH_SERVER_ALLOWLIST"] {
    if let value = ProcessInfo.processInfo.environment["PESTO_" + key] {
        setenv("PST_" + key, value, 1)
    }
}
PestoStartup.configure()''')
        if p.name=='SafeStorage.swift':
            # This prebuilt Chromium uses the Chromium account under a custom service.
            t=t.replace('Pesto Safe Storage','Pesto Login Keys').replace('static let account = "Pesto"', 'static let account = "Chromium"')
        if t!=s:p.write_text(t)
p=root/'Package.swift'
p.write_text(p.read_text().replace('"Pesto Framework"','"Pesto Browser"'))
PY
rsync -rlc --delete --exclude .DS_Store "$STAGE/Sources" "$STAGE/Packages" "$STAGE/Package.swift" "$WORK/"
rm -r "$STAGE/Sources" "$STAGE/Packages" "$STAGE/Package.swift"
swift build --package-path "$WORK" --disable-sandbox -c "$CONFIG" --scratch-path "$WORK/swiftpm" --disable-index-store -j 3 "${SWIFT_SDK_ARGS[@]}"
BIN="$WORK/swiftpm/$CONFIG"
APP="$STAGE/Pesto.app"
OUT="$PWD/Pesto.app"
R="$APP/Contents/Resources"
F="$APP/Contents/Frameworks"
M="$APP/Contents/MacOS"
mkdir -p "$R/brand" "$R/blocklist" "$M" "$F"
sed -e "s/__VERSION__/$VERSION/g" -e "s/__BUILD__/$(date +%s)/g" resources/Info.plist > "$APP/Contents/Info.plist"
# The engine reads the key under this name.
if [[ -n "${PESTO_GOOGLE_API_KEY:-}" ]]; then plutil -insert PstGoogleAPIKey -string "$PESTO_GOOGLE_API_KEY" "$APP/Contents/Info.plist"; fi
cp "$BIN/Pesto" "$M/Pesto"
cp "$BIN/PestoPluginHost" "$M/"
scripts/check-load-paths.sh --strip "$M/Pesto" "$M/PestoPluginHost"
# Keep debug symbols in the build directory, outside the distributed app.
xcrun strip -S -x "$M/Pesto" "$M/PestoPluginHost"
cp resources/{Pesto.icns,Pesto.sdef,Pesto.html} LICENSE "$R/"
for doc in PRIVACY TERMS THIRD_PARTY_NOTICES; do python3 -I scripts/legal-page.py "$doc.md" "$R/$doc.html"; done
cp resources/brand/{pesto.png,ravioli.png,horizon.heic} "$R/brand/"
cp -R resources/blocklist/{adaway.txt,anudeep.txt,NOTICE.txt,chromium,*.js} "$R/blocklist/"
cp -R resources/{browsers,licenses,fonts,live-folder-plugins} "$R/"
cp engine/chromium/patches/ungoogled/LICENSE "$R/licenses/ungoogled-chromium.txt"
cp -cRp "$ENGINE" "$F/"
node scripts/pesto-resources.mjs "$F/Pesto Browser.framework/Resources" --brand
for helper in "$F/Pesto Browser.framework/Versions/Current/Helpers"/*.app; do codesign --force --sign - --preserve-metadata=identifier,entitlements,flags "$helper"; done
codesign --force --sign - "$F/Pesto Browser.framework"
codesign --force --sign - "$M/PestoPluginHost"
codesign --force --sign - "$APP"
scripts/check-load-paths.sh "$APP"
codesign --verify --deep --strict "$APP"
otool -L "$M/Pesto" > "$STAGE/links.txt"
grep -F 'Pesto Browser.framework' "$STAGE/links.txt"
if grep -i 'WebKit.framework' "$STAGE/links.txt"; then exit 1; fi
node scripts/pesto-resources.mjs "$F/Pesto Browser.framework/Resources" --check
if [[ "$STAGE_ONLY" == 1 ]]; then echo "$APP"; exit 0; fi
# The app in the project's root is the one to try: the last one steps aside until the new one is in place.
if [[ -e "$OUT" ]]; then mv "$OUT" "$STAGE/previous.bundle"; fi
mv "$APP" "$OUT" || { if [[ -e "$STAGE/previous.bundle" ]]; then mv "$STAGE/previous.bundle" "$OUT"; fi; exit 1; }
rm -rf "$STAGE"
echo "$OUT"
