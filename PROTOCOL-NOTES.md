# Buds4 Pro protocol notes (from Samsung's plugin)

Source: `com.samsung.accessory.budsunitemgr` 9.0.10 (Galaxy S22+), decompiled with JADX on 2026-12-20.
Message IDs are the byte after the `FD size size` header. Values not yet tested on the buds unless marked.

## Commands the phone sends

| What | ID | Payload | Notes |
|---|---|---|---|
| Noise mode | `0x78` | `[mode]` 0 off, 1 ANC, 2 ambient | Tested, works on iPhone |
| ANC level | `0x83` | `[level]` 0–4 | 5 steps (`max_anc_level` = 4) |
| Ambient level | `0x84` | `[level]` 0–4 | 5 steps (`max_ambient_sound_level` = 4) |
| Ambient on/off (legacy) | `0x80` | `[0/1]` | |
| EQ preset | `0x86` | `[preset]` | Tested, works on iPhone |
| Custom EQ | `0x89` | `[9, b63, b125, b250, b500, b1k, b2k, b4k, b8k, b16k]` | 9 bands, signed bytes −10…+10 (Samsung slider 0–20, value−10). Samsung first selects preset 6 (Custom) with 0x86, sends at most every 200 ms. Hush does the same; not yet confirmed by ear |
| Request custom EQ presets | `0x69` | none | Buds reply with `[numPresets, numBands, values…]` |
| 360 Audio | `0x7C` | `[spatial 0/1, headTracking 0/1]` | **Two bytes.** Hush currently sends one |
| Game mode | `0x87` | 2-byte little-endian flags | |
| Siren detect | `0xDE` | `[0/1]` | |

## Status the buds send (`MsgStatusUpdate`)

Bytes in order: revision, battery L, battery R (≥101 means unknown), coupled, primary bud,
placement (high nibble L, low nibble R; 1 = worn), battery case (101 = unknown),
charging flags (`0x10` left, `0x04` right, `0x01` case).

## 360 Audio

The phone does the head tracking: the plugin ships `libRelativeQuat.so`
(`com.samsung.sht.sensor.RelativeQuat`: `setQuatHead2Buds`, `update`, `getRelativeQuat`) and
hands spatial rendering to Samsung's SoundAlive (`com.sec.android.app.soundalive.SPATIAL_AUDIO_SETTINGS`).
An iPhone can toggle the flags but can't do the rendering, so expect little or no audible change.

## Still open

- Custom EQ gain range per band (check with an HCI snoop log while moving the sliders).
- Whether the buds send `MsgStatusUpdate` over BLE, or only over classic Bluetooth (SPP).
