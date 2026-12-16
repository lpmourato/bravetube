# BraveTube

YouTube on Android TV without ads. Runs YouTube's own TV page (`youtube.com/tv`) in a WebView, removes the ad data before the page reads it. Flutter only draws the loading and error screens.

The remote works as in YouTube's own app: Left/Right seek, Up/Down open its controls and related videos, Back leaves.

```sh
node test/shields_test.js && flutter test
flutter build apk --release --target-platform android-arm
adb connect <TV_IP>:5555
adb -s <TV_IP>:5555 install -r build/app/outputs/flutter-apk/app-release.apk
```
