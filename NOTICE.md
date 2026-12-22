# Notices and credits

## Hush

Copyright (C) 2026 apoorvachandarp. Licensed under the GNU General Public License, version 3 only (`GPL-3.0-only`). The full text is in [LICENSE](LICENSE).

## GalaxyBudsClient

- Project: <https://github.com/timschneeb/GalaxyBudsClient>
- Authors: Tim Schneeberger and the GalaxyBudsClient contributors
- Licence: [GNU General Public License v3](https://github.com/timschneeb/GalaxyBudsClient/blob/master/LICENSE)

Hush's understanding of the Galaxy Buds protocol, including message framing, checksums and message IDs, came in part from studying a build of GalaxyBudsClient 5.2.1 and its live output in December 2026. Hush is a separate app written in Swift for iOS, and it doesn't include GalaxyBudsClient's binaries or artwork. It uses the same licence so that any part considered derived from GalaxyBudsClient stays under GPLv3.

GalaxyBudsClient's authors don't maintain or endorse Hush.

## Samsung

Some message IDs and value ranges were learned by examining Samsung's Android plugin for the earbuds, for interoperability. [The protocol notes](docs/PROTOCOL.md) describe those findings. This repository doesn't contain Samsung source code, decompiled code, binaries, firmware or artwork, and the GPL licence here gives no rights to any Samsung material.

Hush is not made by, affiliated with or endorsed by Samsung. Samsung and Galaxy Buds are trademarks of Samsung Electronics Co., Ltd., used here only to say which earbuds the app works with.

## Apple

Hush uses Apple's system frameworks and refers to SF Symbols by name. Neither is included in this repository, and both remain under Apple's own terms.

## Other dependencies

None. Hush uses no third-party packages, and its Calm sounds are generated in code, not recorded.
