# Contributing

Bug reports with steps to repeat them are the most useful thing you can send. Code is welcome within a few rules.

## What fits

- **Simple first.** Dia is the reference for how things look and behave. Arc is the reference for the few features Dia lacks.
- **No AI**, in the cloud or on the device.
- **Private.** No account, no telemetry, and no new connection without a setting and a line in [PRIVACY.md](PRIVACY.md).
- **Native.** The interface is AppKit, with SwiftUI where it is already used. Pages are Chromium.

Open an issue before you build anything bigger than a bug fix.

## Set up

```sh
scripts/build.sh debug
scripts/test.sh
```

[docs/development.md](docs/development.md) explains the layout, the build and how to run a test copy beside your own Pesto.

## Send a change

1. Keep it to one thing.
2. Add a test. A bug fix needs one that fails without the fix ([docs/testing.md](docs/testing.md)).
3. Run `scripts/test.sh`.
4. Add a screenshot for anything visible, in light and dark.
5. Say what you changed, why, and how you tried it.

By sending a change you agree that it is published under the [MIT licence](LICENSE), and that you have the right to send it.
Name the source and licence of anything you didn't make, and add it to [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

Everyone here follows the [code of conduct](CODE_OF_CONDUCT.md). Report vulnerabilities as [SECURITY.md](SECURITY.md) says.
