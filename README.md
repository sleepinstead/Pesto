<p align="center"><img src="resources/brand/pesto.png" width="96" height="96" alt=""></p>
<h1 align="center">Pesto</h1>
<p align="center">A quiet, private browser for the Mac. Vertical tabs, spaces and split view, with no AI and no account.</p>

Pesto is a native macOS app (AppKit and SwiftUI) on the Chromium engine.

## Features

- **Sidebar tabs**: favorites, pinned tabs, folders and tab groups, in spaces with their own color and profile.
- **Split view**: up to four pages side by side or stacked. More if you turn it on.
- **Command bar**: open, search, and run any command from <kbd>⌘T</kbd> or <kbd>⌘L</kbd>.
- **Peek and Little Windows**: look at a link without leaving the page.
- **Home page**: your background, your widgets, your links.
- **Reader, notes, capture tools and Picture in Picture**, built in.
- **Chrome extensions** from the Chrome Web Store.
- **Import** from Arc, Dia, Chrome, Safari, Firefox and other browsers.
- **Updates** from this repository's releases, checked before they are installed.

### Privacy

- No account, no telemetry, no usage reports.
- No AI: Chromium's generative features and model downloads are switched off at launch.
- Ad and tracker blocking, cookie banner blocking and fingerprinting protection.
- Search suggestions are off until you turn them on.

[PRIVACY.md](PRIVACY.md) lists every connection Pesto makes on its own.

## Requirements

| To use it | To build it |
|---|---|
| Apple silicon Mac | The same, with 10 GB free |
| macOS 14 or later | Xcode 16 or later |
| | Node.js 20 or later (`brew install node`) |

## Install

1. Download `Pesto-<version>.dmg` from [Releases](https://github.com/sleepinstead/Pesto/releases).
2. Open it and drag **Pesto** to **Applications**.
3. Open Pesto. If macOS refuses, click **Open Anyway** in **System Settings → Privacy & Security**.

Pesto then looks for a new version once a day and tells you in the sidebar. **Settings → General → Updates** has the switches.

### Build it yourself

```sh
scripts/build.sh
```

The first run downloads the engine (about 117 MB), and checks it. The finished `Pesto.app` lands in the
project folder. Drag it to **Applications** and open it.

To make a disk image to give to someone else, see [docs/releasing.md](docs/releasing.md).

> [!WARNING]
> A build that isn't signed with an Apple Developer ID can't use the Keychain. Cookies and saved passwords are then
> encrypted with a key that is publicly known. Don't save important passwords in an unsigned build.

## Use

| Shortcut | What it does |
|---|---|
| <kbd>⌘T</kbd> / <kbd>⌘L</kbd> | New tab / edit the address |
| <kbd>⌘S</kbd> | Show or hide the sidebar |
| <kbd>⌘D</kbd> | Pin or unpin the tab |
| <kbd>⌃⇧=</kbd> | Add a split view |
| <kbd>⌥⌘N</kbd> | New Little Window |
| <kbd>⇧⌘N</kbd> | New Incognito window |
| <kbd>⇧⌘2</kbd> | Capture |
| <kbd>⌘,</kbd> | Settings |

Every shortcut can be changed in **Settings → Shortcuts**. Your data is in `~/Library/Application Support/Pesto`.

## Project structure

```text
Sources/Pesto/            The app: windows, sidebar, settings, services
Sources/PestoEngine/      The Objective-C bridge to the engine
Packages/PestoCore/       Models, rules and file formats, with no interface code
engine/chromium/          Pesto's layer and patches for Chromium
resources/                Icons, block lists and fonts that ship in the app
scripts/                  Build, test, package and check
Tests/                    Tests that need more than PestoCore
docs/                     Guides for contributors
```

## Develop

```sh
scripts/build.sh debug    # a faster build, needed by the view tests
scripts/test.sh           # every test
scripts/test.sh core      # the ones that need no engine
```

Start with [CONTRIBUTING.md](CONTRIBUTING.md) and [docs/development.md](docs/development.md).

## Limits

- Security fixes in Chromium reach you only with a Pesto release that has a newer engine. `scripts/check-engine-update.sh`
  shows whether one is due.
- No phishing or malware warnings unless you build with a Google API key ([docs/releasing.md](docs/releasing.md)).
- Protected music and video (Spotify, Netflix and similar) plays only after you turn on **Settings → Privacy → Play protected
  music and video**. Pesto then gets Widevine from Google. It isn't part of Pesto, Pesto has no licence for it, and a service can still refuse.
- Apple silicon only.

## Legal

- [LICENSE](LICENSE): MIT, for Pesto's own code
- [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md): the work of others in Pesto
- [PRIVACY.md](PRIVACY.md), [TERMS.md](TERMS.md) and [SECURITY.md](SECURITY.md)

Pesto isn't affiliated with or endorsed by The Browser Company, Google or Apple. Arc, Dia, Chrome, Chromium, Safari and other names are trademarks of their owners and are used only to describe compatibility.
