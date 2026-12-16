// Bridge between YouTube's TV page and the app. Reports playback to MainActivity.kt through
// `bravetube.postMessage` and offers it a few commands (__bravetube).
// Leaving a video is done with YouTube's own Back key instead: its app ignores history.back().
(() => {
  // YouTube sizes its whole interface from innerWidth. On the TV that value sometimes drifts from the real
  // width (1175 for 960 was seen), which blows the interface up and pushes its edges off screen.
  const real = (inner, size) => {
    const own = Object.getOwnPropertyDescriptor(window, inner);
    Object.defineProperty(window, inner, {
      configurable: true,
      get: () => window.visualViewport?.[size] || own?.get?.call(window) || own?.value,
    });
  };
  real('innerWidth', 'width');
  real('innerHeight', 'height');

  const video = () => document.querySelector('video');
  const player = () => document.querySelector('.html5-video-player');
  const watching = () => location.hash.startsWith('#/watch');
  // Focus rests on this element only while a video plays with none of YouTube's own menus open.
  // ponytail: one YouTube tag name. If they rename it, `bare` stays false and their own controls take over.
  const closed = () => document.activeElement?.tagName === 'YTLR-WATCH-DEFAULT';
  const bare = () => watching() && (ours || closed());

  // Pausing makes YouTube open its own controls. While our bar is in charge they stay invisible, until
  // menu() hands over to them or YouTube closes them by itself after playback resumes.
  let ours = false;
  const take = (on) => {
    ours = on;
    document.documentElement.classList.toggle('bravetube-bar', on);
  };

  let target = null; // where a running seek is heading, so quick presses add up

  const report = () => {
    const v = video();
    if (ours && (!watching() || (v && !v.paused && closed()))) take(false);
    bravetube.postMessage(JSON.stringify({
      loaded: !!document.querySelector('ytlr-app')?.childElementCount,
      watching: watching(),
      bare: bare(),
      ours,
      playing: !!v && !v.paused && !v.ended,
      position: target ?? v?.currentTime ?? 0,
      duration: Number.isFinite(v?.duration) ? v.duration : 0,
      title: document.querySelector('ytlr-video-title-tray')?.firstElementChild?.textContent ?? '',
      blocked: globalThis.__adsBlocked?.() ?? 0,
    }));
  };

  globalThis.__bravetube = {
    toggle() {
      const v = video();
      if (!v) return;
      if (closed()) take(true);
      if (v.paused) v.play(); else v.pause();
    },
    menu() { take(false); report(); },
    seek(seconds) {
      const v = video();
      if (!v || !Number.isFinite(v.duration)) return;
      target = Math.max(0, Math.min(v.duration - 1, (target ?? v.currentTime) + seconds));
      const p = player();
      if (p?.seekTo) p.seekTo(target, true); else v.currentTime = target;
      report();
    },
    pause() { video()?.pause(); },

    // The gear menu: what the player offers and what it is set to, as JSON ('' when there is no player).
    settings() {
      const p = player();
      if (!p?.getAvailableQualityData) return '';
      const sections = {};
      const levels = p.getAvailableQualityData().filter((q) => q.isPlayable);
      if (levels.length) {
        sections.quality = {
          current: p.getUserPlaybackQualityPreference?.() || 'auto',
          options: [{ id: 'auto', label: 'Auto' }, ...levels.map((q) => ({ id: q.quality, label: q.qualityLabel }))],
        };
      }
      const rates = p.getAvailablePlaybackRates?.() ?? [];
      if (rates.length) {
        sections.speed = {
          current: String(p.getPlaybackRate()),
          options: rates.map((r) => ({ id: String(r), label: r === 1 ? 'Normal' : `${r}×` })),
        };
      }
      const tracks = p.getPlayerResponse?.()?.captions?.playerCaptionsTracklistRenderer?.captionTracks ?? [];
      if (tracks.length) {
        const on = p.isSubtitlesOn?.();
        const now = on && p.getOption?.('captions', 'track')?.languageCode;
        sections.captions = {
          current: now ? captionId(tracks.find((t) => t.languageCode === now && !t.kind) ?? tracks.find((t) => t.languageCode === now)) : 'off',
          options: [{ id: 'off', label: 'Off' }, ...tracks.map((t) => ({
            id: captionId(t),
            label: t.name?.simpleText ?? t.name?.runs?.map((r) => r.text).join('') ?? t.languageCode,
          }))],
        };
      }
      return JSON.stringify(sections);
    },

    // Applies one choice from the gear menu.
    apply(kind, id) {
      const p = player();
      if (!p) return;
      if (kind === 'quality') {
        if (id === 'auto') p.setPlaybackQualityRange('auto', 'auto'); else p.setPlaybackQualityRange(id, id);
      } else if (kind === 'speed') {
        p.setPlaybackRate(Number(id));
      } else if (kind === 'captions') {
        const on = p.isSubtitlesOn?.();
        if (id === 'off') {
          if (on) p.setOption('captions', 'track', {}); // toggleSubtitlesOn() only ever turns them on
          return;
        }
        if (!on) p.toggleSubtitlesOn();
        const [languageCode, kindOfTrack] = id.split('|');
        p.setOption('captions', 'track', kindOfTrack ? { languageCode, kind: kindOfTrack } : { languageCode });
      }
    },
  };

  const captionId = (t) => (t.kind ? `${t.languageCode}|${t.kind}` : t.languageCode);

  // "Exit": browsers ignore close() from a page they did not open, so the app does it.
  window.close = () => bravetube.postMessage('{"close":true}');

  // Media events do not bubble, but they can be captured.
  for (const type of ['play', 'playing', 'pause', 'ended', 'timeupdate', 'durationchange', 'emptied']) {
    document.addEventListener(type, report, true);
  }
  document.addEventListener('seeked', () => { target = null; report(); }, true);
  document.addEventListener('focusin', report, true);
  document.addEventListener('ended', () => take(false), true);
  addEventListener('hashchange', () => { target = null; report(); });
  document.addEventListener('DOMContentLoaded', () => {
    const style = document.createElement('style');
    style.textContent = '.bravetube-bar ytlr-watch-default { opacity: 0 !important; }';
    document.head.append(style);
  });
  const boot = setInterval(() => {
    report();
    if (document.querySelector('ytlr-app')?.childElementCount) clearInterval(boot);
  }, 500);
})();
