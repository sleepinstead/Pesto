# Sourced by a harness that compiles app files on top of PestoCore (not a harness itself: no `test-`).
#
# Builds PestoCore once as a library, libPestoCore.dylib and its module, with the harness's
# PESTO_TEST_SWIFTC_FLAGS (coverage, a sanitizer), and keeps it under build/harness-pestocore/, keyed
# on PestoCore's sources, those flags and the compiler. The next harness, and the next run, link it
# instead of compiling PestoCore's 370 files again: that was most of every such harness's time. A change
# to PestoCore compiles only what it reaches (inc-<flags> keeps the objects), and the harnesses link the
# library from live-<flags>, so one compiled before is used again while PestoCore's module stays the same.
#
# After sourcing, "${PESTOCORE[@]}" goes on the harness's swiftc line in place of PestoCore's sources.
# It links the library, adds Sources/Pesto/App/PestoCoreExports.swift (so app files see PestoCore as they
# do in the app) and passes -j, so swiftc compiles on every core. With PESTO_TEST_KEEP set, the
# library is kept next to the test binaries.

core_build() {
  local root jobs build_jobs flags tag key cache dir tmp live f
  root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
  jobs="${PESTO_SWIFTC_JOBS:-$(sysctl -n hw.ncpu)}"
  build_jobs="${PESTO_PESTOCORE_BUILD_JOBS:-$jobs}"
  flags="${PESTO_TEST_SWIFTC_FLAGS:-}"
  local sources=("$root"/Packages/PestoCore/Sources/PestoCore/*.swift "$root"/Packages/PestoCore/Sources/PestoCore/Perf/*.swift)
  tag="$(printf '%s\n' "$flags" "$(xcrun swiftc --version 2>&1)" | shasum | cut -c1-12)"
  key="$({ printf '%s\n' "${sources[@]#"$root"/}"; cat "${sources[@]}"; } | shasum | cut -c1-12)"
  cache="$root/build/harness-pestocore"
  dir="$cache/$tag-$key"
  # Another build of it holds inc-<flags> (scripts/suites.py builds it first while its on-screen lane
  # starts beside): wait for that one and link what it made. Compiling all of PestoCore beside it took one CI core 473 s
  # (8 Dec 2026). Past PESTO_PESTOCORE_WAIT seconds (600) or once that build is gone without one, it builds here as below.
  local holder waited=0 nopid=0 limit=$(( ${PESTO_PESTOCORE_WAIT:-600} * 5 ))
  while [ ! -f "$dir/libPestoCore.dylib" ] && [ -d "$cache/inc-$tag.lock" ] && [ "$waited" -lt "$limit" ]; do
    holder="$(cat "$cache/inc-$tag.lock/pid" 2>/dev/null || true)"
    if [ -n "$holder" ]; then
      kill -0 "$holder" 2>/dev/null || break
    else
      # Taken a moment ago and its pid not written yet, or left by a build that died right after taking it.
      nopid=$((nopid + 1))
      [ "$nopid" -lt 10 ] || break
    fi
    sleep 0.2
    waited=$((waited + 1))
  done
  if [ ! -f "$dir/libPestoCore.dylib" ]; then
    mkdir -p "$cache"
    tmp="$(mktemp -d "$cache/.building.XXXXXX")"
    echo "Building PestoCore for the harnesses (again only when it changes)" >&2
    # Incrementally, in inc-<flags>, which keeps each file's object and what it depends on: after a change to PestoCore
    # only what the change reaches compiles again, about 5 s where all of it took 30 to 120. One build at a time uses
    # that folder (inc-<flags>.lock holds its pid); another, such as a harness started by hand alongside, compiles all
    # of PestoCore as before.
    local inc="$cache/inc-$tag" compiler=xcrun incremental=() out status=0
    out="$tmp"
    if mkdir "$inc.lock" 2>/dev/null || ! kill -0 "$(cat "$inc.lock/pid" 2>/dev/null)" 2>/dev/null; then
      echo $$ > "$inc.lock/pid"
      mkdir -p "$inc"
      python3 -I - "$inc" "${sources[@]}" > "$inc/map.json" <<'EOF'
import json, os, sys
inc, sources = sys.argv[1], sys.argv[2:]
files = {"": {"swift-dependencies": os.path.join(inc, "master.swiftdeps")}}
for source in sources:
    stem = os.path.join(inc, source.split("/Sources/PestoCore/", 1)[-1][:-len(".swift")].replace("/", "_"))
    files[source] = {"object": stem + ".o", "swift-dependencies": stem + ".swiftdeps"}
json.dump(files, sys.stdout, indent=1)
EOF
      # Not through scripts/harness-cache/xcrun: this compile is incremental on its own, and writes more than its -o.
      # Into the same paths every time: other arguments than the last build's compile everything again. A file is
      # changed when its bytes are, not its date: a checkout, a rebase or CI's restored cache touches them all.
      compiler=/usr/bin/xcrun out="$inc/out"
      # Compilers before Swift 6.3 don't know the option: they go by the files' dates.
      local hashing=()
      if /usr/bin/xcrun swiftc -enable-incremental-file-hashing --version >/dev/null 2>&1; then hashing=(-enable-incremental-file-hashing); fi
      incremental=(-incremental ${hashing[@]+"${hashing[@]}"} -output-file-map "$inc/map.json")
      mkdir -p "$out"
    fi
    # $flags unquoted on purpose: it is a list of swiftc flags, as on every harness's line.
    # shellcheck disable=SC2086
    "$compiler" swiftc -swift-version 5 -parse-as-library $flags -j "$build_jobs" ${incremental[@]+"${incremental[@]}"} \
        -emit-library -emit-module -module-name PestoCore -emit-module-path "$out/PestoCore.swiftmodule" \
        -Xlinker -install_name -Xlinker @rpath/libPestoCore.dylib \
        "${sources[@]}" -o "$out/libPestoCore.dylib" || status=$?
    if [ ${#incremental[@]} != 0 ]; then
      [ "$status" != 0 ] || cp "$out"/libPestoCore.dylib "$out"/PestoCore.* "$tmp/" || status=$?
      rm -rf "$inc.lock"
    fi
    if [ "$status" != 0 ]; then
      rm -rf "$tmp"
      return 1
    fi
    # The older PestoCore built with these flags; never this one, which a harness started alongside
    # may have put in place and be linking or running against right now.
    for old in "$cache/$tag"-*; do [ "$old" = "$dir" ] || rm -rf "$old"; done
    # Another harness got there first: keep its copy (mv onto a folder would move this one inside it).
    if [ -d "$dir" ]; then rm -rf "$tmp"; else mv "$tmp" "$dir" 2>/dev/null || rm -rf "$tmp"; fi
  fi
  # Harnesses compile against live-<flags>, which holds this library under one path whatever PestoCore's sources are.
  # scripts/harness-cache/xcrun keys a Swift library by its module, so a harness compiled before is used again when
  # only the insides of PestoCore's functions changed (most changes to it), and it loads this library when it runs.
  # Each file is renamed into place: a harness still running keeps the copy it opened.
  live="$cache/live-$tag"
  mkdir -p "$live"
  for f in libPestoCore.dylib PestoCore.swiftmodule PestoCore.swiftdoc PestoCore.abi.json PestoCore.swiftsourceinfo; do
    if [ -f "$dir/$f" ] && ! cmp -s "$dir/$f" "$live/$f"; then
      cp "$dir/$f" "$live/.$f.$$"
      mv -f "$live/.$f.$$" "$live/$f"
    fi
  done
  PESTOCORE=(-j "$jobs" -I "$live" -L "$live" -lPestoCore
           -Xlinker -rpath -Xlinker "$live" -Xlinker -rpath -Xlinker @executable_path
           "$root/Sources/Pesto/App/PestoCoreExports.swift")
  [ -z "${PESTO_TEST_KEEP:-}" ] || cp "$live/libPestoCore.dylib" "$PESTO_TEST_KEEP/"
}

core_build
