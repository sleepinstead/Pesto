#!/bin/bash
# scripts/check-hardened-runtime.sh <Pesto.app>: no executable in a signed build claims a hardened-runtime exception
# Chrome's own doesn't. Chrome (chrome/installer/mac/signing/parts.py) allows:
#   - the Renderer and GPU helpers (and their Aperitif twins): com.apple.security.cs.allow-jit, which they need
#   - the plain helper (and Aperitif): com.apple.security.cs.disable-library-validation, for libraries
#     signed by others
#   - everything else, the app first: none
# scripts/package.sh runs it on every build it signs, so a release stops if an exception comes back.
set -euo pipefail
APP="${1:?usage: check-hardened-runtime.sh <Pesto.app>}"
APP="$(cd "$(dirname "$APP")" && pwd)/$(basename "$APP")"
cd "$(dirname "$0")/.."
fail=0
checked=0
while IFS= read -r -d '' bin; do
  claimed="$(codesign -d --entitlements - --xml "$bin" 2>/dev/null | plutil -convert json -o - - 2>/dev/null || true)"
  # Without entitlements plutil prints its complaint where the JSON would be.
  case "$claimed" in "{"*) ;; *) claimed="{}" ;; esac
  keys="$(python3 -I -c 'import json,sys
d = json.loads(sys.argv[1] or "{}")
print(" ".join(sorted(k for k, v in d.items() if k.startswith("com.apple.security.cs.") and v is True)))' "$claimed")"
  case "$bin" in
    *" (Renderer).app/Contents/MacOS/"* | *" (GPU).app/Contents/MacOS/"* | \
    *" (Aperitif Renderer).app/Contents/MacOS/"* | *" (Aperitif GPU).app/Contents/MacOS/"*)
      allowed="com.apple.security.cs.allow-jit"; needed="com.apple.security.cs.allow-jit" ;;
    *" Host.app/Contents/MacOS/"* | *" Helper.app/Contents/MacOS/"* | *" (Aperitif).app/Contents/MacOS/"* | *" (Plugin).app/Contents/MacOS/"*)
      allowed="com.apple.security.cs.disable-library-validation"; needed="" ;;
    *) allowed=""; needed="" ;;
  esac
  for key in $keys; do
    [ "$key" = "$allowed" ] && continue
    echo "Hardened runtime: ${bin#"$APP"/} claims $key, which Chrome's doesn't (resources/*.entitlements, scripts/helper-entitlements.sh)" >&2
    fail=1
  done
  if [ -n "$needed" ] && [[ " $keys " != *" $needed "* ]]; then
    echo "Hardened runtime: ${bin#"$APP"/} lacks $needed, so its pages' JavaScript can't run" >&2
    fail=1
  fi
  checked=$((checked + 1))
done < <(scripts/macho-files.sh "$APP")
[ "$checked" -gt 0 ] || { echo "Hardened runtime: no executables in $APP" >&2; exit 1; }
[ "$fail" = 0 ] || exit 1
echo "Hardened runtime: $checked executables claim only Chrome's exceptions (JIT for Renderer and GPU, library validation off for the plain helper)"
