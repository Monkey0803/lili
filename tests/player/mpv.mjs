import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';

const source = readFileSync(new URL('../../entry/src/main/ets/player/MpvSession.ets', import.meta.url), 'utf8')
  .replace(/^import .*$/gm, '').replace(/^export /gm, '');
const deviceInfo = { productModel: 'emulator' };
let engine;
class MpvLib {
  constructor() { engine = this; }
  properties = new Map([['width', 1920], ['height', 960], ['duration', 900], ['time-pos', 312.045]]);
  addEventObserver(observer) { this.observer = observer; }
  removeEventObserver(observer) { assert.equal(observer, this.observer); }
  registerEventCallback() {}
  removeEventCallbacks() {}
  create() {}
  initialize() {}
  attachSurface(surface) { this.surface = surface; }
  observeProperty() {}
  setOptionString(key, value) { this.properties.set(key, value); }
  setProperty(key, value) { this.properties.set(key, value); }
  getPropertyString(key) { return String(this.getProperty(key)); }
  getProperty(key) { return this.properties.get(key) ?? 0; }
  loadFile(url, options) { this.url = url; this.options = options; }
  command(args) { this.args = args; }
  destroy() { this.closed = true; }
}
const MpvEvent = { MPV_EVENT_FILE_LOADED: 8, MPV_EVENT_PLAYBACK_RESTART: 21, MPV_EVENT_END_FILE: 7 };
const MpvSession = runInNewContext(stripTypeScriptTypes(source) + '\nMpvSession',
  { deviceInfo, MpvLib, MpvEvent, MpvFormat: {}, XComponentController: class {} });
const player = new MpvSession();
const events = [];
const record = value => events.push(value);
const config = {
  url: 'https://example.org/video', surface: '321', resume: 312000,
  headers: { Referer: 'https://example.org/', 'User-Agent': 'test' },
  shouldPlay: () => true, onState: record, onError: record, onTime: record,
  onSeek: record, onFrame: () => record('frame')
};
const audio = 'https://example.org/audio?a=1&b=2';
player.onSurfaceChanged('321', { surfaceWidth: 1080, surfaceHeight: 608 });
player.load(config, audio);
assert.equal(engine.getProperty('hwdec'), 'no');
assert.equal(engine.surface, '321');
assert.equal(engine.getProperty('ohos-surface-size'), '1080x608');
assert.equal(engine.options.get('audio-files-append'), audio);
assert.equal(engine.options.get('start'), '312');
const old = engine;
old.observer.onEvent(8);
assert.deepEqual(events, ['prepared', 'playing']);
old.setProperty('audio-params/channel-count', 2);
old.observer.onEvent(21);
assert.equal(player.duration, 900000);
assert.equal(player.currentTime, 312045);
player.onSurfaceChanged('321', { surfaceWidth: 2340, surfaceHeight: 1080 });
assert.equal(engine.getProperty('ohos-surface-size'), '2340x1080');
await player.setPlaying(false);
old.observer.onPropertyChanged('pause', true);
player.seek(71000);
assert.deepEqual([...old.args], ['seek', '71', 'absolute+exact']);
old.observer.onPropertyChanged('time-pos/full', 313);
old.setProperty('time-pos', 71);
old.observer.onEvent(21);
assert.deepEqual(events, ['prepared', 'playing', 'frame', 'paused', 71000]);
deviceInfo.productModel = 'PLR-AL00';
player.load(config, audio);
assert.equal(engine.getProperty('hwdec'), 'ohcodec');
assert.equal(engine.getProperty('hwdec-software-fallback'), 'yes');
assert.ok(old.closed);
old.observer.onEvent(7);
old.observer.onPropertyChanged('time-pos/full', 73);
assert.equal(events.length, 5);
engine.observer.onEvent(8);
engine.observer.onEvent(21);
assert.equal(events.at(-1), -1);
player.load({ ...config, resume: 0 });
assert.equal(engine.options.size, 0);
engine.observer.onEvent(8);
engine.observer.onEvent(21);
engine.observer.onPropertyChanged('eof-reached', true);
engine.observer.onEvent(7);
assert.deepEqual(events.slice(-2), ['frame', 'completed']);
player.close();
assert.ok(engine.closed);
console.log('PASS libmpv split audio, resume, resize, seek, stale events, missing audio and MP4 completion');
player.load(config, audio, 120);
assert.equal(engine.getProperty('cache-secs'), '120');
assert.equal(engine.getProperty('demuxer-max-bytes'), '60MiB');
engine.setProperty('demuxer-cache-duration', 23.125);
assert.equal(player.cachedMs(), 23125);
player.close();
assert.equal(player.cachedMs(), -1);
console.log('PASS mobile libmpv cache limits and media timestamps');

player.load({ ...config, url: audio, shouldPlay: () => false }, undefined, 0, false, true);
assert.equal(engine.url, audio);
assert.equal(engine.options.has('audio-files-append'), false);
assert.equal(engine.getProperty('vid'), 'no');
engine.setProperty('width', 0);
engine.setProperty('audio-params/channel-count', 2);
engine.observer.onEvent(8);
engine.observer.onEvent(21);
assert.deepEqual(events.slice(-3), ['prepared', 'paused', 'frame']);
player.load(config, audio, 0, true, false, true);
assert.equal(engine.getProperty('hwdec'), 'no');
assert.equal(engine.getProperty('deband'), 'yes');
player.mute(true, 0.5);
assert.equal(engine.getProperty('mute'), true);
player.mute(false, 0.5);
assert.equal(engine.getProperty('volume'), 50);
player.close();
console.log('PASS audio-only playback without video size, forced software decoding, enhancement and gain');
