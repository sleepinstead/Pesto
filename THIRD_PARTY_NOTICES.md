# Third-party notices

Pesto's own code is under the [MIT licence](LICENSE). It contains the work below, under its own licences. The full
texts are in `resources/licenses`, `resources/blocklist/NOTICE.txt` and, for the engine, on Pesto's `pesto://credits` page.

| Work | Used for | Copyright | Licence |
|---|---|---|---|
| [Cra](https://github.com/crabrowser/cra) | The browser Pesto is built from, and its prebuilt engine | Victor Kildahl | MIT |
| [Chromium](https://www.chromium.org) 159.0.8154.113 and its libraries | The engine | The Chromium Authors and others | BSD 3-Clause and others |
| [FFmpeg](https://ffmpeg.org), as part of Chromium | Audio and video | The FFmpeg developers | LGPL 2.1 or later |
| [ungoogled-chromium](https://github.com/ungoogled-software/ungoogled-chromium) | Patches that turn off Google services | The ungoogled-chromium Authors | BSD 3-Clause |
| [Ionicons](https://ionic.io/ionicons) | Icon font | Ionic | MIT |
| [Gabarito](https://github.com/naipefoundry/gabarito) | Headlines on the welcome pages | The Gabarito Project Authors | SIL Open Font License 1.1 |
| [Feather](https://feathericons.com) | Icons | Cole Bemis | MIT |
| [AdAway hosts](https://github.com/AdAway/adaway.github.io) | Built-in block list, reduced to domains | Kicelo, Dominik Schuermann and contributors | CC BY 3.0 |
| [Anudeep's Blacklist](https://github.com/anudeepND/blacklist) | Built-in block list, reduced to domains | Anudeep ND | MIT |
| [browser-logos](https://github.com/alrra/browser-logos) and the browsers' own icons | Naming the browsers you can import from | Their owners | `resources/licenses/browser-logos.txt` |
| [gilbarbara/logos](https://github.com/gilbarbara/logos) | Site logos in the first launch's pictures | Gil Barbara; the marks are their owners' | CC0 1.0, `resources/licenses/site-logos.txt` |

Pesto downloads other block lists (EasyList, uBlock filters, AdGuard and more) from their authors while it runs. It doesn't
include them. Their licences are on the authors' sites.

## Source code of the engine

Chromium's source is at <https://chromium.googlesource.com/chromium/src>, tag `159.0.8154.113`, FFmpeg's among it. Pesto's changes are in
`engine/chromium`, and `scripts/build-chromium.sh` builds the engine from both, so you can change FFmpeg or any other library and use your own build.

## Codecs

The engine plays H.264 and AAC, which are covered by patents in some countries. Anyone who distributes Pesto is responsible for any
patent licence that needs.

## Trademarks

Product names and logos belong to their owners. Pesto uses them only to name the product they stand for. No endorsement is implied.
