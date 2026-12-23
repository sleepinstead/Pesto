#!/bin/bash
# Downloads the pinned browser engine to vendor/engine, where scripts/build.sh links and packages it.
# Safe to run again: it skips what is already there. docs/chromium-engine.md says what the engine is.
set -euo pipefail
cd "$(dirname "$0")/.."

ENGINE_VERSION=159.0.8154.113
URL="https://github.com/sleepinstead/Pesto/releases/download/engine-$ENGINE_VERSION/pesto-engine-$ENGINE_VERSION-arm64.tar.xz"
# `find … | shasum` over every file of the framework, so a changed download is refused.
CONTENTS_SHA256=216b518f39b3cb5099109a0967e4ff7f3bbf1b71ffffd01b8acc7a5c81fedfa0
NAME="Pesto Browser.framework"
VENDOR=vendor/engine

[ "$(uname -m)" = arm64 ] || { echo "The prebuilt engine runs on Apple silicon only." >&2; exit 1; }

contents() {
  (cd "$1" && { find . -type f -print0 | LC_ALL=C sort -z | xargs -0 shasum -a 256
                find . -type l | LC_ALL=C sort | while IFS= read -r link; do echo "$link -> $(readlink "$link")"; done; } |
    shasum -a 256 | cut -d' ' -f1)
}

if [ ! -d "$VENDOR/$NAME" ]; then
  mkdir -p "$VENDOR"
  DOWNLOAD="$(mktemp -d "$PWD/vendor/download.XXXXXX")"
  trap 'rm -rf "$DOWNLOAD"' EXIT
  # A copy of the archive already in vendor/ saves the download.
  ARCHIVE="vendor/$(basename "$URL")"
  if [ ! -f "$ARCHIVE" ]; then
    echo "Downloading the engine ($ENGINE_VERSION, about 117 MB)…"
    ARCHIVE="$DOWNLOAD/engine.tar.xz"
    curl --fail --location --proto '=https' --retry 3 --output "$ARCHIVE" "$URL"
  fi
  mkdir "$DOWNLOAD/engine"
  tar -xJf "$ARCHIVE" -C "$DOWNLOAD/engine"
  [ -d "$DOWNLOAD/engine/$NAME" ] || { echo "No $NAME in $ARCHIVE" >&2; exit 1; }
  sum="$(contents "$DOWNLOAD/engine/$NAME")"
  [ "$sum" = "$CONTENTS_SHA256" ] || { echo "The engine isn't the expected one ($sum). Nothing was installed." >&2; exit 1; }
  codesign --verify --deep --strict "$DOWNLOAD/engine/$NAME"
  mv "$DOWNLOAD/engine/$NAME" "$VENDOR/"
fi
echo "Engine $ENGINE_VERSION is ready."
