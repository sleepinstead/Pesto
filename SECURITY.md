# Security

## Report a vulnerability

Report it privately: on this repository's **Security** tab, choose **Report a vulnerability**. Don't open a public issue.
Include Pesto's version (**Pesto → About Pesto**), your macOS version, and the steps or a page that shows the problem.

Expect a first answer within a week. You are credited when the fix is published, unless you'd rather not be.

## Supported versions

Only the newest version gets fixes. Pesto looks for it on GitHub once a day.

An update is installed only when it matches the SHA-256 checksum GitHub lists, has Pesto's bundle identifier and the release's
version, and has a whole signature. In a copy signed with a Developer ID it must also come from the same team. An unsigned copy
relies on GitHub and HTTPS alone.

## Scope

In scope is what Pesto adds to Chromium:

- the `pesto://` addresses and what a page or another app can reach through them
- import from other browsers
- extensions, live folder plugins and native messaging
- the layer and patches in `engine/chromium`, and the switches Pesto starts Chromium with
- the storage of passwords and cookies

Report a bug in Chromium itself to the
[Chromium project](https://www.chromium.org/Home/chromium-security/reporting-security-bugs/).

## What protects you

- Chromium's sandbox and site isolation are on for every page.
- Live folder plugins run in a process with no file or network access of its own, and reach only the sites you accepted.
- `scripts/fetch-engine.sh` refuses an engine whose contents differ from the pinned checksum.
- A signed build uses the hardened runtime. `scripts/check-hardened-runtime.sh` fails a build that asks for more than Chrome does.

## Known limits

- **Unsigned builds don't use the Keychain.** Passwords and cookies are encrypted with a publicly known key. Sign the app
  with a Developer ID before you trust it with passwords ([docs/releasing.md](docs/releasing.md)).
- **No phishing or malware warnings by default.** Google Safe Browsing needs an API key. Build with
  `PESTO_GOOGLE_API_KEY` set to turn it on ([docs/releasing.md](docs/releasing.md)).
- **The engine ages.** `scripts/check-engine-update.sh` lists security fixes in Chrome that the pinned engine lacks.
- **Chromium's component updates are off**, which also stops its certificate revocation list from updating between engine versions.
