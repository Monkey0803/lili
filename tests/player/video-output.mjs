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
const { Playback } = runInNewContext(stripTypeScriptTypes(read('AnimeOutput') + '\n' + ['PlaybackBuffer', 'PlaybackRecovery', 'PlaybackOutput', 'Playback'].map(read).join('\n')) +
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
const configs = [];
let grant = async () => 'album-' + writes.size;
let helperReleases = 0;
let shortTerm = true;
const dialogs = [];
const { VideoShot } = runInNewContext(stripTypeScriptTypes(read('VideoShot')) + '\n({VideoShot})', {
  bundleManager: {
    BundleFlag: { GET_BUNDLE_INFO_WITH_REQUESTED_PERMISSION: 16 },
    getBundleInfoForSelfSync: () => ({
      reqPermissionDetails: shortTerm ? [{ name: 'ohos.permission.SHORT_TERM_WRITE_IMAGEVIDEO' }] : []
    })
  },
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
    async showSingleAssetCreationDialogEx(uri, config, full) {
      dialogs.push([writes.get(uri), config.photoType, config.fileNameExtension, full]);
      return grant();
    },
    async createAssetWithShortTermPermissionEx(config) {
      configs.push([config.photoType, config.fileNameExtension]);
      return grant();
    },
    async release() { helperReleases++; }
  }) },
  fileIo: { OpenMode: {}, async open(path) { return { fd: path }; }, async close() {},
    async unlink(path) { writes.delete(path); },
    async write(path, bytes) { writes.set(path, new Uint8Array(bytes)[0]); return bytes.byteLength; } },
  fileUri: { getUriFromPath: path => path }
});
const shot = new VideoShot();
const ctx = { cacheDir: 'cache' };
shot.press('display');
shot.cancel();
await tick();
assert.equal(releases, 1);
assert.equal(writes.size, 0);
await shot.save(ctx, 'protected');
assert.equal(writes.size, 0);
shot.press('display');
const first = shot.save(ctx, 'display');
const second = shot.save(ctx, 'display');
await tick();
held[3]();
await second;
held[2]();
await first;
const preview = shot.preview();
assert.equal(writes.get(preview), 3);
assert.equal(writes.size, 3);
const next = shot.save(ctx, 'display');
await tick();
held[4]();
await next;
assert.equal(writes.get(preview), 3);
assert.equal(writes.get(shot.uri), 4);
shot.endPreview();
assert.equal(writes.has(preview), false);
assert.deepEqual(configs, [[1, 'png'], [1, 'png'], [1, 'png']]);
const previous = shot.uri;
const notices = [];
shot.notify = text => notices.push(text);
let answer;
grant = () => new Promise(resolve => { answer = resolve; });
const denied = shot.save(ctx, 'display');
await tick();
held[5]();
await tick();
await shot.save(ctx, 'display');
assert.equal(configs.length, 4);
answer('');
await denied;
assert.equal(shot.uri, previous);
assert.equal(writes.size, 4);
assert.match(notices.at(-1), /未获授权/);
grant = async () => { throw Error('Permission denied'); };
const failed = shot.save(ctx, 'display');
await tick();
held[6]();
await failed;
assert.equal(shot.uri, previous);
assert.equal(helperReleases, 5);
assert.equal(writes.size, 4);
const obsolete = shot.save(ctx, 'display');
await tick();
shot.close();
held[7]();
await obsolete;
assert.equal(configs.length, 5);
assert.equal(releases, 7);
assert.equal(writes.size, 3);
shortTerm = false;
const fallback = new VideoShot();
grant = async () => '';
const cancelled = fallback.save(ctx, 'display');
await tick();
held[8]();
await cancelled;
assert.equal(fallback.uri, '');
assert.equal(writes.size, 3);
grant = async () => 'album-fallback';
const accepted = fallback.save(ctx, 'display');
await tick();
held[9]();
await accepted;
assert.equal(writes.get('album-fallback'), 9);
assert.equal(writes.get(fallback.preview()), 9);
assert.deepEqual(dialogs, [[8, 1, 'png', true], [9, 1, 'png', true]]);
assert.equal(configs.length, 5);
fallback.close();
assert.equal(writes.size, 4);
console.log('PASS screenshot authorization, protected content, out-of-order saves, preview isolation and cleanup');
