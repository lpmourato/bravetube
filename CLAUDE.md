# CLAUDE.md: BraveTube

YouTube client for Android TV, mainly the TCL 43P635, and for Samsung (Tizen) TVs as a TizenBrew module. Goals are in `original-plan.md` (git-ignored, not in the repo), usage and build commands in `README.md`.

## Where things are

| File | Role |
|---|---|
| `android/app/src/main/assets/shields.js` | Ad filter: patches `JSON.parse` and `Response.json` before YouTube's scripts run. Shared by Android and Samsung |
| `package.json` | The Samsung version: a TizenBrew `mods` module that opens `youtube.com/tv` and injects `shields.js`. Not an npm project |
| `android/app/src/main/assets/codecs.js` | Hides AV1, and VP9 without a hardware decoder, from YouTube (`BLOCKED` is filled in by `MainActivity`) |
| `android/app/src/main/assets/controls.js` | Reports playback to the app; reports `loaded`/`watching`/`playing` |
| `android/.../MainActivity.kt` | WebView, all remote keys, errors, exit |
| `lib/main.dart` | Loading and error screens only. Never gets keys |

## Decisions

- **Brave itself is not embedded.** Neither Brave nor Chromium is published as a library. The TV's WebView is the same Chromium engine, and for YouTube Brave's blocking comes down to removing `adPlacements`, `adSlots` and `playerAds`, which `shields.js` does.
- **The WebView is a sibling below a transparent Flutter view, not a platform view.** Flutter is set INVISIBLE when it shows nothing, so video costs no extra drawing. `RenderMode.texture` is required for this.
- **The user agent must not contain `; wv` or `Version/4.0`.**

- **No own player controls.** Tried a Flutter control bar and gear menu (0.1–0.3), dropped in 0.4: YouTube's own Up/Down/Left/Right already do it, and every key goes to the page untouched except Back (sent as Escape).
- **AV1 is never used** (0.5). On the TCL, AV1 video (YouTube's choice for much 2D animation) froze at 0 frames or stuttered while audio played, though the TV lists a Realtek AV1 decoder; the same video in VP9 played 1080p with 0 dropped frames (checked 2026-12-18 on `nIHyr_fp_yI`). VP9 is also hidden when no hardware decoder exists. Hidden from `MediaSource.isTypeSupported`, `canPlayType` and `mediaCapabilities.decodingInfo`. Hardware is judged by decoder name, as Chrome does: the TCL flags its Realtek decoder software-only (attributes `0xa`), and trusting `isHardwareAccelerated` hid VP9 too, after which nothing played. To check a video: codec in `getStatsForNerds()`, dropped frames in `getVideoPlaybackQuality()`.
- **Samsung is a TizenBrew module, not a Tizen app** (0.6). A Tizen web app cannot inject a script into youtube.com; TizenBrew does it through the TV's debugger, the way TizenTube does. Users add `lpmourato/bravetube`; TizenBrew reads `package.json` from jsDelivr (`gh/lpmourato/bravetube`, which serves `main`'s latest commit, cached up to 12 h; purge with `https://purge.jsdelivr.net/gh/lpmourato/bravetube/<file>`). `evaluateScriptOnDocumentStart` must stay off: TizenBrew then calls `Page.addScriptToEvaluateOnNewDocument({ expression })`, which Chrome rejects (the field is `source`) and which would not run without `Page.enable` anyway, so the filter never loads. Off, TizenBrew evaluates the module in every new page context (as for TizenTube); that is early enough, since the player data arrives after a video is picked. It can run more than once per page, so `shields.js` returns early when `JSON.parse` is already its own.
- **Ad fields are emptied, not deleted** (0.7). `adPlacements`/`adSlots` become `[]`, `playerAds`/`adBreakHeartbeatParams` `false`, as TizenTube does. Deleted, the video never started (black screen, `readyState` 0) with the UN55RU7100's user agent (Tizen 5.0, 2019), while the 2020 Samsung and Android user agents played either way (checked 2026-12-18 in `test/samsung_test.mjs`). Ad tiles (`adSlotRenderer` etc.) are still removed.
- **Users add a release tag, `lpmourato/bravetube@vX.Y`.** jsDelivr serves a tag at once and forever; plain `main` kept the previous `shields.js` for hours after a push even after a purge. Each release must bump `version` in `package.json` and the tag named in the README.
- **TizenBrew needs Host PC IP `127.0.0.1`** once installed: it launches modules through the TV's own SDB daemon. The installer needs the Mac's IP first. Both are in the README steps.
- **`shields.js` must parse on Chrome 47** (Tizen 3, Samsung 2017; Tizen 4–6 are Chrome 56–76). No `?.`, `??`, `globalThis`, destructuring or default parameters; `let`/`const` only under its `'use strict'`. Checked by `test/samsung_test.mjs` (acorn, ES2016). `codecs.js` and `controls.js` are Android-only and may use anything.
- **Accent is teal, never orange or red** (YouTube's own colors). It is `_accent` in `lib/main.dart` and the gradient in the icon and banner.

## How YouTube's TV page behaves (checked 2026-12-16)

- It sets the whole interface size from `window.innerWidth` (`html font-size = innerWidth / 80`). That value was once seen at 1175 on a 960 px screen, which enlarged the UI 1.22× and cut its edges. `controls.js` pins it to `visualViewport.width`. Not reproduced since, so if the cut-off comes back, check `innerWidth` first.
- `toggleSubtitlesOn()` only turns captions on. Off is `setOption('captions', 'track', {})`.
- Loading a `#/watch?v=` link directly shows the account picker when the TV has an account. Choose "Watch as guest" or someone else's account is used.

- Focus is on `YTLR-WATCH-DEFAULT` only when a video plays with no menu open. 
- It ignores `history.back()`. Back is the Escape key, one press per open menu.
- It exits with `window.close()`, which browsers refuse, so `controls.js` overrides it.
- Opening `#/watch?v=ID` directly first asks for an account.

## If ads come back

Compare the fields in `shields.js` with the YouTube rules in uBlock Origin's `filters.txt` and `quick-fixes.txt` (uAssets repo). To check that the filter matters, build once with it emptied: on 2026-12-16 video `nIHyr_fp_yI` then opened with a 20 s ad, and the first home tile was sponsored.

## Testing the Samsung version on the Mac

`node test/samsung_test.mjs` (about a minute, needs Google Chrome and the internet) runs headless Chrome with the UN55RU7100's user agent (Tizen 5.0, Chromium 63 on the TV; override with `UA=`) and drives it with TizenBrew's own debugger calls (`Runtime.enable`, `Debugger.enable`, the module evaluated on each `Runtime.executionContextCreated`). It picks guest in the account picker with arrow keys, plays `nIHyr_fp_yI` and fails if an ad shows, then presses Samsung's Play/Pause (10252) and Return (10009). `--without-filter` passes only if an ad does show, which proves the check (on 2026-12-18 it saw `ad-showing`). On failure it saves a screenshot to the temp folder. `--manual` opens the same Chrome in a window instead: a capturing keydown listener turns Backspace, P, `[`, `]` into Samsung codes through a `Runtime.addBinding` callback, and the script sends them back with `Input.dispatchKeyEvent`, so the page gets trusted events as from the remote. On 2026-12-18 each Samsung code was followed by 27 (after 10009) or 179 (after 10252), most likely YouTube translating them; not checked.

- A fresh profile still gets the account picker, in one of two layouts: "Watch as guest" below the accounts (Down) or a "Guest" tile beside them (Right).
- An empty `ytlr-ad-attribution` stays in the page; only one with text means an ad.
- The TV page loads no `/youtubei/v1/player` URL, so player data cannot be checked from the network.
- What it cannot cover: the TV's old Chrome engine (only its syntax, via acorn), its decoders and TizenBrew's own UI. Running an archived Chromium 63 (`chromium-browser-snapshots/Mac/508578`) would cover the engine; not done yet.
- With an Android user agent, Samsung's Play/Pause code (10252) does nothing: YouTube maps Samsung keys only for Samsung user agents.

## Testing on the TV

- Debug builds allow WebView inspection: `adb forward tcp:9334 localabstract:webview_devtools_remote_<pid>`. Release builds do not.
- Judge speed on release builds only: startup is 1.9 s, against about 10 s in debug.
- `adb shell input keyevent` works. `sendevent` is denied, so holding a key needs the real remote.
- Release is signed with this Mac's debug key. Installing from another computer means uninstalling first, which signs the TV out.
