#!/bin/bash
# scripts/helper-entitlements.sh <helper .app>: the entitlements file a helper is signed with, or nothing for none.
# The same set as Chrome's own (chrome/installer/mac/signing/parts.py): JIT for the Renderer and GPU helpers only, library
# validation off for the plain helper, and no exceptions for the rest. scripts/check-hardened-runtime.sh holds a signed
# build to it. scripts/package.sh signs with it. The prebuilt engine's helpers are "Pesto Host", a built one's "Pesto Helper".
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
case "$(basename "${1:?usage: helper-entitlements.sh <helper .app>}")" in
  *" (Renderer).app" | *" (GPU).app" | *" (Aperitif Renderer).app" | *" (Aperitif GPU).app")
    echo "$ROOT/resources/PestoHelperJIT.entitlements" ;;
  *" Host.app" | *" Helper.app" | *" (Aperitif).app" | *" (Plugin).app")
    echo "$ROOT/resources/PestoHelperPlugin.entitlements" ;;
esac
