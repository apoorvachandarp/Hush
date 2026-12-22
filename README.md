# Hush

An unofficial iPhone app for controlling **Samsung Galaxy Buds4 Pro**. Switch between noise cancelling, ambient sound and off, shape the equalizer, check battery and find a lost earbud, all without a Samsung phone.

Samsung has no iPhone app for these earbuds. Hush talks to them directly over Bluetooth Low Energy (BLE).

> [!NOTE]
> Hush is a personal project at version 0.1. It has been tested on one iPhone 13 with one pair of Buds4 Pro. It is not made by, affiliated with or endorsed by Samsung.

<p>
  <img src="docs/images/sound.png" width="200" alt="Sound screen with battery levels, noise control modes and a custom equalizer curve">
  <img src="docs/images/calm.png" width="200" alt="Calm screen with six generated sounds and a sleep timer">
  <img src="docs/images/music.png" width="200" alt="Music screen with an empty song queue">
  <img src="docs/images/setup.png" width="200" alt="Setup screen listing the three connection steps">
</p>

*Taken in the iOS Simulator with sample battery levels and equalizer curves.*

## Features

| Screen | What it does |
|---|---|
| **Sound** | ANC, Ambient and Off, each of the first two with 5 strength levels. Battery levels. Six equalizer choices, plus up to 5 custom 9-band curves. |
| **Find** | Shows roughly how close each connected earbud is, and plays a loud sound on the earbuds. Opens from the arrow button beside the battery levels. |
| **Calm** | Endless brown, pink and white noise, fire, thunder and wind, all generated on the phone. Includes a sleep timer and optional 360 sound. |
| **Music** | Plays MP3, FLAC and AAC/M4A files from the Files app, with a queue, shuffle, repeat and optional 360 sound. |
| **About** | Version, light or dark appearance, and licence information. |

Hush also adds a **Set noise control** action to Siri and Shortcuts. Try "Set Hush to Noise cancelling".

### What works, and what doesn't yet

| Feature | Status |
|---|---|
| ANC, Ambient, Off and strength levels | Works on real earbuds |
| Equalizer presets | Works on real earbuds |
| Battery for both earbuds | Works on real earbuds |
| Custom equalizer curves | Sent to the earbuds, but not yet confirmed by ear |
| Charging indicator | Doesn't work: the earbuds haven't sent charging status over BLE in testing |
| 360 sound | Made by the iPhone for Hush's own Calm and Music audio. It doesn't affect other apps and has no head tracking |
| Changes made on the earbuds themselves | Not shown: Hush displays the last mode it set |
| Other Galaxy Buds models | Untested |

ANC needs both earbuds in your ears.

## Quick start

There is no App Store version, so you build Hush yourself with a Mac and Xcode. A free Apple account is enough.

```sh
git clone https://github.com/apoorvachandarp/Hush.git
cd Hush
open Hush.xcodeproj
```

1. In Xcode, select the **Hush** target, open **Signing & Capabilities**, choose your own team and change the bundle identifier to something unique.
2. Connect your iPhone (iOS 17 or later), select it as the destination and press **Run**.
3. Follow the one-time setup in the app. **You'll need to make the iPhone forget the earbuds, then pair them again at the end.**

The [setup guide](docs/SETUP.md) covers every step and common problems.

## Documentation

- [Setup and troubleshooting](docs/SETUP.md): build, install, connect and fix problems
- [Architecture](docs/ARCHITECTURE.md): how the code is organised and how the connection works
- [Protocol notes](docs/PROTOCOL.md): the Bluetooth messages Hush uses
- [Notices and credits](NOTICE.md): licensing, sources and trademarks

## Privacy

Hush has no accounts, analytics or ads, and its code makes no network requests. Settings, equalizer curves, the song list and the earbuds' Bluetooth identifier are stored by the app on your iPhone.

## Contributing

Bug reports and pull requests are welcome. For connection problems, include your iPhone model, iOS version, earbud model and the log from the [Bluetooth lab](docs/SETUP.md#bluetooth-lab). Check the log first, as it can include your earbuds' name, which may contain your own.

Contributions are accepted under the same licence as the project. Please don't submit Samsung code, firmware or artwork, or code whose licence isn't compatible with GPL-3.0.

## Licence

Copyright (C) 2026 apoorvachandarp

Hush is free software: you can redistribute it and modify it under the terms of the [GNU General Public License, version 3](LICENSE) only. It comes with **no warranty**, to the extent the law permits. If you distribute Hush or a modified version, including as a built app, the licence requires you to offer the matching source code under the same terms.

Protocol knowledge came in part from [GalaxyBudsClient](https://github.com/timschneeb/GalaxyBudsClient), which is also under GPLv3. See [NOTICE.md](NOTICE.md).

Samsung and Galaxy Buds are trademarks of Samsung Electronics Co., Ltd. iPhone, Siri and Xcode are trademarks of Apple Inc.
