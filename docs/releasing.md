# Releasing

1. Set the version in `VERSION` and describe it in `CHANGELOG.md`: one `-` line for each change. The first six show in Pesto's
   update dialog.
   The last two numbers stop at 9: after 0.0.9 comes 0.1.0, then 0.1.1, and after 0.9.9 comes 1.0.0.
2. Commit, and push to `main`.
3. Check, test, build and package: `scripts/release.sh`.
4. Open `build/dist/Pesto-<version>.dmg` once, on a Mac that has never run Pesto if you can.
5. Publish: `scripts/release.sh --publish`. It needs the [GitHub CLI](https://cli.github.com), signed in.

The third step stops at the first thing that is wrong: a missing security fix in the engine, a lint finding, a failing test, a broken
signature. It writes `Pesto-<version>.dmg`, `Pesto-<version>.zip` and `SHA256SUMS.txt` to `build/dist`, with `scripts/package.sh`. A test
that can't pass on your Mac is named in `PESTO_KNOWN_FAILURES`: `PESTO_KNOWN_FAILURES='Emoji label' scripts/release.sh`.

## Updates

People get a new version from this repository's GitHub releases. Pesto looks once a day, and updates from the zip.

A version with a `-`, such as `1.2.0-beta.1`, is published as a pre-release, and so is any version with
`scripts/release.sh --publish --prerelease`. Only people with **Get beta versions** on see it.

Pesto installs an update only when the zip matches the SHA-256 checksum GitHub lists for it, the app inside has the same bundle
identifier and the release's version, and its signature is whole. A copy signed with a Developer ID also refuses an app from another
team, so don't change teams. Changing the bundle identifier stops updates for everyone who has the old one.

## Sign and notarize

Without a signature macOS refuses the app on other Macs until the user allows it in **System Settings → Privacy & Security**, and
Pesto can't use the Keychain. Signing needs a paid Apple Developer account.

1. Create a **Developer ID Application** certificate in Xcode (**Settings → Accounts → Manage Certificates**).
2. Store notarization credentials once. Apple asks for an app-specific password:

   ```sh
   xcrun notarytool store-credentials pesto
   ```

3. Release with both:

   ```sh
   PESTO_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" NOTARY_KEYCHAIN_PROFILE=pesto scripts/release.sh
   ```

The script signs every program in the app with the hardened runtime, gives each helper only the entitlements Chrome gives its own
(`scripts/helper-entitlements.sh`), checks the result (`scripts/check-hardened-runtime.sh`), and staples Apple's ticket.

## Phishing and malware warnings

Google Safe Browsing works only with an API key. Create one in the [Google Cloud console](https://console.cloud.google.com), turn on
the **Safe Browsing API** for it, and build with it:

```sh
PESTO_GOOGLE_API_KEY=your-key scripts/build.sh
```

The key ends up readable inside the app, as in every browser. Limit it to the Safe Browsing API, and never commit it.

## Publish an engine

`scripts/fetch-engine.sh` downloads the engine from a release of its own, so others can build Pesto. For a new one, attach
`pesto-engine-<version>-arm64.tar.xz` to a release named `engine-<version>`, marked as a pre-release so it doesn't become the latest
version, and pin its version and checksum in the script.
