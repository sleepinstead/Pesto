#!/bin/bash
# apply.sh <chromium src>: puts Pesto's engine layer into a Chromium checkout. Idempotent.
#   - copies engine/chromium/pesto to <src>/pesto (built into Chrome's framework as //pesto:core)
#   - Chrome's hooks: chrome/browser/pesto_engine_hooks.h, ChromeBrowserMainParts::Create adds Pesto's startup
#     part, ChromeBrowserMainPartsMac leaves Pesto's NSApp delegate and menu alone, the framework exports PestoEngineMain and the bridge's classes (framework.exports and .order), chrome_dll depends on //pesto:core
#   - Pesto's branding (branding/BRANDING, Pesto's icon and product logo; the product strings say Pesto: rebrand_strings.py)
#   - Pesto's changes to Chrome's own code (patches/series)
#   - a stand-in Widevine signer (Pesto plays DRM through WebKit, not Widevine)
# docs/chromium-engine.md says what the layer is for.
set -euo pipefail
SRC="$1"
HERE="$(cd "$(dirname "$0")" && pwd)"
[ -f "$SRC/chrome/app/chrome_main.cc" ] || { echo "not a Chromium src: $SRC" >&2; exit 1; }

rsync -a --delete "$HERE/pesto/" "$SRC/pesto/"
# The bridge implements the app's header (Sources/PestoEngine/include/PestoEngine.h).
cp "$HERE/../../Sources/PestoEngine/include/PestoEngine.h" "$SRC/pesto/PestoEngine.h"
cp "$HERE/../../Sources/PestoEngine/PestoContentBlocker.h" "$SRC/pesto/PestoContentBlocker.h"
cp "$HERE/../../Sources/PestoEngine/PestoSafeBrowsingUpdate.h" "$SRC/pesto/PestoSafeBrowsingUpdate.h"
cp "$HERE/hooks/pesto_engine_hooks.h" "$SRC/chrome/browser/pesto_engine_hooks.h"
cp "$HERE/hooks/pesto_permission_hook.h" "$SRC/chrome/browser/pesto_permission_hook.h"
cp "$HERE/hooks/pesto_extension_install_hook.h" "$SRC/chrome/browser/pesto_extension_install_hook.h"
cp "$HERE/hooks/pesto_password_prompt_hook.h" "$SRC/chrome/browser/pesto_password_prompt_hook.h"
# Pesto's name, bundle id and icon for Chrome's framework and helpers ("Pesto Framework", "Pesto Helper (Renderer)", and
# the Alerts helper macOS lists notifications under). Written only when different, so a rerun rebuilds nothing.
cmp -s "$HERE/branding/BRANDING" "$SRC/chrome/app/theme/chromium/BRANDING" ||
  cp "$HERE/branding/BRANDING" "$SRC/chrome/app/theme/chromium/BRANDING"
cmp -s "$HERE/../../resources/Pesto.icns" "$SRC/chrome/app/theme/chromium/mac/app.icns" ||
  cp "$HERE/../../resources/Pesto.icns" "$SRC/chrome/app/theme/chromium/mac/app.icns"
# Chromium's product logo (chrome://settings/help, chrome://theme/current-channel-logo: IDR_PRODUCT_LOGO_16/32 and the
# unscaled 16–256) is Pesto's icon, rendered from resources/Pesto.icns (bug-1768).
(cd "$HERE/branding/theme" && find . -name '*.png') | while read -r png; do
  cmp -s "$HERE/branding/theme/$png" "$SRC/chrome/app/theme/$png" ||
    cp "$HERE/branding/theme/$png" "$SRC/chrome/app/theme/$png"
done
# Google's Widevine signer isn't in public checkouts; an official build of Chrome's framework runs it.
if [ ! -f "$SRC/third_party/widevine/scripts/signature_generator.py" ]; then
  mkdir -p "$SRC/third_party/widevine/scripts"
  cp "$HERE/hooks/widevine_signature_generator.py" "$SRC/third_party/widevine/scripts/signature_generator.py"
fi

# Pesto's changes to Chrome's own code (patches/series) and its startup hooks, each file rebuilt from Chrome's own copy
# and written only when it comes out different (apply-patches.py).
python3 -I "$HERE/apply-patches.py" "$SRC"

# Chrome code that CHECKs it found a UI element crashes Pesto, whose pages belong to a hidden Browser
# (crash-clear-browsing-data-cancel): a new Chrome that adds one stops here until it gets a patch.
python3 "$HERE/check-element-checks.py" "$SRC" || exit 1
