# BraveTube

YouTube on Android TV without ads. Runs YouTube's own TV page (`youtube.com/tv`) in a WebView, removes the ad data before the page reads it, and adds a control bar drawn with Flutter.

| While watching | Does |
|---|---|
| OK | Play / pause |
| Left, Right | −10 s, +10 s; bigger steps when held |
| Down (or Menu) | Gear menu: quality, speed, captions |
| Up | YouTube's own controls: like, subscribe, related videos |
| Back | Stop, back to browsing |

In the gear menu: Up/Down move, OK or Right choose, Left or Back go back; it closes by itself after 15 s.

Play, pause, stop, rewind and fast-forward keys work too, on remotes that have them. Everywhere else the remote controls YouTube's page directly.

```sh
node test/shields_test.js && flutter test
flutter build apk --release --target-platform android-arm
adb connect 192.168.1.164:5555
adb -s 192.168.1.164:5555 install -r build/app/outputs/flutter-apk/app-release.apk
```
