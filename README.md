# BraveTube

YouTube on Android TV and Samsung TVs without ads. Runs YouTube's own TV page (`youtube.com/tv`) and removes the ad data before the page reads it. On Android it is an app (a WebView; Flutter only draws the loading and error screens), on Samsung a TizenBrew module.

The remote works as in YouTube's own app: Left/Right seek, Up/Down open its controls and related videos, Back leaves.

YouTube is never offered AV1, and VP9 only when the TV has a hardware decoder for it. On the TCL, AV1 video froze or stuttered while the audio played on; the same videos in VP9 play smoothly.

## TVs

| TV | Status |
|---|---|
| TCL 43P635 (Android 11, 32-bit) | Tested |
| Xiaomi Mi TV MOOR2 (Android 11, probably 32-bit) | Same Android version and remote keys; not tried on the real TV |
| Samsung Series 7 (Tizen, 2017 or newer) | TizenBrew module, see below; not tried on a real TV |

One APK carries both 32-bit (`armeabi-v7a`) and 64-bit (`arm64-v8a`) code, so it installs on either kind of TV. It needs Android 7 or newer.

Remote keys checked with `adb shell input keyevent`: arrows, OK (both `DPAD_CENTER` and `ENTER`), Back, Home, Menu and Play/Pause. Xiaomi's remote sends the same codes. Its Home, voice and app buttons belong to the TV's own launcher and are never seen by the app.

## Samsung (Tizen)

Samsung TVs run Tizen, not Android, so the APK cannot be installed. Instead [TizenBrew](https://github.com/reisxd/TizenBrew) opens YouTube's TV page and injects the same ad filter (`shields.js`, named in `package.json`). It needs Tizen 3.0 or newer (2017+).

Checked model: **UN55RU7100** (2019, Tizen 5.0, firmware T-MSLUABC-1510.0), in the Mac test below; not yet on the TV itself.

1. **Developer mode.** On the TV: open **Apps**, type `12345` with the remote, switch **Developer mode** on, enter the Mac's IP as **Host PC IP** (`ipconfig getifaddr en0` shows it), OK, then restart the TV. The TV and the Mac must be on the same network.
2. **Install TizenBrew** from the Mac with [TizenBrew Installer](https://github.com/reisxd/TizenBrewInstaller/releases/latest): `TizenBrewInstaller-macos-arm64` (or `-x64` on Intel Macs). It is not signed, so start it from Terminal:
   ```sh
   cd ~/Downloads && chmod +x TizenBrewInstaller-macos-arm64 && xattr -d com.apple.quarantine TizenBrewInstaller-macos-arm64; ./TizenBrewInstaller-macos-arm64
   ```
   Connect it to the TV (it may ask for the TV's IP: TV **Settings** → **General** → **Network** → **Network Status**), then **Install TizenBrew**. Tizen 7 and newer (2023+) ask for a Samsung account to create a certificate; on Tizen 8 and newer (2024+) the install may fail.
3. **Hand Developer mode to TizenBrew.** Back on the TV, in **Apps** → `12345`, change **Host PC IP** to `127.0.0.1`, then hold the remote's power button until the Samsung logo appears. Without this TizenBrew says it "could not connect to the SDB Daemon".
4. **Add BraveTube.** Open TizenBrew: **Module Manager** → **Add GitHub module** → `lpmourato/bravetube@v0.7` (the latest release tag).
5. Start **BraveTube** from TizenBrew's list.

TizenBrew fetches the module through jsDelivr each time it starts. A release tag such as `@v0.7` is served at once and never changes; for a newer release, add the module again with the new tag. Plain `lpmourato/bravetube` follows `main` instead, but jsDelivr may serve the previous version for up to 12 hours after a push. AV1 is not hidden on Samsung: the freeze was seen only on the TCL's decoder.

To try it without a Samsung TV, `node test/samsung_test.mjs` runs it on a Mac the way the TV does: Google Chrome posing as the UN55RU7100 (its user agent; the engine stays the Mac's Chrome), loaded the way TizenBrew loads it. `UA='…' node test/samsung_test.mjs` poses as another TV. It plays a video, fails if an ad appears, and presses Samsung's Play/Pause and Return keys. `--without-filter` runs the same without the filter and passes only if an ad shows.

To use it yourself, `node test/samsung_test.mjs --manual` opens that Chrome in a window, and the keyboard is the remote:

| Mac key | Samsung remote |
|---|---|
| Arrows, Enter | Arrows, OK |
| Backspace | Return |
| P | Play/Pause |
| `[` / `]` | Rewind / Fast-forward |

Close the window or press Ctrl+C in the terminal to end; the browser profile is deleted then, including any account you signed in with. Add `--without-filter` to compare with ads.

## Build (Android)

```sh
node test/shields_test.js && node test/codecs_test.js && flutter test
node test/samsung_test.mjs  # the Samsung version, in Chrome posing as a Samsung TV (about a minute)
flutter build apk --release --target-platform android-arm,android-arm64
adb connect <TV_IP>:5555
adb -s <TV_IP>:5555 install -r build/app/outputs/flutter-apk/app-release.apk
```
