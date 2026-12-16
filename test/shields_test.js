// Run: node test/shields_test.js
const assert = require('assert');
const fs = require('fs');
const path = require('path');
const original = JSON.parse;
(0, eval)(fs.readFileSync(path.join(__dirname, '../android/app/src/main/assets/shields.js'), 'utf8'));
assert.notStrictEqual(JSON.parse, original);

const player = { videoDetails: { videoId: 'a' }, adPlacements: [1, 2], adSlots: [2], playerAds: [3], streamingData: { f: [1] } };
assert.deepStrictEqual(JSON.parse(JSON.stringify(player)), { videoDetails: { videoId: 'a' }, streamingData: { f: [1] } });
assert.strictEqual(__adsBlocked(), 2); // two planned breaks
JSON.parse(JSON.stringify(player));
assert.strictEqual(__adsBlocked(), 2); // the same video again
// nested player response, and an ad tile in the middle of a shelf
assert.deepStrictEqual(JSON.parse(JSON.stringify({ playerResponse: player })).playerResponse.adSlots, undefined);
assert.deepStrictEqual(
  JSON.parse('{"items":[{"tileRenderer":1},{"adSlotRenderer":{}},{"adSlotRenderer":{}},{"tileRenderer":2}]}'),
  { items: [{ tileRenderer: 1 }, { tileRenderer: 2 }] });
assert.strictEqual(__adsBlocked(), 4); // and two sponsored tiles
// everything else is untouched, revivers included
assert.deepStrictEqual(JSON.parse('{"a":[null,1,"adSlots"]}'), { a: [null, 1, 'adSlots'] });
assert.strictEqual(JSON.parse('null'), null);
assert.strictEqual(JSON.parse('1', (k, v) => v + 1), 2);
assert.throws(() => JSON.parse('{'), SyntaxError);
new Response('{"adSlots":[1],"b":2}').json().then((v) => { assert.deepStrictEqual(v, { b: 2 }); console.log('shields ok'); });
