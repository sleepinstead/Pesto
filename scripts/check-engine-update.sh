#!/bin/bash
# Does the engine (scripts/fetch-engine.sh) have every security fix Chrome stable has shipped? Chromium fixes
# security bugs only in its newest builds, so a release ships an engine that has them all.
#   scripts/check-engine-update.sh           print the engine, Chrome stable and each recent security fix
#   scripts/check-engine-update.sh --check   exit 1 when the engine lacks one or is older than stable (weekly,
#                                             .github/workflows/engine.yml)
# It compares fixes, not version numbers: on 159 Beta the old number check let 158's critical CVE-2026-134401
# through (scripts/engine-security.py says how, Tests/test_engine_security.py pins it).
# To update: docs/chromium-engine.md.
set -euo pipefail
cd "$(dirname "$0")/.."
exec python3 -I scripts/engine-security.py "$@"
