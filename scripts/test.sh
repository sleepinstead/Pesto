#!/bin/bash
# Runs every test.
#   scripts/test.sh           all of them (build the app once first: scripts/build.sh debug)
#   scripts/test.sh core      PestoCore and the script tests only: no engine and no app build needed (what CI runs)
# A new test is one more `suite` line below; Tests/test_harnesses.py fails when one is missing.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

WORK="$(mktemp -d "${TMPDIR:-/tmp}/pesto-test-sh.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
# Most suites wait (on launches, the file coordinator, a clock) more than they compute: 8 at once ran the whole list in
# 67 s on the M2 Max where 4 took 94 s, and 12 no faster than 8 (6 Dec 2026).
JOBS="${PESTO_TEST_JOBS:-$(sysctl -n hw.ncpu)}"
[ "$JOBS" -gt 8 ] && [ -z "${PESTO_TEST_JOBS:-}" ] && JOBS=8
# Each `suite` line only lists the suite; scripts/suites.py runs them, JOBS at a time, longest first, and the
# on-screen ones (its SERIAL) one at a time beside them.
LIST="$WORK/suites"
: > "$LIST"
suite() {
  local name="$1"; shift
  { printf '%s' "$name"; printf '\x1f%s' "$@"; printf '\n'; } >> "$LIST"
}

suite "PestoCore" swift test --package-path Packages/PestoCore
suite "Shipped-issue tests" scripts/promises.py
suite "Shipped-issue lock" python3 Tests/test_promises.py
suite "Engine element checks" python3 Tests/test_element_checks.py
suite "Engine patches apply again" python3 Tests/test_apply_patches.py
suite "Engine strings say Pesto in every language (bug-1768)" python3 Tests/test_rebrand_strings.py
suite "Adaptive dark mode engine" python3 Tests/test_adaptive_dark_engine.py
suite "Chromium filter worker and loader" Tests/harnesses/test-filter-worker.sh
suite "Filter list scriptlets (bug-845)" node --test Tests/ScriptletTests.js
suite "Procedural element hiding" node --test Tests/ProceduralTests.js
suite "Page recovery and sleep probe" node --test Tests/PageRecoveryTests.js
suite "Engine security check" python3 Tests/test_engine_security.py
suite "Harness list" python3 Tests/test_harnesses.py
suite "Test runner (scripts/suites.py)" python3 Tests/test_suites.py
suite "Load paths (bug-720)" Tests/harnesses/test-load-paths.sh
suite "Mach-O files (one file call)" Tests/harnesses/test-macho-files.sh
suite "Linked SDK (bug-876)" Tests/harnesses/test-sdk-version.sh
if [ "${1:-}" != core ]; then
  suite "Browser manager" Tests/harnesses/test-browser-manager.sh
  suite "Filter group disclosure" Tests/harnesses/test-filter-group-card.sh
  suite "Settings switches" Tests/harnesses/test-settings-switches.sh
  suite "Live Calendar lifecycle" Tests/harnesses/test-live-calendar-lifecycle.sh
  suite "Floating sidebar" Tests/harnesses/test-floating-sidebar.sh
  suite "Overlays drawn in the browser window (bug-1927)" Tests/harnesses/test-in-window-panel.sh
  suite "Space pages mask" Tests/harnesses/test-pager-mask.sh
  suite "Space pager window" Tests/harnesses/test-space-pager.sh
  suite "Sidebar button repeated presses (crash-sidebar-button-press-loop)" Tests/harnesses/test-repeat-press.sh
  suite "Sidebar row layers and jump pill" Tests/harnesses/test-sidebar-row-layers.sh
  suite "Slides turned round on their way (bug-2315)" Tests/harnesses/test-glide.sh
  suite "Global shortcut next to Chrome's (crash-global-hotkey-chrome-listener)" Tests/harnesses/test-global-hotkey.sh
  suite "Extension popup candidate" Tests/harnesses/test-extension-popup-candidate.sh
  suite "Extension popup window" Tests/harnesses/test-extension-popup-window.sh
  suite "Peek dismiss panel" Tests/harnesses/test-peek-dim-panel.sh
  suite "Toast" Tests/harnesses/test-toast.sh
  suite "Docked window accessibility" Tests/harnesses/test-docked-window-accessibility.sh
  suite "Exception diagnostics" Tests/harnesses/test-exception-diagnostics.sh
  suite "Window content grabber" Tests/harnesses/test-window-content-grabber.sh
  suite "Capture overlay" Tests/harnesses/test-capture-overlay.sh
  suite "Dialogs" Tests/harnesses/test-dialogs.sh
  suite "Page bars and cards" Tests/harnesses/test-page-bars.sh
  suite "Dia list panel" Tests/harnesses/test-list-popover.sh
  # On the app as scripts/build.sh last built it.
  suite "Command bar and + menu views" Tests/harnesses/test-command-bar-view.sh
  suite "Settings list" Tests/harnesses/test-settings-sidebar.sh
  suite "Menus in Pesto's look" Tests/harnesses/test-pesto-menu.sh
  suite "Pesto bundle, defaults and colours" Tests/harnesses/test-pesto.sh
  suite "Certificate sheet (crash-certificate-sheet-unreadable)" Tests/harnesses/test-certificate-window.sh
  suite "Sidebar creation menu" Tests/harnesses/test-sidebar-creation-menu.sh
  suite "Back and Forward history menu" Tests/harnesses/test-back-forward-menu.sh
  suite "Extension state" Tests/harnesses/test-extension-state.sh
  suite "Extension store migration" Tests/harnesses/test-extension-store-migration.sh
  suite "Store and importers" Tests/harnesses/test-store.sh
  suite "Site icons" Tests/harnesses/test-site-icons.sh
  suite "Policies" Tests/harnesses/test-policies.sh
  suite "CloudKit sync mirror (bug-1670)" Tests/harnesses/test-cloud-sync.sh
  suite "Import skipped list" Tests/harnesses/test-skipped-list.sh
  suite "Content blocker" Tests/harnesses/test-content-blocker.sh
  suite "Safe Browsing launch update (bug-1444)" Tests/harnesses/test-safe-browsing-update.sh
  suite "Command bar glyph" Tests/harnesses/test-command-bar-glyph.sh
  suite "Command bar index" Tests/harnesses/test-command-bar-index.sh
  suite "Command bar address selection" Tests/harnesses/test-field-editor-selection.sh
  suite "Command bar typing undo" Tests/harnesses/test-field-typing-undo.sh
  suite "No AutoFill panel over fields" Tests/harnesses/test-autofill-heuristics.sh
  suite "Folder glyph" Tests/harnesses/test-folder-glyph.sh
  suite "Arc glass" Tests/harnesses/test-arc-glass.sh
  suite "Idle timers and prefs" Tests/harnesses/test-idle-timers-prefs.sh
  suite "Emoji label" Tests/harnesses/test-emoji-label.sh
  suite "Resize handle cursor (bug-994)" Tests/harnesses/test-resize-handle-cursor.sh
  suite "Theme noise" Tests/harnesses/test-theme-noise.sh
  suite "Chromium window corners" Tests/harnesses/test-chromium-window-corners.sh
  suite "Tooltip cover (bug-770)" Tests/harnesses/test-tooltip-cover.sh
  suite "Picture in Picture corners" Tests/harnesses/test-pip-corners.sh
  suite "Picture in Picture overlay" Tests/harnesses/test-pip-overlay.sh
  suite "Music notes pixels" Tests/harnesses/test-music-notes.sh
  suite "Key bindings" Tests/harnesses/test-key-bindings.sh
  suite "Perf recorder" Tests/harnesses/test-perf.sh
  suite "Harness compile cache" Tests/harnesses/test-harness-cache.sh
  suite "Harness incremental builds" Tests/harnesses/test-harness-incremental.sh
  suite "Lint rules" python3 Tests/test_lint.py
  suite "Lint" scripts/lint.py
fi

# Without `core`, PestoCore's library for the harnesses builds once, as the first suite (scripts/harness-pestocore.sh).
python3 -I scripts/suites.py "$LIST" "$JOBS" $([ "${1:-}" != core ] && echo --library)
