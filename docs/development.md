# Developing Pesto

## Build

You need an Apple silicon Mac on macOS 14 or later, Xcode 16 or later and Node.js 20 or later.

```sh
scripts/build.sh          # optimised, as it ships
scripts/build.sh debug    # quicker, and what the view tests link to
```

Both put `Pesto.app` in the project folder. What happens:

1. `scripts/fetch-engine.sh` downloads the prebuilt engine once, and checks it against a pinned checksum
   ([chromium-engine.md](chromium-engine.md)).
2. The sources are copied to `build/existing` with the bridge's names changed to the ones the engine exports, and compiled there.
3. The app is assembled, signed for this Mac and verified.

`build/` and `vendor/` hold only what the scripts make. Deleting them costs a download and a full compile.

## Layout

| Layer | Where | May import |
|---|---|---|
| Core | `Packages/PestoCore` | Foundation, CoreGraphics, Observation |
| App | `Sources/Pesto` | PestoCore, AppKit, SwiftUI, PestoEngine |
| Bridge | `Sources/PestoEngine/include/PestoEngine.h`, implemented in `engine/chromium/pesto` | Chromium |
| Plugin host | `Sources/PestoPluginHost` | JavaScriptCore |

In `Sources/Pesto`:

- `App/`: launch, menus, shortcuts, AppleScript
- `Services/`: the sidebar's store, pages, sync, import, block lists, extensions
- `UI/Windows/`: the browser window, Little Windows, Peek and dialogs
- `UI/Sidebar/`, `UI/CommandBar/`, `UI/Home/`, `UI/Settings/`: what their names say
- `UI/Easel/`: the canvas behind the capture editor
- `Perf/`: the performance recorder ([performance.md](performance.md))

Code that decides something goes in PestoCore, with a test. Code that draws or talks to macOS stays in the app.

## Run a test copy

Pesto runs once per data folder. Give a test copy its own, and it can run beside your daily one:

```sh
PESTO_DATA_DIR=/tmp/pesto-test Pesto.app/Contents/MacOS/Pesto
```

| Variable | Effect |
|---|---|
| `PESTO_DATA_DIR` | The data folder |
| `PESTO_COMMAND_FILE` | Each line added to this file runs as a `pesto://` command |
| `PESTO_TEST_BACKGROUND=1` | Windows open behind the others, and never come forward |
| `PESTO_TEST_SCREEN` | The display its windows open on: `left`, `right`, `main` or a name |
| `PESTO_HITCH_LOG` | A file that gets a line for each stall of the main thread of 8 ms or more |
| `PESTO_FAULT_TRAP=1` | Stops in the debugger at a state the code assumes never happens |

Logs are `pesto.log` and `chromium.log` in the data folder. `PestoLog.fault` marks a broken assumption there with `fault:`.

## Commands

```sh
open "pesto://commandbar?query=github"
open "pesto://open?url=https://example.com"                 # &background=1 or &little=1
open "pesto://action/newTab"                                # any action in Sources/Pesto/App/KeyBindings.swift
```

Other apps can use the first two only. The rest need `PESTO_COMMAND_FILE`, or
`defaults write local.armaan.pestobrowser scriptingURLs -bool YES`. Websites can use none of them.
