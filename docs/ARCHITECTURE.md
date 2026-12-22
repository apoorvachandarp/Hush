# Architecture

[Back to the README](../README.md)

Hush is a SwiftUI app for iOS 17 and later with no third-party packages. The Xcode project uses a synchronized folder, so Swift files added to `Hush/` join the build automatically.

## Overview

```mermaid
flowchart LR
    UI[SwiftUI screens] --> BM[BudsManager]
    Siri[Siri and Shortcuts] --> BM
    BM --> BP[BudsPacket]
    BM <-->|Bluetooth LE| Buds[Earbuds]
    UI --> Audio[NoisePlayer and MusicPlayer]
    Audio -->|Normal iPhone audio| Buds
```

Controls and audio take separate routes. `BudsManager` sends commands over BLE, while music and Calm sounds use the iPhone's normal Bluetooth audio connection.

## Files

| File in `Hush/` | Purpose |
|---|---|
| `HushApp.swift` | App entry point, tabs and shared objects |
| `BudsManager.swift` | Connection, commands, battery, signal strength and saved settings |
| `BudsProtocol.swift` | Modes, presets, message IDs, and packet encoding and decoding |
| `Intents.swift` | Siri and Shortcuts action |
| `SetupView.swift` | One-time connection steps |
| `HomeView.swift` | Sound screen and settings sheet |
| `CustomEQ.swift` | Custom equalizer curves and their storage |
| `FindView.swift` | Earbud distance and find sound |
| `CalmView.swift`, `NoisePlayer.swift` | Calm screen and its sound generator |
| `MusicView.swift`, `MusicPlayer.swift` | Music screen, queue and playback |
| `AboutView.swift` | Version, appearance and licence |
| `DebugView.swift`, `DebugLab.swift` | Bluetooth lab |
| `Theme.swift` | Colours, backgrounds and shared controls |

## Connection

These behaviours were found by testing on an iPhone 13:

1. **iOS hides paired earbuds.** Their connectable BLE signal isn't visible to apps while they're paired for audio, so setup scans while they're forgotten.
2. **Saved identifiers keep working.** Hush stores each earbud's Core Bluetooth identifier. After re-pairing, it reconnects with `retrievePeripherals(withIdentifiers:)` and no scan.
3. **iOS's automatic reconnect is slow.** Hush also retries every 4 seconds, and reads a small characteristic (`2A29`) when it has one to prompt iOS. It stops after about 30 minutes.

Hush can link to both earbuds, but sends each command to only one. The app declares the `bluetooth-central` background mode and uses Core Bluetooth state restoration.

A command method such as `setMode` returns `false` when no earbud is ready, and the UI then shows an alert. A `true` result means the write was handed to iOS, not that the earbuds confirmed the change.

## Battery and distance

Battery levels come from the standard BLE Battery Service. Its presentation format descriptor identifies left, right or case. Hush can also decode Samsung's own status messages, but none have arrived over BLE in testing.

Find reads signal strength once a second and smooths it. Walls, bodies and cases affect the signal, so its distance steps are only estimates.

## Audio

- **Calm** generates samples live with `AVAudioSourceNode`, so there is no loop point. With 360 sound on, four generators are placed around the listener.
- **Music** stores bookmarks to the chosen files and plays them in place. With 360 sound on, playback goes through `AVAudioEnvironmentNode`.
- Starting one pauses or stops the other.

## Storage

Preferences, custom curves and earbud identifiers are kept in `UserDefaults`. Songs placed in Hush's own `Music` folder through the Files app also join the queue.

## Simulator launch options

These are used for screenshots. `-tab` works in Debug builds, and the others only in the simulator.

| Option | Example | Effect |
|---|---|---|
| `-tab` | `-tab calm` | Opens `sound`, `calm`, `music`, `about` or `setup` |
| `-fakeBattery` | `-fakeBattery "82,79c,64"` | Left, right and case levels; `c` means charging |
| `-fakeSignal` | `-fakeSignal "50,85"` | Left and right signal of −50 and −85 dBm |
| `-demoCurves` | `-demoCurves YES` | Adds two custom curves if there are none |

```sh
xcrun simctl launch booted dev.hush.budsapp -tab sound -fakeBattery "82,79c,64"
```

There are no automated tests yet.
