import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';

const read = file => readFileSync(new URL('../../entry/src/main/ets/player/' + file + '.ets', import.meta.url), 'utf8')
  .replace(/^import .*$/gm, '').replace(/^export /gm, '').replace(/^@Observed$/gm, '');
const tick = () => new Promise(resolve => setImmediate(resolve));
const events = new Map();
let serial = 0;
const core = {
  startAnime(surface, cb) {
    assert.equal(surface, 'display');
    events.set(++serial, cb);
    return serial;
  },
  setAnime(id, w, h, mode) {
    if (!mode) events.get(id)('closed');
    else assert.deepEqual([w, h], [640, 360]);
  }
};
const { Playback } = runInNewContext(stripTypeScriptTypes(read('AnimeOutput') + '\n' + ['PlaybackRecovery', 'PlaybackOutput', 'Playback'].map(read).join('\n')) +
  '\n({Playback})', {
  core, canIUse: () => true, HUI_VIDEO_RATES: [], LinkMonitor: class { stop() {} },
  HuiVideoSession: class { engine = {}; close() {} }, media: { VideoScaleType: {} },
  clearTimeout, clearInterval
});
const player = new Playback();
const opens = [];
player.open = (dash, position, play) => opens.push({ dash, position, play });
Object.assign(player, { surface: 'display', ready: true, playing: true, position: 24193, wanted: true,
  width: 640, height: 360, lastWasMp4: true });
assert.equal(player.animeMode, 0);
let pending = player.selectAnime(1);
events.get(1)('input');
await pending;
assert.equal(player.engine.surfaceId, 'input');
assert.equal(player.canCapture, false);
events.get(1)('fast');
assert.equal(player.canCapture, true);
await player.selectAnime(2);
events.get(1)('quality');
assert.equal(player.activeAnime, 2);
assert.equal(serial, 1);
events.get(1)('failed');
assert.equal(player.animeMode, 2);
assert.equal(player.animeFallback, true);
assert.equal(player.activeAnime, 0);
assert.deepEqual(opens.pop(), { dash: false, position: 24193, play: true });
player.playing = player.wanted = false;
await player.selectAnime(0);
assert.deepEqual(opens.pop(), { dash: false, position: 24193, play: false });
player.playing = player.wanted = true;
pending = player.selectAnime(1);
await tick();
player.stop();
events.get(2)('late');
await pending;
assert.notEqual(player.engine.surfaceId, 'late');
assert.equal(opens.length, 0);
console.log('PASS Anime4K switch, capture gate, fallback, paused MP4 resume and obsolete surface callbacks');

let frame = 0;
let releases = 0;
const writes = new Map();
const held = [];
const { VideoShot } = runInNewContext(stripTypeScriptTypes(read('VideoShot')) + '\n({VideoShot})', {
  SaveButtonOnClickResult: { SUCCESS: 0 },
  image: {
    async createPixelMapFromSurfaceWithTransformation(surface) {
      if (surface === 'protected') throw Error('unavailable');
      return { id: ++frame, async release() { releases++; } };
    },
    createImagePacker: () => ({
      packToData(map, opts) {
        assert.equal(opts.format, 'image/png');
        return new Promise(resolve => { held[map.id] = () => resolve(new Uint8Array([map.id]).buffer); });
      }, async release() {}
    })
  },
  photoAccessHelper: { PhotoType: { IMAGE: 1 }, getPhotoAccessHelper: () => ({
    async createAsset() { return 'album-' + writes.size; }, async release() {}
  }) },
  fileIo: { OpenMode: {}, async open(path) { return { fd: path }; }, async close() {},
    async unlink(path) { writes.delete(path); },
    async write(path, bytes) { writes.set(path, new Uint8Array(bytes)[0]); return bytes.byteLength; } },
  fileUri: { getUriFromPath: path => path }
});
const shot = new VideoShot();
const ctx = { cacheDir: 'cache' };
shot.press('display');
await shot.save(ctx, 'display', 1);
await tick();
assert.equal(releases, 1);
assert.equal(writes.size, 0);
await shot.save(ctx, 'protected', 0);
assert.equal(writes.size, 0);
shot.press('display');
const first = shot.save(ctx, 'display', 0);
const second = shot.save(ctx, 'display', 0);
await tick();
held[3]();
await second;
held[2]();
await first;
const preview = shot.preview();
assert.equal(writes.get(preview), 3);
assert.equal(writes.size, 3);
const next = shot.save(ctx, 'display', 0);
await tick();
held[4]();
await next;
assert.equal(writes.get(preview), 3);
assert.equal(writes.get(shot.uri), 4);
shot.endPreview();
assert.equal(writes.has(preview), false);
shot.close();
assert.equal(releases, 4);
assert.equal(writes.size, 3);
console.log('PASS screenshot authorization, protected content, out-of-order saves, preview isolation and cleanup');
