#!/bin/bash
# Build the pinned Chromium 159.0.8154.113 source and Pesto's bridge locally.
set -euo pipefail
REV=d5259508ce2741a8a95a777bc5322901f84ffbf2
ARCH="${PESTO_ARCH:-arm64}"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
ROOT="${CHROMIUM_ROOT:-$REPO/build/chromium.noindex}"
DEPOT="${DEPOT_TOOLS:-$REPO/build/depot_tools}"
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.version GIT_CONFIG_VALUE_0=HTTP/1.1
export PATH="$DEPOT:$PATH" DEPOT_TOOLS_UPDATE=0
OUT="out/Pesto_$ARCH"

sync() {
  mkdir -p "$ROOT"
  if [ ! -f "$DEPOT/python3_bin_reldir.txt" ]; then
    (source "$DEPOT/bootstrap_python3"; bootstrap_python3)
  fi
  cat > "$ROOT/.gclient" <<EOF
solutions = [{
  "name": "src",
  "url": "https://chromium.googlesource.com/chromium/src.git",
  "managed": False,
  "custom_deps": {},
  "custom_vars": {"checkout_configuration": "small", "checkout_pgo_profiles": False, "checkout_js_coverage_modules": False, "skip_wpr_archives_download": True},
}]
target_os = ["mac"]
EOF
  if [ ! -d "$ROOT/src/.git" ]; then
    git init -q "$ROOT/src"
    git -C "$ROOT/src" remote add origin https://chromium.googlesource.com/chromium/src.git
  fi
  if [ "$(git -C "$ROOT/src" rev-parse HEAD 2>/dev/null || true)" != "$REV" ]; then
    git -C "$ROOT/src" fetch --depth=1 --no-tags origin "$REV"
    git -C "$ROOT/src" checkout -q --detach "$REV"
  fi
  (cd "$ROOT" && gclient sync --no-history --nohooks -j 4 -r "src@$REV" && gclient runhooks)
  echo "$REV" > "$ROOT/.pesto-revision"
}

apply() {
  "$REPO/engine/chromium/apply.sh" "$ROOT/src"
}

gen() {
  mkdir -p "$ROOT/src/$OUT"
  cat > "$ROOT/src/$OUT/args.gn" <<EOF
# Written by Pesto's scripts/build-chromium.sh.
target_cpu = "$ARCH"
is_official_build = false
chrome_pgo_phase = 0
use_thin_lto = false
use_on_device_model_service = false
enable_webui_contextual_tasks_composebox = false
enable_glic_internal_resources = false
enable_pdf_translation = false
webnn_use_tflite = false
webnn_use_litert = false
is_debug = false
is_component_build = false
symbol_level = 0
blink_symbol_level = 0
v8_symbol_level = 0
enable_dsyms = false
proprietary_codecs = true
ffmpeg_branding = "Chrome"
enable_widevine = true
disable_fieldtrial_testing_config = true
# enable_background_mode stays on: 157 no longer builds without it (//chrome/browser/background asserts);
# Pesto turns background mode off at run time.
clang_use_chrome_plugins = false
EOF
  (cd "$ROOT/src" && gn gen "$OUT")
}

build() {
  export GOMEMLIMIT=1100MiB GOMAXPROCS=2
  (cd "$ROOT/src" && nice -n 15 autoninja -C "$OUT" -j "${PESTO_JOBS:-2}" "${PESTO_TARGET:-chrome}")
}

case "${1:-all}" in
  sync) sync ;;
  apply) apply ;;
  gen) gen ;;
  build) build ;;
  all) sync; apply; gen; build ;;
  *) echo "usage: $0 [sync|apply|gen|build|all]" >&2; exit 2 ;;
esac
