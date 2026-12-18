// Hides video codecs from YouTube (the list below is filled in by MainActivity): AV1 always, VP9 when the TV
// has no hardware decoder for it. Otherwise the picture freezes or stutters while the audio plays on.
(() => {
  const blocked = BLOCKED;
  if (!blocked) return;
  const no = type => blocked.test(String(type));

  const isTypeSupported = MediaSource.isTypeSupported.bind(MediaSource);
  MediaSource.isTypeSupported = type => !no(type) && isTypeSupported(type);

  const canPlayType = HTMLMediaElement.prototype.canPlayType;
  HTMLMediaElement.prototype.canPlayType = function (type) { return no(type) ? '' : canPlayType.call(this, type); };

  const caps = navigator.mediaCapabilities;
  if (caps) {
    const decodingInfo = caps.decodingInfo.bind(caps);
    caps.decodingInfo = config => no(config?.video?.contentType)
      ? Promise.resolve({ supported: false, smooth: false, powerEfficient: false })
      : decodingInfo(config);
  }
})();
