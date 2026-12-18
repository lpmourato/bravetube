// Ad filter, injected before any of YouTube's own scripts: on Android by MainActivity, on Samsung by
// TizenBrew (see package.json). Same idea as the YouTube rules in Brave Shields / uBlock Origin: remove the
// ad fields from YouTube's data before its player reads them, so there is never an ad to skip.
// Must parse on Chrome 47 (Samsung 2017, Tizen 3): no ?., ??, globalThis, destructuring or default values.
// Check: node test/shields_test.js
(() => {
  'use strict'; // Chrome 47 allows let and const only in strict code
  const AD_FIELDS = ['adPlacements', 'adSlots', 'playerAds', 'adBreakHeartbeatParams'];
  const AD_ITEMS = ['adSlotRenderer', 'tvMastheadRenderer', 'promotedVideoRenderer'];
  // Most responses have no ads: a text search is far cheaper than walking a 1 MB feed on a TV.
  const HAS_ADS = new RegExp('"(' + AD_FIELDS.concat(AD_ITEMS).join('|') + ')"');

  const isAd = (item) => item !== null && typeof item === 'object' && AD_ITEMS.some((k) => k in item);

  const prune = (node) => {
    if (Array.isArray(node)) {
      for (let i = node.length - 1; i >= 0; i--) {
        if (isAd(node[i])) node.splice(i, 1);
        else prune(node[i]);
      }
    } else if (node !== null && typeof node === 'object') {
      Object.keys(node).forEach((key) => {
        if (AD_ITEMS.includes(key)) delete node[key];
        else if (AD_FIELDS.includes(key)) node[key] = Array.isArray(node[key]) ? [] : false; // deleted, the player waits forever on old Samsungs
        else prune(node[key]);
      });
    }
  };

  const parse = JSON.parse;
  if (parse.bravetube) return; // TizenBrew can inject this more than once into the same page
  JSON.parse = function (text) {
    const value = parse.apply(this, arguments);
    if (typeof text === 'string' && HAS_ADS.test(text)) prune(value);
    return value;
  };
  JSON.parse.bravetube = true;
  if (typeof Response !== 'undefined') {
    Response.prototype.json = function () {
      return this.text().then((text) => JSON.parse(text));
    };
  }
})();
