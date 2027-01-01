#!/bin/bash
# apply.sh <chromium src>: puts Hash's engine layer into a Chromium checkout. Idempotent.
#   - copies engine/chromium/hash to <src>/hash (built into Chrome's framework as //hash:core)
#   - Chrome's hooks: chrome/browser/hash_engine_hooks.h, ChromeBrowserMainParts::Create adds Hash's startup
#     part, ChromeBrowserMainPartsMac leaves Hash's NSApp delegate and menu alone, the framework exports HashEngineMain and the bridge's classes (framework.exports and .order), chrome_dll depends on //hash:core
#   - Hash's branding (branding/BRANDING, Hash's icon and product logo; the product strings say Hash: rebrand_strings.py)
#   - Hash's changes to Chrome's own code (patches/series)
#   - a stand-in Widevine signer (Hash plays DRM through WebKit, not Widevine)
# docs/chromium-engine.md says what the layer is for.
set -euo pipefail
SRC="$1"
HERE="$(cd "$(dirname "$0")" && pwd)"
[ -f "$SRC/chrome/app/chrome_main.cc" ] || { echo "not a Chromium src: $SRC" >&2; exit 1; }

rsync -a --delete "$HERE/hash/" "$SRC/hash/"
# The bridge implements the app's header (Sources/HashEngine/include/HashEngine.h).
cp "$HERE/../../Sources/HashEngine/include/HashEngine.h" "$SRC/hash/HashEngine.h"
cp "$HERE/../../Sources/HashEngine/HashContentBlocker.h" "$SRC/hash/HashContentBlocker.h"
cp "$HERE/../../Sources/HashEngine/HashSafeBrowsingUpdate.h" "$SRC/hash/HashSafeBrowsingUpdate.h"
cp "$HERE/hooks/hash_engine_hooks.h" "$SRC/chrome/browser/hash_engine_hooks.h"
cp "$HERE/hooks/hash_permission_hook.h" "$SRC/chrome/browser/hash_permission_hook.h"
cp "$HERE/hooks/hash_extension_install_hook.h" "$SRC/chrome/browser/hash_extension_install_hook.h"
cp "$HERE/hooks/hash_password_prompt_hook.h" "$SRC/chrome/browser/hash_password_prompt_hook.h"
# Hash's name, bundle id and icon for Chrome's framework and helpers ("Hash Framework", "Hash Helper (Renderer)", and
# the Alerts helper macOS lists notifications under). Written only when different, so a rerun rebuilds nothing.
cmp -s "$HERE/branding/BRANDING" "$SRC/chrome/app/theme/chromium/BRANDING" ||
  cp "$HERE/branding/BRANDING" "$SRC/chrome/app/theme/chromium/BRANDING"
cmp -s "$HERE/../../resources/Hash.icns" "$SRC/chrome/app/theme/chromium/mac/app.icns" ||
  cp "$HERE/../../resources/Hash.icns" "$SRC/chrome/app/theme/chromium/mac/app.icns"
# Chromium's product logo (chrome://settings/help, chrome://theme/current-channel-logo: IDR_PRODUCT_LOGO_16/32 and the
# unscaled 16–256) is Hash's icon, rendered from resources/Hash.icns (bug-1768).
(cd "$HERE/branding/theme" && find . -name '*.png') | while read -r png; do
  cmp -s "$HERE/branding/theme/$png" "$SRC/chrome/app/theme/$png" ||
    cp "$HERE/branding/theme/$png" "$SRC/chrome/app/theme/$png"
done
# Google's Widevine signer isn't in public checkouts; an official build of Chrome's framework runs it.
if [ ! -f "$SRC/third_party/widevine/scripts/signature_generator.py" ]; then
  mkdir -p "$SRC/third_party/widevine/scripts"
  cp "$HERE/hooks/widevine_signature_generator.py" "$SRC/third_party/widevine/scripts/signature_generator.py"
fi

# Hash's changes to Chrome's own code (patches/series) and its startup hooks, each file rebuilt from Chrome's own copy
# and written only when it comes out different (apply-patches.py).
python3 -I "$HERE/apply-patches.py" "$SRC"

# Chrome code that CHECKs it found a UI element crashes Hash, whose pages belong to a hidden Browser
# (crash-clear-browsing-data-cancel): a new Chrome that adds one stops here until it gets a patch.
python3 "$HERE/check-element-checks.py" "$SRC" || exit 1
