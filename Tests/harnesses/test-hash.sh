#!/bin/bash
# Checks the app scripts/build.sh made: its settings, its bundle, what it links, and its colours.
# HASH_APP picks another copy than the project root's (a staged build).
set -euo pipefail
cd "$(dirname "$0")/../.."
source scripts/swift-sdk-args.sh
BIN="build/existing/swiftpm/debug"
APP="${HASH_APP:-Hash.app}"
FRAMEWORK="$(basename "$(ls -d "$APP"/Contents/Frameworks/Hash*.framework)" .framework)"

(
    xcrun swiftc -parse-as-library Sources/Hash/App/HashStartup.swift Tests/HashStartupTests.swift -o build/test-startup
    build/test-startup
) & startup=$!
(
    python3 -c 'import json,sys
for entry in json.load(open(sys.argv[1])).values():
    if "object" in entry: print(entry["object"])' "$BIN/HashCore.build/output-file-map.json" >build/test-hash.objects
    xcrun swiftc -module-cache-path "$HASH_MODULE_CACHE" -I "$BIN/Modules" Tests/BundleTests.swift -Xlinker -filelist -Xlinker build/test-hash.objects -o build/test-hash
    build/test-hash
) & settings=$!
wait "$startup"
wait "$settings"

codesign --verify --deep --strict "$APP"
# The home page draws the ravioli in a box of this shape (HomeMark.width).
[ "$(sips -g pixelWidth -g pixelHeight -g hasAlpha "$APP/Contents/Resources/brand/ravioli.png" | awk 'NR > 1 { print $2 }' | xargs)" = "512 467 yes" ]
cmp resources/Hash.icns "$APP/Contents/Resources/Hash.icns"
node scripts/hash-resources.mjs "$APP/Contents/Frameworks/$FRAMEWORK.framework/Resources" --check
python3 scripts/check-hash.py "$APP"
if otool -L "$APP/Contents/MacOS/Hash" | grep -E 'FoundationModels|Translation.framework|Sparkle|CloudKit'; then exit 1; fi
if grep -Ei '/(MobileSummary|MobileAI|PageTranslation|AskOnPage|MCPConnection|InstantLinks|TidyTabs|OnDeviceTranslator)\w*\.swift.o' "$BIN/Hash.product/Objects.LinkFileList"; then exit 1; fi

# The colours the app itself draws. The debug build gives the test @testable access to it.
ENGINE="${HASH_ENGINE_FRAMEWORKS:-$PWD/vendor/engine}"
CHECK="$PWD/build/material-check"
mkdir -p "$CHECK/MacOS"
ln -sfn "$ENGINE" "$CHECK/Frameworks"
grep -v '/Hash.build/main.swift.o' "$BIN/Hash.product/Objects.LinkFileList" >"$CHECK/test.objects"
xcrun swiftc -parse-as-library -swift-version 5 -module-cache-path "$HASH_MODULE_CACHE" \
    -I "$BIN/Modules" -I "$BIN/HashEngine.build" -I build/existing/Sources/HashEngine/include -F "$CHECK/Frameworks" \
    Tests/AppColourTests.swift -Xlinker -filelist -Xlinker "$CHECK/test.objects" \
    -Xlinker -dead_strip -framework "Hash Chromium" \
    -Xlinker -rpath -Xlinker @executable_path/../Frameworks -o "$CHECK/MacOS/test-material"
mkdir -p "$CHECK/data"
HASH_DATA_DIR="$CHECK/data" "$CHECK/MacOS/test-material"
