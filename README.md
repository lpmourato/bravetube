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

1. On the TV: open **Apps**, type `12345` with the remote, switch **Developer mode** on, enter this computer's IP as **Host PC IP**, then restart the TV.
2. Install TizenBrew with [TizenBrew Installer](https://github.com/reisxd/TizenBrewInstaller/releases/latest) on the computer (**Install TizenBrew**). Tizen 7 and newer ask for a Samsung account to create a certificate. On Tizen 8 and newer (2024+) the install may fail.
3. On the TV, in TizenBrew: **Module Manager** → **Add GitHub module** → `lpmourato/bravetube`.
4. Start **BraveTube** from TizenBrew's list.

TizenBrew loads the module from GitHub's `main` branch through jsDelivr each time it starts, so a pushed change reaches the TV with no reinstall (jsDelivr may cache it up to 12 hours). AV1 is not hidden on Samsung: the freeze was seen only on the TCL's decoder.

To try it without a Samsung TV, `node test/samsung_test.mjs` runs it on a Mac the way the TV does: Google Chrome posing as a Samsung TV, loaded the way TizenBrew loads it. It plays a video, fails if an ad appears, and presses Samsung's Play/Pause and Return keys. `--without-filter` runs the same without the filter and passes only if an ad shows.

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
