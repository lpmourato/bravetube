// Run: node test/shields_test.js
const assert = require('assert');
const fs = require('fs');
const path = require('path');
const original = JSON.parse;
const shields = fs.readFileSync(path.join(__dirname, '../android/app/src/main/assets/shields.js'), 'utf8');
(0, eval)(shields);
assert.notStrictEqual(JSON.parse, original);
const patched = JSON.parse;
(0, eval)(shields); // TizenBrew may inject it twice: the second time changes nothing
assert.strictEqual(JSON.parse, patched);

const player = { videoDetails: { videoId: 'a' }, adPlacements: [1, 2], adSlots: [2], playerAds: [3], streamingData: { f: [1] } };
// Emptied, not deleted: without them the player on a 2019 Samsung (Tizen 5.0) never starts the video.
const empty = { videoDetails: { videoId: 'a' }, adPlacements: [], adSlots: [], playerAds: [], streamingData: { f: [1] } };
assert.deepStrictEqual(JSON.parse(JSON.stringify(player)), empty);
assert.deepStrictEqual(JSON.parse('{"playerAds":true,"adBreakHeartbeatParams":"x"}'), { playerAds: false, adBreakHeartbeatParams: false });
// nested player response, and an ad tile in the middle of a shelf
assert.deepStrictEqual(JSON.parse(JSON.stringify({ playerResponse: player })).playerResponse, empty);
assert.deepStrictEqual(
  JSON.parse('{"items":[{"tileRenderer":1},{"adSlotRenderer":{}},{"adSlotRenderer":{}},{"tileRenderer":2}]}'),
  { items: [{ tileRenderer: 1 }, { tileRenderer: 2 }] });
// everything else is untouched, revivers included
assert.deepStrictEqual(JSON.parse('{"a":[null,1,"adSlots"]}'), { a: [null, 1, 'adSlots'] });
assert.strictEqual(JSON.parse('null'), null);
assert.strictEqual(JSON.parse('1', (k, v) => v + 1), 2);
assert.throws(() => JSON.parse('{'), SyntaxError);
new Response('{"adSlots":[1],"b":2}').json().then((v) => { assert.deepStrictEqual(v, { adSlots: [], b: 2 }); console.log('shields ok'); });
