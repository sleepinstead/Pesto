# The development commands in one list: `just` prints it (brew install just). Each runs a script that works the same without just.

set positional-arguments
set shell := ["bash", "-euo", "pipefail", "-c"]

[private]
default:
    @{{just_executable()}} --justfile {{quote(justfile())}} --list --unsorted

# Builds Pesto.app; `debug` for a debug build
build *args:
    scripts/build.sh "$@"

# Every test; `core` for the ones that need no engine
test *args:
    scripts/test.sh "$@"

# The project's own lint rules
lint *args:
    scripts/lint.py "$@"

# Starts Pesto.app three times and checks that it opens a page and quits
smoke *args:
    Tests/smoke-launch.sh "$@"

# The importers on damaged files, under AddressSanitizer
fuzz:
    scripts/fuzz.sh

# Security fixes in Chrome that the engine lacks
engine-check *args:
    scripts/check-engine-update.sh "$@"

# Disk image, zip and checksums in build/dist
package *args:
    scripts/package.sh "$@"

# Checks, tests, builds and packages a release; `--publish` puts it on GitHub
release *args:
    scripts/release.sh "$@"
