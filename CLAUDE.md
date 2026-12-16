# CLAUDE.md: BraveTube

YouTube client for Android TV, mainly the TCL 43P635. Goals are in `original-plan.md` (git-ignored, not in the repo), usage and build commands in `README.md`.

## Where things are

| File | Role |
|---|---|
| `android/app/src/main/assets/shields.js` | Ad filter: patches `JSON.parse` and `Response.json` before YouTube's scripts run |
| `android/app/src/main/assets/controls.js` | Reports playback to the app; `__bravetube` has toggle, seek, pause, menu, settings, apply |
| `android/.../MainActivity.kt` | WebView, all remote keys, errors, exit |
| `lib/main.dart` | Control bar (icons only), gear menu, loading and error screens. It never gets keys: `MainActivity.kt` forwards them to the menu while it is open |

## Decisions

- **Brave itself is not embedded.** Neither Brave nor Chromium is published as a library. The TV's WebView is the same Chromium engine, and for YouTube Brave's blocking comes down to removing `adPlacements`, `adSlots` and `playerAds`, which `shields.js` does.
- **The WebView is a sibling below a transparent Flutter view, not a platform view.** Flutter is set INVISIBLE when it shows nothing, so video costs no extra drawing. `RenderMode.texture` is required for this.
- **The user agent must not contain `; wv` or `Version/4.0`.**

- **The gear menu is our own, not YouTube's.** Its panel cannot be opened reliably by script. `settings()` / `apply()` in `controls.js` use the player API (`getAvailableQualityData`, `setPlaybackQualityRange`, `setPlaybackRate`, `captionTracks`, `setOption('captions', 'track', ...)`).
- **Accent is teal, never orange or red** (YouTube's own colors). It is `_accent` in `lib/main.dart` and the gradient in the icon and banner.

## How YouTube's TV page behaves (checked 2026-12-16)

- It sets the whole interface size from `window.innerWidth` (`html font-size = innerWidth / 80`). That value was once seen at 1175 on a 960 px screen, which enlarged the UI 1.22× and cut its edges. `controls.js` pins it to `visualViewport.width`. Not reproduced since, so if the cut-off comes back, check `innerWidth` first.
- `toggleSubtitlesOn()` only turns captions on. Off is `setOption('captions', 'track', {})`.
- Loading a `#/watch?v=` link directly shows the account picker when the TV has an account. Choose "Watch as guest" or someone else's account is used.

- Focus is on `YTLR-WATCH-DEFAULT` only when a video plays with no menu open. Our keys act only then (`bare`).
- Pausing opens YouTube's controls and moves focus. `controls.js` hides them with CSS while our bar is in charge (`ours`).
- It ignores `history.back()`. Back is the Escape key, one press per open menu.
- It exits with `window.close()`, which browsers refuse, so `controls.js` overrides it.
- Opening `#/watch?v=ID` directly first asks for an account.

## If ads come back

Compare the fields in `shields.js` with the YouTube rules in uBlock Origin's `filters.txt` and `quick-fixes.txt` (uAssets repo). To check that the filter matters, build once with it emptied: on 2026-12-16 video `nIHyr_fp_yI` then opened with a 20 s ad, and the first home tile was sponsored.

## Testing on the TV

- Debug builds allow WebView inspection: `adb forward tcp:9334 localabstract:webview_devtools_remote_<pid>`. Release builds do not.
- Judge speed on release builds only: startup is 1.9 s, against about 10 s in debug.
- `adb shell input keyevent` works. `sendevent` is denied, so holding a key needs the real remote.
- Release is signed with this Mac's debug key. Installing from another computer means uninstalling first, which signs the TV out.
