#!/bin/bash
# Makes a release, the same way every time. docs/releasing.md has the steps around it.
#   scripts/release.sh             checks, tests, builds and packages the last commit into build/dist
#   scripts/release.sh --publish   tags that commit and puts the disk image, the zip and the checksums on GitHub
#   scripts/release.sh --publish --prerelease   the same, only for people with "Get beta versions" on
# PESTO_KNOWN_FAILURES names tests that may fail, separated by |, for a Mac where macOS itself differs.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="$(cat VERSION)" TAG="v$(cat VERSION)" COMMIT="$(git rev-parse HEAD)"
DIST=build/dist NAME="Pesto-$VERSION"
die() { echo "release: $*" >&2; exit 1; }

[[ "$VERSION" =~ ^[0-9]+\.[0-9]\.[0-9](-.+)?$ ]] || die "$VERSION: the last two numbers stop at 9 (0.0.9, then 0.1.0; 0.9.9, then 1.0.0)"
[ -z "$(git status --porcelain)" ] || die "there are changes that aren't committed"
[ -z "$(git ls-remote --tags origin "refs/tags/$TAG")" ] || die "$VERSION is already released: raise the number in VERSION"
NOTES="$(awk -v v="$VERSION" '/^## /{on=($2==v); next} on' CHANGELOG.md)"
[ -n "${NOTES//[[:space:]]/}" ] || die "CHANGELOG.md says nothing about $VERSION"

case "${2:-}" in ""|--prerelease) ;; *) die "no such option: $2" ;; esac
if [ "${1:-}" = --publish ]; then
  [ "$(cat "$DIST/$NAME.commit" 2>/dev/null)" = "$COMMIT" ] || die "build/dist isn't from this commit: run scripts/release.sh first"
  (cd "$DIST" && shasum -a 256 --check SHA256SUMS.txt)
  [ "$(git ls-remote origin refs/heads/main | cut -f1)" = "$COMMIT" ] || die "push this commit to main first"
  git tag -a "$TAG" -m "Pesto $VERSION"
  git push origin "refs/tags/$TAG"
  beta=(--latest); case "$VERSION${2:-}" in *-*) beta=(--prerelease) ;; esac
  printf '%s\n\n%s\n' "$NOTES" "**Install:** open \`$NAME.dmg\` and drag Pesto to Applications. If macOS refuses to open it, click **Open Anyway** in System Settings → Privacy & Security. Apple silicon, macOS 14 or later." |
    gh release create "$TAG" --verify-tag --title "Pesto $VERSION" --notes-file - "${beta[@]}" \
      "$DIST/$NAME.dmg" "$DIST/$NAME.zip" "$DIST/SHA256SUMS.txt"
  exit
fi

scripts/check-engine-update.sh --check | tail -1
scripts/lint.py
scripts/build.sh debug
# The bundle test reads the release build, so that comes first.
scripts/build.sh
LOG="$(mktemp)"
trap 'rm -f "$LOG"' EXIT
if ! scripts/test.sh > "$LOG" 2>&1; then
  grep '^FAIL\|^Failed' "$LOG" >&2 || tail -20 "$LOG" >&2
  new="$(sed -n 's/^Failed: //p' "$LOG" | grep -vxE "${PESTO_KNOWN_FAILURES:-}" || true)"
  grep -q '^Failed: ' "$LOG" && [ -z "$new" ] || die "tests failed"
fi
scripts/package.sh
echo "$COMMIT" > "$DIST/$NAME.commit"
echo "Ready: $DIST/$NAME.dmg. Open it once, then run scripts/release.sh --publish"
