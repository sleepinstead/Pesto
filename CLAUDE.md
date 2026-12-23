# Pesto: notes for coding agents

[docs/development.md](docs/development.md) has the layout and the build, [docs/testing.md](docs/testing.md) the test rules, and
[CONTRIBUTING.md](CONTRIBUTING.md) what fits. This file holds the rules that are easy to break.

## Product

- Dia is the reference for looks and behaviour. Don't invent designs.
- No AI of any kind, no telemetry, no account. A new connection to the internet needs a setting and a line in PRIVACY.md.
- Keep it simple.

## Layers

1. **Decisions go in PestoCore**, with a test. It never imports AppKit, SwiftUI, UIKit or PestoEngine (`scripts/lint.py` checks). Its API is `public`.
2. **Split a type that needs AppKit for part of its job.** The value goes in PestoCore and the AppKit side becomes an
   extension in the app: `KeyChord` and `Shortcut`, `FaviconKey` and `FaviconCache`.
3. **A decoder reads only its own file.** A migration that needs anything else takes it as an argument.
4. **Data-folder formats don't change by accident.** `Fixtures/Model` in PestoCore's tests pins them.
5. **AppKit over SwiftUI** for anything new.

## Tests

1. A bug fix comes with a test that fails without it. Write it first.
2. A feature comes with tests that pin what it does.
3. When a pinned test fails, fix the change, not the test. `scripts/promises.py --update` is only for a behaviour that is meant to change.
4. Run `scripts/build.sh debug` and `scripts/test.sh` before you call something done.

## Build

- After changing the app, run `scripts/build.sh`: the owner tests `Pesto.app` in the project's root.
- Ship only with `scripts/release.sh`, which makes the disk image, and only when the owner says so ([docs/releasing.md](docs/releasing.md)).
- Never rebuild Chromium. The engine is prebuilt ([docs/chromium-engine.md](docs/chromium-engine.md)).
- `scripts/build.sh` rewrites names from `PestoEngine.h` to the engine's `Pst…`. Don't use those names for anything else.

## Not in PestoCore yet

Move a piece when a change touches it anyway: `Services/SuggestionEngine.swift`, `Services/SidebarStore.swift`,
`Services/SidebarIntegrity.swift`, `App/KeyBindings.swift`, `Services/Import/`, `UI/Windows/ExtensionLaunch.swift` and
`Services/DevToolsToggle.swift`.
