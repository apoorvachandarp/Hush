# Setup and troubleshooting

[Back to the README](../README.md)

## What you need

- A Mac with Xcode 16 or later (last built with Xcode 27.2)
- An iPhone running iOS 17 or later
- Galaxy Buds4 Pro
- An Apple account, free or paid
- A cable to connect the iPhone to the Mac the first time

The simulator can show the interface, but it can't connect to earbuds.

## 1. Build and install

1. Clone the project and open it:

   ```sh
   git clone https://github.com/apoorvachandarp/Hush.git
   cd Hush
   open Hush.xcodeproj
   ```

2. In Xcode, open **Settings → Accounts** and add your Apple account if it isn't there.
3. Select the **Hush** project, then the **Hush** target, then **Signing & Capabilities**.
4. Choose your own **Team**. The project lists the original developer's team, which won't work for you.
5. Change the **Bundle Identifier** from `dev.hush.budsapp` to something unique, such as `com.yourname.hush`.
6. Connect the iPhone and tap **Trust** if asked.
7. If asked, turn on **Settings → Privacy & Security → Developer Mode** on the iPhone and restart it.
8. Select the iPhone as the run destination and press **Run** (⌘R).
9. If iOS blocks the app as an untrusted developer, open **Settings → General → VPN & Device Management** on the iPhone and trust your account.

With a free Apple account, the app stops opening after 7 days. Run it from Xcode again to renew it. If you keep the same bundle identifier and don't delete the app, your settings stay.

### Check that it compiles, without an iPhone

```sh
xcodebuild -project Hush.xcodeproj -scheme Hush \
  -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

## 2. Connect the earbuds

You do this once. iOS hides the earbuds' control signal from apps while they're paired to the iPhone, so Hush has to find them while they're unpaired.

1. Open Hush and allow Bluetooth when asked.
2. In the iPhone's **Settings → Bluetooth**, tap **ⓘ** beside the earbuds, then **Forget This Device**.
3. Return to Hush and tap **I've forgotten them**.
4. Put the earbuds in your ears. If nothing happens within 20 seconds, put them in pairing mode.
5. When Hush moves to step 3, go back to **Settings → Bluetooth** and tap the earbuds to pair them for audio.
6. Return to Hush and tap **Done**.

Hush remembers the earbuds and reconnects without repeating this. After you open the case, reconnecting usually takes 30 to 45 seconds.

## 3. Siri and Shortcuts

Open Hush once after installing it. Then you can:

- Say "Set Hush to Noise cancelling", "Set Hush to Ambient sound" or "Switch Hush to Off".
- Add **Set noise control** to a shortcut or automation in the Shortcuts app.
- Assign that shortcut to the Action button, on iPhones that have one.

If the earbuds aren't connected, the action waits up to 10 seconds and then tells you.

## Troubleshooting

### Hush can't find the earbuds during setup

- Check that they're forgotten in **Settings → Bluetooth**, not just disconnected.
- Turn off Bluetooth on other phones, tablets or computers they're paired with, in case they connect there first.
- Put the earbuds in pairing mode and keep them near the iPhone.
- Tap **Not now**, then start setup again from the status button on the Sound screen.

### "Bluetooth not allowed"

Open the iPhone's **Settings → Privacy & Security → Bluetooth** and turn on Hush.

### Status stays on "Connecting"

Take the earbuds out of the case and wait about a minute. If that doesn't help, close and reopen Hush. As a last resort, tap the status button on the Sound screen, choose **Forget these Buds**, and repeat the connection steps.

### ANC doesn't seem to do anything

ANC needs both earbuds in your ears.

### Hush shows the wrong mode

If you change the mode on the earbuds or another device, Hush doesn't know. Tap the mode you want in Hush to bring them back in line.

### A song is dimmed and skipped

Hush plays songs from their original place and doesn't copy them. If a file is moved, renamed, edited or deleted, remove it from the queue and add it again.

## Bluetooth lab

The lab shows a live Bluetooth log and lets you try different connection methods. On the **About** screen, tap **Build** six times quickly, then open **Bluetooth lab**. Use the share button to export the log.

Its commands go to the real earbuds. The log can include device names and partial Bluetooth identifiers, so read it before sharing.
