# Buds4 Pro protocol notes

[Back to the README](../README.md)

These are independent, unofficial notes for interoperability. They describe message formats in our own words and contain no Samsung code. Sending untested values to your earbuds is at your own risk.

## Transport

Hush uses a vendor BLE service:

| Item | UUID |
|---|---|
| Service | `A7A473E9-19C6-491B-AEA6-7EA92B8F043A` |
| Write characteristic | `A7A48311-19C6-491B-AEA6-7EA92B8F043A` |
| Notify characteristic | `A7A48322-19C6-491B-AEA6-7EA92B8F043A` |

Each packet is laid out as:

```
FD | size low | size high and flags | message ID | payload | CRC low | CRC high | DD
```

- Size counts the message ID, payload and 2 CRC bytes. It uses the low 10 bits.
- In the third byte, `0x10` marks a response and `0x20` a fragment.
- The checksum is CRC-16/XMODEM (polynomial `0x1021`, initial value 0) over the message ID and payload.

For example, ANC on is message `0x78` with payload `01`. After connecting, Hush sends `0x88` with payload `01 01 22` to introduce itself.

Framing and several message IDs were learned with help from [GalaxyBudsClient](https://github.com/timschneeb/GalaxyBudsClient) (GPLv3). See [NOTICE.md](../NOTICE.md).

## Source of the tables below

`com.samsung.accessory.budsunitemgr` 9.0.10 (Galaxy S22+), examined with JADX on 2026-12-20.
Message IDs are the byte after the `FD size size` header. Values not yet tested on the buds unless marked.

## Commands the phone sends

| What | ID | Payload | Notes |
|---|---|---|---|
| Noise mode | `0x78` | `[mode]` 0 off, 1 ANC, 2 ambient | Tested, works on iPhone |
| ANC level | `0x83` | `[level]` 0–4 | Tested, works on iPhone. 5 steps (`max_anc_level` = 4) |
| Ambient level | `0x84` | `[level]` 0–4 | Tested, works on iPhone. 5 steps (`max_ambient_sound_level` = 4) |
| Ambient on/off (legacy) | `0x80` | `[0/1]` | |
| EQ preset | `0x86` | `[preset]` | Tested, works on iPhone |
| Custom EQ | `0x89` | `[9, b63, b125, b250, b500, b1k, b2k, b4k, b8k, b16k]` | 9 bands, signed bytes −10…+10 (Samsung slider 0–20, value−10). Samsung first selects preset 6 (Custom) with 0x86, sends at most every 200 ms. Hush does the same; not yet confirmed by ear |
| Request custom EQ presets | `0x69` | none | Buds reply with `[numPresets, numBands, values…]` |
| 360 Audio | `0x7C` | `[spatial 0/1, headTracking 0/1]` | Two bytes. Hush always sends head tracking as 0, except in the Bluetooth lab's test |
| Find sound start / stop | `0xA0` / `0xA1` | none | |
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
- Whether the buds ever send `MsgStatusUpdate` over BLE. None arrived in testing, so it may only be sent over classic Bluetooth (SPP).
