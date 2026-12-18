// Run: node test/codecs_test.js
const assert = require('assert');
const fs = require('fs');
const path = require('path');
const code = fs.readFileSync(path.join(__dirname, '../android/app/src/main/assets/codecs.js'), 'utf8');
const all = () => true;
globalThis.MediaSource = { isTypeSupported: all };
globalThis.HTMLMediaElement = function () {};
HTMLMediaElement.prototype.canPlayType = () => 'probably';
Object.defineProperty(globalThis, 'navigator', { value: { mediaCapabilities: { decodingInfo: async () => ({ supported: true }) } } });

(0, eval)(code.replace('BLOCKED', 'null')); // a TV that decodes everything in hardware: nothing changes
assert.strictEqual(MediaSource.isTypeSupported, all);

(0, eval)(code.replace('BLOCKED', '/av01|vp0?9/i'));
assert.strictEqual(MediaSource.isTypeSupported('video/webm; codecs="vp9"'), false);
assert.strictEqual(MediaSource.isTypeSupported('video/webm; codecs="vp09.00.51.08"'), false);
assert.strictEqual(MediaSource.isTypeSupported('video/mp4; codecs="av01.0.05M.08"'), false);
assert.strictEqual(MediaSource.isTypeSupported('video/mp4; codecs="avc1.4d401f"'), true);
assert.strictEqual(MediaSource.isTypeSupported('audio/webm; codecs="opus"'), true);
assert.strictEqual(new HTMLMediaElement().canPlayType('video/webm; codecs="vp9"'), '');
assert.strictEqual(new HTMLMediaElement().canPlayType('video/mp4; codecs="avc1.4d401f"'), 'probably');
Promise.all([
  navigator.mediaCapabilities.decodingInfo({ type: 'media-source', video: { contentType: 'video/mp4; codecs="av01.0.05M.08"' } }),
  navigator.mediaCapabilities.decodingInfo({ type: 'media-source', audio: { contentType: 'audio/mp4; codecs="mp4a.40.2"' } }),
]).then(([av1, aac]) => {
  assert.strictEqual(av1.supported, false);
  assert.strictEqual(aac.supported, true);
  console.log('codecs ok');
});
