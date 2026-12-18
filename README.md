# BraveTube

YouTube on Android TV without ads. Runs YouTube's own TV page (`youtube.com/tv`) in a WebView, removes the ad data before the page reads it. Flutter only draws the loading and error screens.

The remote works as in YouTube's own app: Left/Right seek, Up/Down open its controls and related videos, Back leaves.

YouTube is never offered AV1, and VP9 only when the TV has a hardware decoder for it. On the TCL, AV1 video froze or stuttered while the audio played on; the same videos in VP9 play smoothly.

## TVs

| TV | Status |
|---|---|
| TCL 43P635 (Android 11, 32-bit) | Tested |
| Xiaomi Mi TV MOOR2 (Android 11, probably 32-bit) | Same Android version and remote keys; not tried on the real TV |

One APK carries both 32-bit (`armeabi-v7a`) and 64-bit (`arm64-v8a`) code, so it installs on either kind of TV. It needs Android 7 or newer.

Remote keys checked with `adb shell input keyevent`: arrows, OK (both `DPAD_CENTER` and `ENTER`), Back, Home, Menu and Play/Pause. Xiaomi's remote sends the same codes. Its Home, voice and app buttons belong to the TV's own launcher and are never seen by the app.

```sh
node test/shields_test.js && node test/codecs_test.js && flutter test
flutter build apk --release --target-platform android-arm,android-arm64
adb connect <TV_IP>:5555
adb -s <TV_IP>:5555 install -r build/app/outputs/flutter-apk/app-release.apk
```
