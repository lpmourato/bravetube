// Ad filter. Runs before any of YouTube's own scripts (WebViewCompat.addDocumentStartJavaScript).
// Same idea as the YouTube rules in Brave Shields / uBlock Origin: remove the ad fields from YouTube's
// data before its player reads them, so there is never an ad to skip. Check: node test/shields_test.js
(() => {
  const AD_FIELDS = ['adPlacements', 'adSlots', 'playerAds', 'adBreakHeartbeatParams'];
  const AD_ITEMS = ['adSlotRenderer', 'tvMastheadRenderer', 'promotedVideoRenderer'];
  // Most responses have no ads: a text search is far cheaper than walking a 1 MB feed on a TV.
  const HAS_ADS = new RegExp('"(' + [...AD_FIELDS, ...AD_ITEMS].join('|') + ')"');

  // Shown in the control bar: ad breaks planned for the videos opened, plus sponsored tiles.
  let blocked = 0;
  const counted = new Set(); // videos: YouTube reads the data of the same one several times

  const isAd = (item) => item !== null && typeof item === 'object' && AD_ITEMS.some((k) => k in item);

  const prune = (node) => {
    if (Array.isArray(node)) {
      for (let i = node.length - 1; i >= 0; i--) {
        if (isAd(node[i])) { node.splice(i, 1); blocked++; }
        else prune(node[i]);
      }
    } else if (node !== null && typeof node === 'object') {
      for (const key of Object.keys(node)) {
        if (AD_FIELDS.includes(key) || AD_ITEMS.includes(key)) {
          if (key === 'adPlacements') blocked += node[key]?.length ?? 0;
          delete node[key];
        } else {
          prune(node[key]);
        }
      }
    }
    return node;
  };

  globalThis.__adsBlocked = () => blocked;

  const parse = JSON.parse;
  JSON.parse = function (text) {
    const value = parse.apply(this, arguments);
    if (typeof text !== 'string' || !HAS_ADS.test(text)) return value;
    const before = blocked;
    prune(value);
    const id = (value.videoDetails ?? value.playerResponse?.videoDetails)?.videoId;
    if (counted.has(id)) blocked = before;
    if (id) counted.add(id);
    return value;
  };
  if (typeof Response !== 'undefined') {
    Response.prototype.json = function () {
      return this.text().then((text) => JSON.parse(text));
    };
  }
})();
