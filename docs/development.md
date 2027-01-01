# Developing Hash

## Build

You need an Apple silicon Mac on macOS 14 or later, Xcode 16 or later and Node.js 20 or later.

```sh
scripts/build.sh          # optimised, as it ships
scripts/build.sh debug    # quicker, and what the view tests link to
```

Both put `Hash.app` in the project folder. What happens:

1. `scripts/fetch-engine.sh` downloads the prebuilt engine once, and checks it against a pinned checksum
   ([chromium-engine.md](chromium-engine.md)).
2. The sources are copied to `build/existing` with the bridge's names changed to the ones the engine exports, and compiled there.
3. The app is assembled, signed for this Mac and verified.

`build/` and `vendor/` hold only what the scripts make. Deleting them costs a download and a full compile.

## Layout

| Layer | Where | May import |
|---|---|---|
| Core | `Packages/HashCore` | Foundation, CoreGraphics, Observation |
| App | `Sources/Hash` | HashCore, AppKit, SwiftUI, HashEngine |
| Bridge | `Sources/HashEngine/include/HashEngine.h`, implemented in `engine/chromium/hash` | Chromium |

In `Sources/Hash`:

- `App/`: launch, menus, shortcuts, AppleScript
- `Services/`: the sidebar's store, pages, sync, import, block lists, extensions
- `UI/Windows/`: the browser window, Little Windows, Peek and dialogs
- `UI/Sidebar/`, `UI/CommandBar/`, `UI/Home/`, `UI/Settings/`: what their names say
- `UI/Easel/`: the canvas behind the capture editor
- `Perf/`: the performance recorder ([performance.md](performance.md))

Code that decides something goes in HashCore, with a test. Code that draws or talks to macOS stays in the app.

## Run a test copy

Hash runs once per data folder. Give a test copy its own, and it can run beside your daily one:

```sh
HASH_DATA_DIR=/tmp/hash-test Hash.app/Contents/MacOS/Hash
```

| Variable | Effect |
|---|---|
| `HASH_DATA_DIR` | The data folder |
| `HASH_COMMAND_FILE` | Each line added to this file runs as a `hash://` command |
| `HASH_TEST_BACKGROUND=1` | Windows open behind the others, and never come forward |
| `HASH_TEST_SCREEN` | The display its windows open on: `left`, `right`, `main` or a name |
| `HASH_HITCH_LOG` | A file that gets a line for each stall of the main thread of 8 ms or more |
| `HASH_FAULT_TRAP=1` | Stops in the debugger at a state the code assumes never happens |

Logs are `hash.log` and `chromium.log` in the data folder. `HashLog.fault` marks a broken assumption there with `fault:`.

## Commands

```sh
open "hash://commandbar?query=github"
open "hash://open?url=https://example.com"                 # &background=1 or &little=1
open "hash://action/newTab"                                # any action in Sources/Hash/App/KeyBindings.swift
```

Other apps can use the first two only. The rest need `HASH_COMMAND_FILE`, or
`defaults write local.armaan.hash-browser scriptingURLs -bool YES`. Websites can use none of them.
