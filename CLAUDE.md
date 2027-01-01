# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

[docs/development.md](docs/development.md) has the layout and the build, [docs/testing.md](docs/testing.md) the test rules, and
[CONTRIBUTING.md](CONTRIBUTING.md) what fits. This file holds the rules that are easy to break.

## Commands

```sh
scripts/build.sh debug    # the view tests link to this build
scripts/build.sh          # optimised; replaces the debug Hash.app in the project's root
scripts/test.sh           # everything, lint included
scripts/test.sh core      # no engine or app build needed; leaves lint out
scripts/lint.py           # CI runs this and `core`
```

For a full check, run the first three in that order, as `scripts/release.sh` does. Both builds write the same `Hash.app`, so
finish on the optimised one.

One test at a time:

```sh
swift test --package-path Packages/HashCore --filter SidebarButtonsTests    # a suite, or Suite/test
Tests/harnesses/test-store.sh                                                # an app test, by its harness
node --test Tests/ProceduralTests.js
python3 Tests/test_lint.py
```

- Harnesses that read `build/existing/swiftpm/debug` test the last debug build, not your edits. Rebuild first.
- `Tests/StoreTests.swift` doesn't discover tests: a new function runs only once it is in the list in `main()` or in `apart`.
- To run the app, give it its own data folder: `HASH_DATA_DIR=/tmp/hash-test Hash.app/Contents/MacOS/Hash`.

## How it fits together

- `App/main.swift` starts Chromium, whose message loop runs the app. Work on the profile's files goes before
  `HashEngineRuntime.initialize`, while Chromium has none of them open.
- `AppDelegate` owns `AppComposition` (clock, flags, `SidebarStore`, sync) and the windows. Tests build the same
  composition on a `ManualScheduler`.
- `SidebarStore` is the single source of truth. Change its state through its methods: structural changes end in `touch()`,
  which bumps `revision` and saves. `MainWindowController.observeStore()` sees that and calls `refresh()`.
- Each `MainWindowController` has its own `BrowserManager`, which owns the live pages (`TabRuntime`) and is the engine's
  `HashBrowserDelegate`. A tab is a `SidebarItem` in the store, and may have no live page.
- The interface says "profile", the code often says "space": each profile has one `Space`, its list of tabs. Incognito and
  Blank Windows have a `Space` of their own.

## Product

- Dia is the reference for looks and behaviour. Don't invent designs.
- No AI of any kind, no telemetry, no account. A new connection to the internet needs a setting and a line in PRIVACY.md.
- Keep it simple.

## Layers

1. **Decisions go in HashCore**, with a test. It never imports AppKit, SwiftUI, UIKit or HashEngine (`scripts/lint.py` checks). Its API is `public`.
2. **Split a type that needs AppKit for part of its job.** The value goes in HashCore and the AppKit side becomes an
   extension in the app: `KeyChord` and `Shortcut`, `FaviconKey` and `FaviconCache`.
3. **A decoder reads only its own file.** A migration that needs anything else takes it as an argument.
4. **Data-folder formats don't change by accident.** `Fixtures/Model` in HashCore's tests pins them.
5. **AppKit over SwiftUI** for anything new.

## Tests

1. A bug fix comes with a test that fails without it. Write it first.
2. A feature comes with tests that pin what it does.
3. When a pinned test fails, fix the change, not the test. `scripts/promises.py --update` is only for a behaviour that is meant to change.
4. Run `scripts/build.sh debug` and `scripts/test.sh` before you call something done.

## Build

- After changing the app, run `scripts/build.sh`: the owner tests `Hash.app` in the project's root.
- Ship only with `scripts/release.sh`, which makes the disk image, and only when the owner says so ([docs/releasing.md](docs/releasing.md)).
- Never rebuild Chromium. The engine is prebuilt ([docs/chromium-engine.md](docs/chromium-engine.md)).
- `scripts/build.sh` rewrites names from `HashEngine.h` to the engine's `Pst…`. Don't use those names for anything else.

## Not in HashCore yet

Move a piece when a change touches it anyway: `Services/SuggestionEngine.swift`, `Services/SidebarStore.swift`,
`Services/SidebarIntegrity.swift`, `App/KeyBindings.swift`, `Services/Import/`, `UI/Windows/ExtensionLaunch.swift` and
`Services/DevToolsToggle.swift`.
