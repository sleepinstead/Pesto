# Privacy policy

Last updated: 23 December 2026

Pesto has no account, no server and no telemetry. The people who make Pesto receive no data about you or your browsing.

## What stays on your Mac

History, bookmarks, tabs, cookies, saved passwords, downloads, notes and settings are in
`~/Library/Application Support/Pesto`. So are Pesto's logs and its performance records, which hold timings and crash
details. Nothing sends them anywhere. **Help → Troubleshooting → Export Diagnostics** makes a file from them, and only you decide
whether to share it.

Passwords and cookies are encrypted. In a build signed with an Apple Developer ID the key is in your Keychain. In an
unsigned build it is a publicly known key, so anyone who can read your files can read them.

Delete that folder to erase everything Pesto has stored. **Settings → Privacy** clears browsing data piece by piece.

## What connects to the internet

Websites you open receive what any browser sends: your IP address, the browser's version and language, and their own
cookies. Pesto also makes these connections itself:

| Connection | Goes to | When | Turn it off |
|---|---|---|---|
| Search | The search engine you chose | You search | Choose another engine |
| Search suggestions | The same | You type, if turned on (off by default); never in an incognito window | Settings → General |
| Safe Browsing | Google | Only in a build made with a Google API key: lists download in the background, and for a match, part of a hashed address is sent | `pesto://settings/security` |
| Updates to Pesto | GitHub, which sees your IP address and that Pesto asked. No version, ID or cookie is sent | Once a day, at launch while an update is waiting, and when you ask. The update itself downloads only when you click **Update** | Settings → General → Updates |
| Extensions | Google's Web Store and each extension's update address | You install one, and for updates | Remove the extension |
| Widevine, Google's module for protected music and video | Google, which sees your IP address and that Pesto asked. No ID or cookie is sent | Only if you turn it on (off by default): once then, and once a week for a newer version | Settings → Privacy |
| Block lists | GitHub, EasyList, AdGuard and other list hosts | At launch and every few hours, if blocking is on | Settings → Privacy |
| Secure DNS | Your DNS provider, or one you choose | Any site opens | Settings → Privacy |
| Website icons | The website itself, without cookies | For a tab, favorite, Home link or site you visited that has no icon yet, such as after an import; never in an incognito window | |
| Hover previews | The service in the tab, with your sign-in there | While the preview is on | Settings → Tabs |

Extensions you install run their own code and have their own privacy policies.

## Sync

Sync is off until you turn it on in **Settings**. It then keeps a copy of your sidebar, settings and shortcuts in a folder
you choose, such as one in iCloud Drive or Dropbox. It never includes passwords, cookies or history. Apple's or the folder provider's terms apply to
that copy.

## Permissions

macOS asks before Pesto uses your camera, microphone, location, Bluetooth or local network. Pesto asks for them only when
a website does, and each website needs your permission too.

## Importing

An import reads the browser you pick, on your Mac. Nothing from it is uploaded.

## Children

Pesto collects no personal data from anyone, children included.

## Your rights

Laws such as the GDPR and CCPA give you rights over data a company holds about you. The people who make Pesto hold none. For data held by
a website, search engine or extension, ask its owner.

## Changes and questions

Changes to this policy appear in this file, with a new date. Ask questions in this repository's issue tracker.
