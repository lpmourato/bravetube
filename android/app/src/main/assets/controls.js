// Bridge between YouTube's TV page and the app: tells MainActivity.kt when the page has loaded and whether a
// video is playing. Every key is YouTube's own; the app only sends Back as Escape (its app ignores history.back()).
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

  const report = () => {
    const v = video();
    bravetube.postMessage(JSON.stringify({
      loaded: !!document.querySelector('ytlr-app')?.childElementCount,
      watching: location.hash.startsWith('#/watch'),
      playing: !!v && !v.paused && !v.ended,
    }));
  };

  // "Exit": browsers ignore close() from a page they did not open, so the app does it.
  window.close = () => bravetube.postMessage('{"close":true}');

  // Media events do not bubble, but they can be captured.
  for (const type of ['play', 'playing', 'pause', 'ended', 'emptied']) document.addEventListener(type, report, true);
  addEventListener('hashchange', report);
  const boot = setInterval(() => {
    report();
    if (document.querySelector('ytlr-app')?.childElementCount) clearInterval(boot);
  }, 500);
})();
