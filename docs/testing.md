# Testing

```sh
scripts/build.sh debug    # once, and after changing the app: the view tests link to it
scripts/test.sh           # everything
scripts/test.sh core      # PestoCore and the script tests, without the engine: what CI runs
Tests/smoke-launch.sh     # starts the real app three times and checks that it opens a page and quits cleanly
scripts/fuzz.sh           # the importers on damaged files, under AddressSanitizer
```

| Tests | Where |
|---|---|
| Rules, models and file formats | `Packages/PestoCore/Tests`, in Swift Testing |
| App code against stand-ins, and views drawn off screen | `Tests/*.swift`, each built by its script in `Tests/harnesses` |
| Block-list scripts | `Tests/*.js` |
| The project's scripts and engine patches | `Tests/test_*.py` |

A new test needs a `suite` line in `scripts/test.sh`. `Tests/test_harnesses.py` fails when one is missing.

## Rules

1. **Test the decision.** Move it into PestoCore if a test can't reach it. Don't add test hooks to a window.
2. **A bug fix brings a test that fails without it.**
3. **No sleeps and no wall clock.** Pass a `ManualScheduler` and advance it.
4. **Real formats.** Test an importer on a made-up profile in `Tests/Fixtures/<Browser>`, in that browser's own format.
5. **Rewrite or delete a flaky test.** Never retry it.

## Pinned tests

A test that proves a fix carries a bug ID, `.bug(id: "bug-155")` or `// promise: bug-155` above a function in `Tests/`. The
comments in the code name the same IDs. A crash has a name, `crash-` and a few words.
`Tests/promises.lock` keeps a hash of each, and changing one fails until you run `scripts/promises.py --update`. Do that only when the
behaviour is meant to change.

## File formats

`Packages/PestoCore/Tests/PestoCoreTests/Fixtures/Model` holds current and older copies of the files in the data folder, each with what
Pesto saved after loading it. When a change makes one load differently, record the new result and say why.

## Lint

`scripts/lint.py` finds mistakes that have shipped before. Its header describes each rule. `Tests/lint-baseline.txt` lists old
findings and only ever gets shorter.
