#!/bin/bash
# Checks the app scripts/build.sh made: its settings, its bundle, what it links, and its colours.
# PESTO_APP picks another copy than the project root's (a staged build).
set -euo pipefail
cd "$(dirname "$0")/../.."
source scripts/swift-sdk-args.sh
BIN="build/existing/swiftpm/debug"
APP="${PESTO_APP:-Pesto.app}"
FRAMEWORK="$(basename "$(ls -d "$APP"/Contents/Frameworks/Pesto*.framework)" .framework)"

(
    xcrun swiftc -parse-as-library Sources/Pesto/App/PestoStartup.swift Tests/PestoStartupTests.swift -o build/test-startup
    build/test-startup
) & startup=$!
(
    python3 -c 'import json,sys
for entry in json.load(open(sys.argv[1])).values():
    if "object" in entry: print(entry["object"])' "$BIN/PestoCore.build/output-file-map.json" >build/test-pesto.objects
    xcrun swiftc -module-cache-path "$PESTO_MODULE_CACHE" -I "$BIN/Modules" Tests/BundleTests.swift -Xlinker -filelist -Xlinker build/test-pesto.objects -o build/test-pesto
    build/test-pesto
) & settings=$!
wait "$startup"
wait "$settings"

codesign --verify --deep --strict "$APP"
# The home page draws the ravioli in a box of this shape (HomeMark.width).
[ "$(sips -g pixelWidth -g pixelHeight -g hasAlpha "$APP/Contents/Resources/brand/ravioli.png" | awk 'NR > 1 { print $2 }' | xargs)" = "512 467 yes" ]
cmp resources/Pesto.icns "$APP/Contents/Resources/Pesto.icns"
node scripts/pesto-resources.mjs "$APP/Contents/Frameworks/$FRAMEWORK.framework/Resources" --check
python3 scripts/check-pesto.py "$APP"
if otool -L "$APP/Contents/MacOS/Pesto" | grep -E 'FoundationModels|Translation.framework|Sparkle|CloudKit'; then exit 1; fi
if grep -Ei '/(MobileSummary|MobileAI|PageTranslation|AskOnPage|MCPConnection|InstantLinks|TidyTabs|OnDeviceTranslator)\w*\.swift.o' "$BIN/Pesto.product/Objects.LinkFileList"; then exit 1; fi

# The colours the app itself draws. The debug build gives the test @testable access to it.
ENGINE="${PESTO_ENGINE_FRAMEWORKS:-$PWD/vendor/engine}"
CHECK="$PWD/build/material-check"
mkdir -p "$CHECK/MacOS"
ln -sfn "$ENGINE" "$CHECK/Frameworks"
grep -v '/Pesto.build/main.swift.o' "$BIN/Pesto.product/Objects.LinkFileList" >"$CHECK/test.objects"
xcrun swiftc -parse-as-library -swift-version 5 -module-cache-path "$PESTO_MODULE_CACHE" \
    -I "$BIN/Modules" -I "$BIN/PestoEngine.build" -I build/existing/Sources/PestoEngine/include -F "$CHECK/Frameworks" \
    Tests/AppColourTests.swift -Xlinker -filelist -Xlinker "$CHECK/test.objects" \
    -Xlinker -dead_strip -framework "Pesto Browser" \
    -Xlinker -rpath -Xlinker @executable_path/../Frameworks -o "$CHECK/MacOS/test-material"
mkdir -p "$CHECK/data"
PESTO_DATA_DIR="$CHECK/data" "$CHECK/MacOS/test-material"
