# The Chromium engine

Pesto runs on Chrome's own framework with a thin layer linked into it. The Swift app drives that layer through
`Sources/PestoEngine/include/PestoEngine.h`.

- `engine/chromium/pesto`: the layer, copied into Chromium's source as `//pesto`
- `engine/chromium/patches`: changes to Chromium's own code, applied in the order of `series`. Those in `ungoogled/` turn off
  Google services.
- `engine/chromium/branding`: names and logos

Each browser window has one hidden Chrome window, which holds its tabs. Extensions, permissions and downloads therefore work as in Chrome. Pesto
moves each page's view into its own window.

## The prebuilt engine

A build from source takes hours and about 45 GB, so `scripts/build.sh` uses a prebuilt engine: Chromium 159.0.8154.113, Apple silicon
only. `scripts/fetch-engine.sh` downloads it from this repository's `engine-159.0.8154.113` release to `vendor/engine` and checks the
pinned checksum.

It is named `Pesto Browser.framework`, with `Pesto Host.app` helpers, and its internal names start with `Pst` where the sources say
`Pesto`. `scripts/build.sh` changes the names in a copy of the sources to match.

## Build it from source

```sh
scripts/build-chromium.sh
```

The script's header lists its steps. `scripts/build.sh` packages the prebuilt engine only. For your own engine, change its framework name
there and leave out the renaming, since the names are then the ones in the sources.

## Update it

Chromium gets security fixes every week or two. `scripts/check-engine-update.sh` compares the pinned version with Chrome's
newest and names the fixes it lacks.

1. Change the version in `scripts/build-chromium.sh`, build, and make each patch apply again.
2. Pack the framework as `pesto-engine-<version>-arm64.tar.xz` and attach it to a release named `engine-<version>`.
3. Change `ENGINE_VERSION` and `CONTENTS_SHA256` in `scripts/fetch-engine.sh`.
4. Delete `vendor/`, build, and run every test.
