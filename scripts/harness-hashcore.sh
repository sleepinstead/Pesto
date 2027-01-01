# Sourced by a harness that compiles app files on top of HashCore (not a harness itself: no `test-`).
#
# Builds HashCore once as a library, libHashCore.dylib and its module, with the harness's
# HASH_TEST_SWIFTC_FLAGS (coverage, a sanitizer), and keeps it under build/harness-hashcore/, keyed
# on HashCore's sources, those flags and the compiler. The next harness, and the next run, link it
# instead of compiling HashCore's 370 files again: that was most of every such harness's time. A change
# to HashCore compiles only what it reaches (inc-<flags> keeps the objects), and the harnesses link the
# library from live-<flags>, so one compiled before is used again while HashCore's module stays the same.
#
# After sourcing, "${HASHCORE[@]}" goes on the harness's swiftc line in place of HashCore's sources.
# It links the library, adds Sources/Hash/App/HashCoreExports.swift (so app files see HashCore as they
# do in the app) and passes -j, so swiftc compiles on every core. With HASH_TEST_KEEP set, the
# library is kept next to the test binaries.

core_build() {
  local root jobs build_jobs flags tag key cache dir tmp live f
  root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
  jobs="${HASH_SWIFTC_JOBS:-$(sysctl -n hw.ncpu)}"
  build_jobs="${HASH_HASHCORE_BUILD_JOBS:-$jobs}"
  flags="${HASH_TEST_SWIFTC_FLAGS:-}"
  local sources=("$root"/Packages/HashCore/Sources/HashCore/*.swift "$root"/Packages/HashCore/Sources/HashCore/Perf/*.swift)
  tag="$(printf '%s\n' "$flags" "$(xcrun swiftc --version 2>&1)" | shasum | cut -c1-12)"
  key="$({ printf '%s\n' "${sources[@]#"$root"/}"; cat "${sources[@]}"; } | shasum | cut -c1-12)"
  cache="$root/build/harness-hashcore"
  dir="$cache/$tag-$key"
  # Another build of it holds inc-<flags> (scripts/suites.py builds it first while its on-screen lane
  # starts beside): wait for that one and link what it made. Compiling all of HashCore beside it took one CI core 473 s
  # (8 Dec 2026). Past HASH_HASHCORE_WAIT seconds (600) or once that build is gone without one, it builds here as below.
  local holder waited=0 nopid=0 limit=$(( ${HASH_HASHCORE_WAIT:-600} * 5 ))
  while [ ! -f "$dir/libHashCore.dylib" ] && [ -d "$cache/inc-$tag.lock" ] && [ "$waited" -lt "$limit" ]; do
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
  if [ ! -f "$dir/libHashCore.dylib" ]; then
    mkdir -p "$cache"
    tmp="$(mktemp -d "$cache/.building.XXXXXX")"
    echo "Building HashCore for the harnesses (again only when it changes)" >&2
    # Incrementally, in inc-<flags>, which keeps each file's object and what it depends on: after a change to HashCore
    # only what the change reaches compiles again, about 5 s where all of it took 30 to 120. One build at a time uses
    # that folder (inc-<flags>.lock holds its pid); another, such as a harness started by hand alongside, compiles all
    # of HashCore as before.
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
    stem = os.path.join(inc, source.split("/Sources/HashCore/", 1)[-1][:-len(".swift")].replace("/", "_"))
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
        -emit-library -emit-module -module-name HashCore -emit-module-path "$out/HashCore.swiftmodule" \
        -Xlinker -install_name -Xlinker @rpath/libHashCore.dylib \
        "${sources[@]}" -o "$out/libHashCore.dylib" || status=$?
    if [ ${#incremental[@]} != 0 ]; then
      [ "$status" != 0 ] || cp "$out"/libHashCore.dylib "$out"/HashCore.* "$tmp/" || status=$?
      rm -rf "$inc.lock"
    fi
    if [ "$status" != 0 ]; then
      rm -rf "$tmp"
      return 1
    fi
    # The older HashCore built with these flags; never this one, which a harness started alongside
    # may have put in place and be linking or running against right now.
    for old in "$cache/$tag"-*; do [ "$old" = "$dir" ] || rm -rf "$old"; done
    # Another harness got there first: keep its copy (mv onto a folder would move this one inside it).
    if [ -d "$dir" ]; then rm -rf "$tmp"; else mv "$tmp" "$dir" 2>/dev/null || rm -rf "$tmp"; fi
  fi
  # Harnesses compile against live-<flags>, which holds this library under one path whatever HashCore's sources are.
  # scripts/harness-cache/xcrun keys a Swift library by its module, so a harness compiled before is used again when
  # only the insides of HashCore's functions changed (most changes to it), and it loads this library when it runs.
  # Each file is renamed into place: a harness still running keeps the copy it opened.
  live="$cache/live-$tag"
  mkdir -p "$live"
  for f in libHashCore.dylib HashCore.swiftmodule HashCore.swiftdoc HashCore.abi.json HashCore.swiftsourceinfo; do
    if [ -f "$dir/$f" ] && ! cmp -s "$dir/$f" "$live/$f"; then
      cp "$dir/$f" "$live/.$f.$$"
      mv -f "$live/.$f.$$" "$live/$f"
    fi
  done
  HASHCORE=(-j "$jobs" -I "$live" -L "$live" -lHashCore
           -Xlinker -rpath -Xlinker "$live" -Xlinker -rpath -Xlinker @executable_path
           "$root/Sources/Hash/App/HashCoreExports.swift")
  [ -z "${HASH_TEST_KEEP:-}" ] || cp "$live/libHashCore.dylib" "$HASH_TEST_KEEP/"
}

core_build
