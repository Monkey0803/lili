import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';

const read = file => readFileSync(new URL('../../entry/src/main/ets/' + file + '.ets', import.meta.url), 'utf8')
  .replace(/^import .*$/gm, '').replace(/^export /gm, '').replace(/^@Observed$/gm, '');
const session = readFileSync(new URL('../../entry/oh_modules/harmony_ui/src/main/ets/media/HuiVideoSession.ets',
  import.meta.url), 'utf8').replace(/^import .*$/gm, '').replace(/^export /gm, '');
const { PlayPlan, playbackModes, TIMER_LABELS, TIMER_VALUES } = runInNewContext(stripTypeScriptTypes(read('series/Progress') + '\n' + read('player/PlayPlan')) +
  '\n({PlayPlan, playbackModes, TIMER_LABELS, TIMER_VALUES})');
assert.deepEqual([...playbackModes(false)], [0, 2]);
assert.deepEqual([...playbackModes(true)], [0, 1, 2, 3]);
assert.deepEqual([...TIMER_VALUES], [0, -1, 1, 5, 15, 30, 60]);
assert.deepEqual([...TIMER_LABELS], ['关闭', '播完本集', '1 分钟', '5 分钟', '15 分钟', '30 分钟', '60 分钟']);
const plan = new PlayPlan();
plan.schedule(1, 0);
assert.equal(plan.expired(30000), false);
assert.equal(plan.minutes, 1);
plan.schedule(1, 30000);
assert.equal(plan.remaining, 60);
assert.equal(plan.expired(60000), false);
assert.equal(plan.expired(90000), true);
assert.equal(plan.minutes, 0);
for (const [mode, mid, end] of [[0,-1,-1], [1,2,-1], [2,1,2], [3,2,0]]) {
  plan.mode = mode;
  assert.equal(plan.after(1, 3, false), mid);
  assert.equal(plan.after(2, 3, false), end);
  assert.equal(plan.after(1, 3, true), -1);
  plan.schedule(-1);
  assert.equal(plan.after(1, 3, false), -1);
  assert.equal(plan.endAfter, false);
}
plan.schedule(1, 1000);
assert.equal(plan.expired(60999), false);
assert.equal(plan.remaining, 1);
assert.equal(plan.expired(61000), true);
assert.equal(plan.expired(62000), false);
plan.schedule(15, 0);
plan.schedule(0);
assert.equal(plan.expired(1000000), false);
console.log('PASS playback modes, preview, timer priority, expiry and cancellation');

const calls = [];
let started;
const tasks = {
  ContinuousTaskRequest: class {},
  BackgroundTaskMode: { MODE_AUDIO_PLAYBACK: 2 },
  BackgroundTaskSubmode: { SUBMODE_NORMAL_NOTIFICATION: 2 },
  startBackgroundRunning: () => new Promise(resolve => { calls.push('start'); started = resolve; }),
  stopBackgroundRunning: async (_, id) => calls.push('stop:' + id),
  off() {}
};
const { SystemPlayer } = runInNewContext(stripTypeScriptTypes(read('player/SystemPlayer')) +
  '\n({SystemPlayer})', { tasks, console });
const mockPlayback = { playing: true, setActive(value) { this.active = value; } };
const system = new SystemPlayer(mockPlayback);
system.visibility(false);
assert.equal(mockPlayback.active, false);
system.context = {};
system.agent = {};
system.allow(true);
system.sync();
assert.equal(mockPlayback.active, true);
assert.deepEqual(calls, ['start']);
system.dispose();
started({continuousTaskId: 9});
await new Promise(resolve => setImmediate(resolve));
assert.deepEqual(calls, ['start', 'stop:9']);
assert.equal(system.canPlay(), false);
console.log('PASS background gating and disposal during pending task start');

const { selectVideo, preferRelay } = runInNewContext(stripTypeScriptTypes(read('data/Bili'), { mode: 'transform' }) +
  '\n({selectVideo, preferRelay})', { isMediaUrl: url => url.startsWith('https://cdn.bilivideo.com/') });
const alternateTrack = { baseUrl: 'https://other.invalid/a', backupUrl: [
  'https://other.invalid/b', 'https://cdn.bilivideo.com/a', 'https://cdn.bilivideo.com/b'
] };
assert.equal(preferRelay([alternateTrack]), 1);
assert.equal(alternateTrack.baseUrl, 'https://cdn.bilivideo.com/a');
assert.deepEqual([...alternateTrack.backupUrl], ['https://cdn.bilivideo.com/b']);
assert.equal(preferRelay([alternateTrack]), 0);
assert.equal(preferRelay([{ baseUrl: 'https://other.invalid/a' }]), 0);
const track = (id, codecs, width = 1920) => ({ id, codecs, width, height: 1080, baseUrl: 'https://example.org/v' });
const tracks = [track(120, 'hvc1', 3840), track(80, 'hev1'), track(80, 'av01'), track(80, 'avc1'),
  track(32, 'avc1'), track(80, 'other')];
assert.equal(selectVideo(tracks, 0, 0, () => true).quality, 120);
assert.equal(selectVideo(tracks, 80, 3, () => true).track.codecs, 'av01');
assert.equal(selectVideo(tracks, 80, 2, () => true).track.codecs, 'hev1');
assert.equal(selectVideo(tracks, 120, 3, (codec, w) => codec === 1 && w <= 1920).codec, 1);
assert.equal(selectVideo(tracks, 64, 0, () => true).quality, 32);
assert.equal(selectVideo(tracks, 80, 3, () => true, 3).codec, 1);
assert.throws(() => selectVideo(tracks, 80, 1, () => false), /没有可解码/);

const timers = new Map();
let timerId = 0;
function schedule(fn, delay) { timers.set(++timerId, { fn, delay }); return timerId; }
function advance(delay) {
  const match = [...timers].find(([, t]) => t.delay === delay);
  assert.ok(match, 'timer ' + delay);
  timers.delete(match[0]);
  match[1].fn();
}
let route = 101;
let mobile = false;
const events = {};
let released = 0;
const connection = {
  createNetConnection: () => ({
    on: (name, fn) => { events[name] = fn; },
    register: fn => fn(), unregister: () => { released++; }
  }),
  hasDefaultNetSync: () => route > 0, getDefaultNetSync: () => ({ netId: route })
};
const playbackSource = [session, ...['player/LinkMonitor', 'player/PlaybackBuffer', 'player/PlaybackRecovery',
  'player/PlaybackOutput', 'player/Playback'].map(read)].join('\n');
const callbacks = [];
const { Playback, LinkMonitor } = runInNewContext(stripTypeScriptTypes(
  playbackSource) + '\n({Playback, LinkMonitor})', {
  connection, prefixRoute: () => ({ mobile }), routeId: () => route, setTimeout: schedule, setInterval: schedule,
  clearTimeout: id => timers.delete(id), clearInterval: id => timers.delete(id),
  canIUse: () => true,
  media: { PlaybackSpeed: {}, createAVPlayer: async () => undefined },
  stream: async () => undefined
});
const monitor = new LinkMonitor();
monitor.start(online => callbacks.push(online));
route = 0;
events.netLost();
route = 102;
events.netAvailable();
advance(350);
assert.deepEqual(callbacks, [true]);
route = 0;
events.netLost();
advance(350);
assert.deepEqual(callbacks, [true, false]);
route = 103;
events.netAvailable();
monitor.stop();
assert.equal(timers.size, 0);
assert.equal(released, 1);
const playback = new Playback();
const opened = [];
playback.open = (dash, position, autoplay) => opened.push({ position, autoplay });
playback.start('BV', 5, 'surface', 42000, 0, false);
playback.networkChanged(false);
playback.networkChanged(true);
assert.deepEqual(opened.pop(), { position: 42000, autoplay: false });
playback.start('BV', 6, 'surface', 7500);
playback.recover();
advance(1000);
assert.deepEqual(opened.pop(), { position: 7500, autoplay: true });
playback.recover();
advance(2000);
playback.recover();
advance(4000);
playback.recover();
assert.match(playback.error, /重试/);
assert.equal(timers.size, 0);
playback.networkChanged(false);
playback.sleep();
playback.networkChanged(true);
assert.deepEqual(opened.pop(), { position: 7500, autoplay: false });
playback.recover();
playback.stop();
assert.equal(timers.size, 0);
console.log('PASS HEVC/AV1 selection, fallback, debounced network changes, resume, pause, sleep and bounded retry');

const flush = () => new Promise(resolve => setImmediate(resolve));
const api = read('data/Bili');
const errors = api.slice(api.indexOf('class VideoUnavailable'), api.indexOf('async function json'));
let resolveDetail;
const { VideoUnavailable, checkVideoReply } = runInNewContext(stripTypeScriptTypes(errors) +
  '\n({ VideoUnavailable, checkVideoReply })');
let sourceFailure;
const sources = [];
const requestedQualities = [];
const engines = [];
let backupUrl;
let adaptiveSource;
let canUpgrade = false;
let now = 10000;
const { Playback: TestPlayer, RATES, RATE_LABELS, routeTiming } = runInNewContext(stripTypeScriptTypes(
  playbackSource) + '\n({Playback, RATES, RATE_LABELS, routeTiming})', {
  connection, prefixRoute: () => ({ mobile }), routeId: () => route, setTimeout: schedule, setInterval: schedule,
  clearTimeout: id => timers.delete(id), clearInterval: id => timers.delete(id),
  VideoUnavailable, readableTrack: async () => canUpgrade,
  CODECS: ['auto', 'AVC'], AGENT: '', REFERER: '', qualityLabel: String,
  Date: { now: () => now },
  audio: { InterruptHint: { INTERRUPT_HINT_PAUSE: 2, INTERRUPT_HINT_STOP: 3, INTERRUPT_HINT_RESUME: 1 },
    InterruptForceType: { INTERRUPT_SHARE: 1 } },
  canIUse: () => true,
  media: {
    BufferingInfoType: { BUFFERING_START: 1, BUFFERING_END: 2 },
    PlaybackSpeed: { SPEED_FORWARD_1_00_X: 1, SPEED_FORWARD_1_50_X: 6, SPEED_FORWARD_2_00_X: 4 }, SeekMode: { SEEK_CLOSEST: 3 }, VideoScaleType: {},
    createMediaSourceWithUrl: url => url,
    createAVPlayer: async () => {
      const handlers = {};
      const engine = {
        events: [], handlers, duration: 300000,
        on(name, fn) { handlers[name] = fn; },
        setBitrate(rate) { this.events.push(['bitrate', rate]); },
        async setPlaybackStrategy(value) { this.strategy = value; },
        async setMediaSource(url) { this.url = url; },
        async setPlaybackRange(start, end, mode) { this.events.push(['range', start, end, mode]); },
        async prepare() { this.events.push('prepare'); },
        seek(ms) { this.events.push(['seek', ms]); },
        async play() { this.events.push('play'); },
        async getTrackDescription() { return []; },
        async release() { this.events.push('release'); }
      };
      engines.push(engine);
      return engine;
    }
  },
  stream: async (bv, cid, dash, quality) => {
    requestedQualities.push(quality);
    sources.push(dash);
    if (sourceFailure) throw sourceFailure;
    if (!dash) return backupUrl;
    if (typeof adaptiveSource === 'function') return adaptiveSource(quality);
    if (adaptiveSource) return adaptiveSource;
    return { url: 'dash', quality: 32, codec: 1, codecs: [1], choices: [32] };
  }
});
// The menu and the playback action must agree even when the stream changes.
{
  const player = new TestPlayer();
  player.codecs = [1, 3];
  assert.equal(player.canSelectCodec(0), false);
  player.ready = true;
  assert.deepEqual([0, 1, 2, 3].map(id => player.canSelectCodec(id)), [true, true, false, true]);
  player.codecs = [1];
  player.selectCodec(3);
  assert.equal(player.preferred, 0);
  let retries = 0;
  player.manualRetry = () => retries++;
  player.codec = 1;
  player.selectCodec(0);
  assert.equal(retries, 0, 'automatic selection already resolves to an actual codec');
  player.selectCodec(1);
  player.selectCodec(1);
  assert.equal(retries, 1);
  player.codecs = [1, 3];
  player.preferred = 3;
  player.selectCodec(3);
  assert.equal(retries, 2, 'retry a manual preference after fallback');
  player.selectCodec(0);
  assert.equal(retries, 3, 'manual to automatic reopens the stream');
}

// Run the actual menu builders and page lifecycle methods without rendering ArkUI.
{
  const methods = (name, names) => {
    const source = read('player/' + name);
    return names.map(key => {
      const start = source.search(new RegExp('^  (?:private )?' + key + '\\(', 'm'));
      assert.ok(start >= 0, name + '.' + key);
      return source.slice(start, source.indexOf('\n  }', start) + 4);
    }).join('\n');
  };
  const timer = readFileSync(new URL('../../entry/oh_modules/harmony_ui/src/main/ets/media/HuiVideo.ets',
    import.meta.url), 'utf8').match(/class HuiVideoControlsTimer \{[\s\S]*?^\}/m)[0];
  const { Controls, Watch, HuiVideoControlsTimer, AspectChoice } = runInNewContext(stripTypeScriptTypes(
    read('player/WatchGesture') + '\n' + timer + '\nclass Controls {\n' + methods('PlaybackControls', ['menuSpec', 'dismissQuickMenu']) +
    '\n' + methods('PlaySheet', ['codecMenu', 'streamLabels', 'streamIndex']) + '\n}\nclass Watch {\n' +
    methods('WatchPage', ['start', 'restoreAspect', 'modeChanged', 'reveal', 'settleLayout', 'settleChrome', 'resetChrome', 'stableFrame']) + '\n}\n') + '({Controls, Watch, HuiVideoControlsTimer, AspectChoice})', {
    Timeline: class {},
    RATES, RATE_LABELS, CODECS: ['自动', 'AVC'], qualityLabel: String, choiceMenu: (_, __, pick) => pick,
    setTimeout: schedule, clearTimeout: id => timers.delete(id), PHONE_ROTATION: true, MotionPolicy: { reduced: true }, RestoreFrame: class {}
  });
  const player = new TestPlayer();
  const picks = [];
  Object.assign(player, { ready: true, playing: true, choices: [32],
    selectQuality: id => picks.push(id), setRate: rate => picks.push(rate), selectCodec: id => picks.push(id) });
  const reset = { reset() {} };
  const switching = Object.assign(new Controls(), {player: {
    ready: false, host: 'one', audioTrack: 12, software: false,
    options: {hosts:['one','two'], tracks:[12,24], trackLabels:['Low','High']}
  }});
  const label = key => switching.streamLabels(key)[switching.streamIndex(key)];
  assert.equal(label('线路'), 'one');
  Object.assign(switching.player,{host:'two', audioTrack:24, software:true, ready:true});
  assert.equal(label('线路'), 'two');
  assert.equal(label('音轨'), 'High');
  assert.equal(label('视频解码'), '软解');
  const watch = Object.assign(new Watch(), {
    player, aspect: new AspectChoice(), recent: { option() { return 0; } }, drag: -1, hideTimer: new HuiVideoControlsTimer(), cancelGesture() {},
    rotation: { manual() {} }, layoutMotion: { cancel() {} }, chromeMotion: { cancel() {} }, displayWindow: { setFull() {} },
    getUIContext: () => ({ postFrameCallback() {} }), shot: reset, composer: reset, barrage: reset,
    video: { bvid: 'next', parts: [{ cid: 102 }] }, part: 0, currentCid: () => 102, page: {}, resetSegments() {},
    captions: { reset() {}, discover() {} }, system: { describe() {} }, surface: { getXComponentSurfaceId: () => 'surface', getXComponentSurfaceRect: () => ({}) }
  });
  // Resolve by episode identity even when the route's cid changed or the recent list evicted it.
  const starts = [];
  const episodeWatch = Object.assign(new Watch(), watch, {
    video: { seasonId: 77, bvid: 'BV', parts: [{ epId: 1058, cid: 102 }] }, uid: 'a',
    resumeEnabled: true, initialOpen: false, resume: 0, reveal() {}, restoreAspect() {},
    recent: { episode(uid, season, ep) {
      assert.deepEqual([uid, season, ep], ['a', 77, 1058]);
      return { cid: 77, progress: 600 };
    } },
    player: { start: (...args) => starts.push(args.slice(1, 5)) }
  });
  episodeWatch.start();
  episodeWatch.recent.episode = () => ({ progress: -1 });
  episodeWatch.start();
  episodeWatch.recent.episode = () => { throw Error('unexpected saved position'); };
  episodeWatch.resumeEnabled = false;
  episodeWatch.start();
  episodeWatch.resumeEnabled = true;
  episodeWatch.explicitStart = true;
  episodeWatch.resume = 15000;
  episodeWatch.start();
  assert.deepEqual(starts, [600000, 0, 0, 15000].map(pos => [102, 'surface', pos, 1058]));
  console.log('PASS episode resume in milliseconds, current cid, completed, disabled and explicit start');
  const controls = Object.assign(new Controls(), { player, reveal: () => watch.reveal() });
  Object.defineProperty(controls, 'quickMenu', {
    get: () => watch.quickMenu, set: value => { watch.quickMenu = value; }
  });
  watch.quickMenu = '画质';
  watch.reveal();
  advance(4000);
  assert.equal(watch.controls, true);
  controls.dismissQuickMenu('倍速');
  assert.equal(watch.quickMenu, '画质');
  controls.dismissQuickMenu('画质');
  advance(4000);
  assert.equal(watch.controls, false);
  for (const fullscreen of [true, false]) {
    watch.quickMenu = '倍速';
    watch.viewport = watch.widthVp = fullscreen ? 800 : 368;
    watch.pageHeight = fullscreen ? 368 : 710;
    watch.heightVp = fullscreen ? 368 : 207;
    watch.fullscreen = fullscreen;
    watch.modeChanged();
    assert.equal(watch.quickMenu, '');
    watch.settleLayout();
    assert.equal(watch.awaitingLayout, false);
    assert.equal(watch.controls, false, 'rotation must not reveal hidden controls');
    assert.equal([...timers.values()].some(t => t.delay === 4000), false, 'hide timer suspended');
  }
  const oldChoices = [controls.menuSpec('画质'), controls.menuSpec('倍速'), controls.codecMenu()];
  watch.quickMenu = '画质';
  watch.start();
  assert.equal(watch.quickMenu, '');
  watch.hideTimer.cancel();
  await flush();
  const engine = engines.at(-1);
  engine.handlers.stateChange('initialized');
  await flush();
  engine.handlers.stateChange('prepared');
  await flush();
  assert.equal(player.ready, true);
  assert.deepEqual([...player.choices], [32]);
  watch.quickMenu = '倍速';
  oldChoices.forEach(pick => pick(0));
  assert.deepEqual(picks, [], 'old menu cannot change the next stream with identical choices');
  assert.equal(watch.quickMenu, '倍速', 'a stale choice must not close a new menu');
  // A label change can rebuild the anchor before ArkUI delivers onDisappear.
  player.playing = true;
  player.setRate = rate => {
    assert.equal(watch.quickMenu, '', 'close before updating the rate label');
    player.rate = rate;
    picks.push(rate);
  };
  for (const fullscreen of [false, true]) {
    watch.fullscreen = fullscreen;
    for (const rate of [1.5, 2, 2, 4]) {
      watch.quickMenu = '倍速';
      controls.menuSpec('倍速')(RATES.indexOf(rate));
      assert.equal(picks.pop(), rate);
      assert.equal(watch.controls, true);
      advance(4000);
      assert.equal(watch.controls, false, 'selection restarts auto-hide without onDisappear');
      controls.dismissQuickMenu('倍速');
      assert.equal(watch.controls, false, 'late dismissal does not reveal controls again');
    }
  }
  watch.quickMenu = '画质';
  controls.menuSpec('画质')(0);
  assert.equal(watch.quickMenu, '');
  watch.hideTimer.cancel();
  controls.codecMenu()(1);
  assert.deepEqual(picks, [32, 1]);
  player.stop();
  console.log('PASS quick menu hide timer, rotation, stream replacement and stale selections');
}

const test = new TestPlayer();
async function begin() {
  test.start('BV', 12, 'surface', 123000, 2);
  await flush();
  return engines.at(-1);
}
const mp4 = { url: 'fallback', quality: 16, codec: 1, codecs: [1], choices: [16] };
async function beginMp4() {
  backupUrl = mp4;
  await begin();
  advance(650);
  await flush();
  assert.equal(test.format, 'MP4');
  return test.engine;
}
const dashEngine = await begin();
dashEngine.handlers.stateChange('initialized');
await flush();
dashEngine.handlers.stateChange('prepared');
await flush();
assert.deepEqual(dashEngine.events, ['prepare', ['seek', 123000], 'play']);
const primary = await beginMp4();
primary.handlers.stateChange('initialized');
await flush();
primary.handlers.stateChange('prepared');
await flush();
assert.deepEqual(primary.events, [['range', 123000, -1, 3], 'prepare', 'play']);
assert.ok(![...timers.values()].some(t => t.delay === 650));
const confirmed = [];
test.confirmed = ms => confirmed.push(ms);
test.seek(30000);
primary.handlers.timeUpdate(123100);
assert.deepEqual(confirmed, []);
primary.handlers.seekDone(30001);
primary.handlers.timeUpdate(30200);
assert.deepEqual(confirmed, [30001, 30200]);
test.confirmed = () => {};
const output = [];
primary.setVolume = value => output.push(value);
test.segmentMute(true);
test.segmentMute(true);
test.segmentMute(false);
assert.deepEqual(output, [0, 1]);
assert.deepEqual(primary.events.at(-1), ['seek', 30000]);
const legacy = await beginMp4();
legacy.setPlaybackRange = async () => { throw Error('unsupported'); };
legacy.handlers.stateChange('initialized');
await flush();
legacy.handlers.stateChange('prepared');
await flush();
assert.deepEqual(legacy.events, ['prepare', ['seek', 123000], 'play']);
for (const field of ['preferred', 'retries', 'preview', 'quality']) {
  const owner = field === 'retries' ? test.recovery : test;
  const value = owner[field];
  owner[field] = field === 'quality' ? 0 : 1;
  assert.equal(test.canSwitchEarly(), false);
  owner[field] = value;
}
backupUrl = { ...mp4, preview: true };
const protectedDash = await begin();
advance(650);
await flush();
assert.equal(test.engine, protectedDash);
let finishBackup;
backupUrl = new Promise(resolve => { finishBackup = resolve; });
const fastDash = await begin();
advance(650);
fastDash.handlers.stateChange('prepared');
finishBackup(mp4);
await flush();
assert.equal(test.engine, fastDash);
const slowDash = await begin();
advance(650);
await flush();
assert.equal(test.engine.url, 'fallback');
assert.ok(slowDash.events.includes('release'));
assert.equal(test.position, 123000);
test.engine.handlers.error({code: 1});
await flush();
assert.equal(test.engine.url, 'dash');
assert.ok(![...timers.values()].some(t => t.delay === 650));
backupUrl = new Promise(resolve => { finishBackup = resolve; });
const denied = await begin();
advance(650);
denied.handlers.error({code: 5411006});
finishBackup(mp4);
await flush();
assert.deepEqual(sources.slice(-3), [true, true, false]);
assert.equal(test.engine.url, 'fallback');
test.stop();
assert.equal(timers.size, 0);
console.log('PASS resume before prepare, seek fallback, episode deadline, late responses and retry');

backupUrl = new Promise(resolve => { finishBackup = resolve; });
await begin();
advance(650);
test.stop();
const engineCount = engines.length;
finishBackup(mp4);
await flush();
assert.equal(engines.length, engineCount);
assert.equal(timers.size, 0);
const reconnect = await beginMp4();
test.recovery.retries = 1;
reconnect.handlers.stateChange('initialized');
await flush();
assert.deepEqual(reconnect.events, ['prepare']);
test.stop();
const shortClip = await beginMp4();
shortClip.duration = 10000;
shortClip.handlers.stateChange('initialized');
await flush();
shortClip.handlers.stateChange('prepared');
await flush();
assert.equal(test.position, 0);
assert.deepEqual(shortClip.events.at(-2), ['seek', 0]);
test.stop();
assert.equal(timers.size, 0);
console.log('PASS stop during backup, recovery and expired resume position');

const speedEngine = await begin();
const speedCalls = [];
speedEngine.setPlaybackRate = value => speedCalls.push(value);
speedEngine.handlers.stateChange('initialized');
await flush();
speedEngine.handlers.stateChange('prepared');
await flush();
test.boost(true);
assert.equal(test.boosting, false);
speedEngine.handlers.stateChange('playing');
await flush();
test.setRate(1.5);
test.boost(true);
test.boost(true);
assert.equal(test.rate, 2);
test.boost(false);
speedEngine.handlers.playbackRateDone(3);
assert.equal(test.rate, 1.5);
assert.deepEqual(speedCalls, [1.5, 2, 1.5]);
assert.deepEqual([...RATES], [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2, 2.5, 3, 3.5, 4]);
assert.deepEqual([...RATE_LABELS], [...RATES].map(String));
for (const mpv of [false, true]) {
  if (mpv) test.mpv = { setRate(value) { speedCalls.push(value); return true; } };
  for (const rate of RATES) {
    speedCalls.length = 0;
    test.setRate(rate);
    test.boost(true);
    test.boost(true);
    const target = Math.max(2, rate);
    assert.equal(test.rate, target);
    assert.equal(test.boosting, true);
    test.boost(false);
    assert.equal(test.rate, rate);
    assert.deepEqual(speedCalls, rate >= 2 ? [rate] : [rate, target, rate]);
  }
  test.setRate(1.25);
  const applyRate = speedEngine.setPlaybackRate;
  if (mpv) test.mpv.setRate = () => false;
  else speedEngine.setPlaybackRate = () => { throw new Error('unsupported'); };
  test.boost(true);
  assert.equal(test.rate, 1.25);
  assert.equal(test.boosting, false);
  speedEngine.setPlaybackRate = applyRate;
  test.mpv = undefined;
}
test.setRate(1.5);
test.boost(true);
assert.equal(test.scrubRate(3), true);
test.finishBoost(true);
speedEngine.handlers.stateChange('paused');
assert.equal(test.rate, 3);
assert.ok(test.rateLocked);
assert.ok(test.unlockRate());
assert.equal(test.rate, 1.5);
speedEngine.handlers.stateChange('playing');
test.boost(true);
test.scrubRate(0.5);
test.finishBoost(true);
test.setRate(1.75);
assert.equal(test.rateLocked, false);
assert.equal(test.rate, 1.75);
test.setRate(1.5);
test.boost(true);
speedEngine.handlers.stateChange('paused');
await flush();
assert.equal(test.rate, 1.5);
assert.equal(test.boosting, false);
speedEngine.handlers.stateChange('playing');
await flush();
test.boost(true);
test.stop();
assert.equal(test.rate, 1.5);
assert.equal(test.boosting, false);
console.log('PASS temporary speed, late callbacks, pause and release');

// The replacement engine must receive the lock, without overwriting the user's normal speed.
{
  const player = new TestPlayer();
  const activate = async () => {
    await flush();
    const engine = player.engine;
    const rates = [];
    engine.setPlaybackRate = value => rates.push(value);
    engine.handlers.stateChange('initialized');
    await flush();
    engine.handlers.stateChange('prepared');
    engine.handlers.stateChange('playing');
    return rates;
  };
  adaptiveSource = { url: 'high', quality: 80, codec: 1, codecs: [1], choices: [64, 80] };
  player.defaults(80, 2);
  player.holdRate = 3;
  player.start('BV-A', 101, 'surface');
  const first = await activate();
  player.boost(true);
  player.finishBoost(true);
  assert.deepEqual(first, [2, 3]);
  const old = player.engine;
  adaptiveSource = { ...adaptiveSource, url: 'low', quality: 64 };
  player.selectQuality(64);
  const replacement = await activate();
  assert.notEqual(player.engine, old);
  assert.equal(player.quality, 64);
  assert.equal(player.rateLocked, true);
  assert.deepEqual(replacement, [3]);
  assert.ok(player.unlockRate());
  assert.deepEqual(replacement, [3, 2]);
  for (const [bvid, cid] of [['BV-A', 102], ['BV-B', 103]]) {
    player.boost(true);
    player.finishBoost(true);
    assert.equal(player.rateLocked, true);
    player.start(bvid, cid, 'surface');
    assert.deepEqual(await activate(), [2]);
    assert.equal(player.rateLocked, false);
  }
  player.stop();
  adaptiveSource = undefined;
  console.log('PASS locked rate survives quality change, resets across parts and collection items');
}

async function focusedEngine() {
  const engine = await begin();
  engine.handlers.stateChange('prepared');
  engine.handlers.stateChange('playing');
  engine.state = 'playing';
  engine.pause = async () => { engine.events.push('pause'); };
  return engine;
}
const interrupt = (engine, hintType, forceType = 0) => engine.handlers.audioInterrupt({ hintType, forceType });
const focus = await focusedEngine();
interrupt(focus, 2);
focus.state = 'paused';
focus.handlers.stateChange('paused');
interrupt(focus, 2);
assert.equal(focus.events.includes('pause'), false);
interrupt(focus, 1, 1);
interrupt(focus, 1, 1);
assert.equal(focus.events.filter(x => x === 'play').length, 2);
focus.state = 'playing';
focus.handlers.stateChange('playing');
interrupt(focus, 2, 1);
assert.equal(focus.events.at(-1), 'pause');
focus.state = 'paused';
focus.handlers.stateChange('paused');
await test.setPlaying(false);
interrupt(focus, 1, 1);
assert.equal(focus.events.at(-1), 'pause');
for (const cancel of [() => test.sleep(), () => test.setActive(false), e => interrupt(e, 3), () => test.stop()]) {
  test.setActive(true);
  const engine = await focusedEngine();
  interrupt(engine, 2);
  engine.state = 'paused';
  engine.handlers.stateChange('paused');
  cancel(engine);
  interrupt(engine, 1, 1);
  assert.equal(engine.events.filter(x => x === 'play').length, 1);
  assert.equal(test.wanted, false);
}
test.setActive(true);
const stopped = await focusedEngine();
interrupt(stopped, 3);
stopped.handlers.stateChange('paused');
test.networkChanged(true);
await flush();
assert.equal(test.wanted, false);
interrupt(stopped, 1, 1);
assert.equal(test.wanted, false);
test.stop();
console.log('PASS temporary focus, user pause, permanent loss, visibility, sleep and stale callbacks');

const working = await beginMp4();
working.handlers.stateChange('prepared');
working.handlers.startRenderFrame();
working.handlers.seekDone(19876);
working.handlers.stateChange('playing');
const priorOpens = sources.length;
test.networkChanged(false);
assert.equal(test.engine, working);
assert.equal(test.reconnecting, '');
working.handlers.timeUpdate(20876);
test.networkChanged(true);
assert.equal(test.engine, working);
assert.equal(sources.length, priorOpens);
assert.equal(test.position, 20876);
await flush();
assert.equal(sources.at(-1), false);
assert.equal(test.position, 20876);
test.engine.handlers.error({ code: 1 });
await flush();
assert.equal(sources.at(-1), true);
test.stop();
assert.equal(timers.size, 0);
console.log('PASS network handoff prefers working MP4, preserves progress and retains DASH fallback');

const locked = await focusedEngine();
locked.handlers.startRenderFrame();
const checkPlayback = timers.get(test.recovery.watchdog).fn;
now += 23000; // Screen-off process freeze. The queued pause has not been delivered yet.
checkPlayback();
assert.equal(test.engine, locked);
await test.setPlaying(false);
assert.equal(locked.events.at(-1), 'pause');
locked.handlers.stateChange('paused');
now += 30000;
checkPlayback();
assert.equal(test.engine, locked);
locked.state = 'paused';
await test.setPlaying(true);
locked.handlers.stateChange('playing');
for (let i = 0; i < 11; i++) { now += 1000; checkPlayback(); }
assert.equal(test.engine, undefined);
assert.match(test.reconnecting, /1\/3/);
test.stop();
assert.equal(timers.size, 0);
const lastMove = test.recovery.moved;
now += 1000;
checkPlayback();
assert.equal(test.recovery.moved, lastMove, 'a released watchdog must not change the next session');
console.log('PASS lock-screen suspension does not consume stall timeout, real stalls still recover');

const { StartupCache, StartupBudget } = runInNewContext(stripTypeScriptTypes(read('data/StartupCache')) +
  '\n({StartupCache, StartupBudget})', { Date: { now: () => now } });
const cache = new StartupCache();
let requests = 0;
const fetchItem = async () => ++requests;
const warm = cache.request('a', true, fetchItem);
assert.equal(cache.request('a', false, fetchItem), warm);
assert.equal(await warm, 1);
assert.equal(await cache.request('a', false, fetchItem), 2);
await cache.request('b', true, fetchItem);
now += 20000;
assert.equal(await cache.request('b', false, fetchItem), 4);
await assert.rejects(cache.request('c', true, async () => { throw Error('offline'); }));
assert.equal(await cache.request('c', false, fetchItem), 5);
await cache.request('d', true, fetchItem);
cache.clear();
assert.equal(await cache.request('d', false, fetchItem), 7);
const budget = new StartupBudget();
assert.equal(budget.count(false), 3);
for (let i = 0; i < 3; i++) { budget.record(true); budget.speed(1048576, 300); }
assert.equal(budget.count(false), 6);
assert.equal(budget.count(true), 1);
budget.speed(1048576, 3200);
assert.equal(budget.count(false), 1);
for (let i = 0; i < 15; i++) assert.equal(budget.reserve(2097152, now), true);
assert.equal(budget.reserve(524288, now + 299999), false);
assert.equal(budget.reserve(524288, now + 300000), true);
console.log('PASS one-shot startup cache, expiry, rejection, identity reset, adaptive limits and rolling quota');

const priorEngines = engines.length;
test.prime();
test.start('BV', 33, 'surface');
await flush();
assert.equal(engines.length, priorEngines + 1);
const preparedNormally = test.engine;
preparedNormally.handlers.stateChange('prepared');
await flush();
assert.ok(![...timers.values()].some(t => t.delay === 900));
test.stop();
backupUrl = mp4;
test.start('BV', 33, 'surface');
await flush();
advance(900);
await flush();
assert.equal(test.engine.url, 'fallback');
test.stop();
adaptiveSource = { url: 'dash', quality: 32, codec: 1, codecs: [1], choices: [32], stats: () => '{}' };
test.start('BV', 33, 'surface');
await flush();
advance(900);
await flush();
assert.equal(test.engine.url, 'dash');
test.engine.handlers.error({code: 5411006});
await flush();
assert.equal(test.engine.url, 'fallback');
adaptiveSource = undefined;
test.stop();
console.log('PASS early creation handoff and ordinary SD fallback only when preparation is late');
test.defaults(32, 1);
backupUrl = mp4;
const manualSd = await begin();
advance(650);
await flush();
assert.equal(test.engine, manualSd);
test.stop();
backupUrl = { ...mp4, quality: 32 };
await begin();
advance(650);
await flush();
assert.equal(test.engine.url, 'fallback');
test.stop();
console.log('PASS manual quality requires an equivalent backup before switching');

adaptiveSource = { url: 'dash', quality: 64, codec: 1, codecs: [1], choices: [32, 64],
  low: 32, initial: 200, upgrade: 500, verifyUrl: 'https://example.org/v' };
for (const mode of ['unavailable', 'manual', 'upgrade']) {
  canUpgrade = mode !== 'unavailable';
  test.defaults(64, 1);
  test.start('BV', 33, 'surface');
  await flush();
  const current = test.engine;
  current.handlers.availableBitrates([200, 500]);
  current.handlers.availableBitrates([200, 500]);
  assert.deepEqual(current.events, [], 'never request bitrate while preparing');
  current.handlers.stateChange('initialized');
  await flush();
  current.handlers.stateChange('prepared');
  await flush();
  current.handlers.availableBitrates([200, 500]);
  assert.deepEqual(current.events.filter(Array.isArray), [['bitrate', 200]]);
  current.handlers.bitrateDone(200);
  current.handlers.stateChange('playing');
  current.handlers.startRenderFrame();
  if (mode === 'manual') { test.selectQuality(32); }
  const check = timers.get(test.recovery.watchdog).fn;
  for (let i = 1; i <= 4; ++i) {
    now += 1000;
    current.handlers.timeUpdate(i * 1000);
    check();
  }
  await flush();
  assert.equal(test.engine, current);
  assert.deepEqual(current.events.filter(Array.isArray), mode === 'upgrade' ?
    [['bitrate', 200], ['bitrate', 500]] : [['bitrate', 200]]);
  if (mode === 'upgrade') {
    current.handlers.error({ code: 403 });
    await flush();
    assert.equal(requestedQualities.at(-1), 32);
    assert.equal(test.position, 4000);
    assert.equal(test.target, 64);
  }
  test.stop();
}
for (const mode of ['range', 'unsupported', 'retry', 'preview', 'direct']) {
  adaptiveSource = { url: 'dash', quality: 80, codec: 1, codecs: [1], choices: [80],
    preview: mode === 'preview', stats: mode === 'direct' ? undefined : () => '{}' };
  test.start('BV', 33, 'surface', 135000);
  if (mode === 'retry') test.recovery.retries = 1;
  await flush();
  const current = test.engine;
  if (mode === 'unsupported') current.setPlaybackRange = async () => { throw Error('unsupported'); };
  current.handlers.stateChange('initialized');
  await flush();
  current.handlers.stateChange('prepared');
  await flush();
  assert.deepEqual(current.events, mode === 'range' ? [['range', 135000, -1, 3], 'prepare', 'play'] :
    ['prepare', ['seek', 135000], 'play'], mode);
  test.stop();
}
console.log('PASS relay mirror preference, prepared-only bitrate and HD resume range fallback');
console.log('PASS adaptive upgrade uses one player and retains the low track on verification failure');

const Timing = runInNewContext(stripTypeScriptTypes(read('player/PlaybackRecovery').split('const routeTiming:')[0]) +
  '\nRouteTiming', { Date: { now: () => now } });
const timing = new Timing();
assert.equal(timing.delay(22, 64, true), 350);
assert.equal(timing.delay(22, 32, true), 900);
timing.observe(22, 64, true);
assert.equal(timing.delay(22, 64), 900);
timing.observe(22, 64, true);
assert.equal(timing.delay(22, 64), 200);
assert.equal(timing.delay(22, 64, true), 100);
assert.equal(timing.delay(23, 64), 900);
assert.equal(timing.delay(22, 32), 900);
now += 120001;
assert.equal(timing.delay(22, 64), 900);
timing.observe(22, 64, true);
timing.observe(22, 64, true);
timing.observe(22, 64, false);
assert.equal(timing.delay(22, 64), 900);
console.log('PASS route-specific HD fallback expires and resets after DASH succeeds');

// A repeated HD fallback may warm one URL, but never bypass the original switch gate.
{
  const hd = { ...mp4, quality: 64, choices: [64] };
  adaptiveSource = { ...hd, url: 'dash' };
  test.defaults(0, 1);
  routeTiming.observe(route, 64, true);
  routeTiming.observe(route, 64, true);
  for (const mode of ['prepared', 'paused', 'route', 'exit', 'preview', 'low', 'error', 'resume']) {
    const from = sources.length;
    let resolve;
    backupUrl = new Promise(done => { resolve = done; });
    test.start('BV', 42, 'surface', 12000);
    await flush();
    const original = test.engine;
    assert.deepEqual(sources.slice(from), [true, false]);
    assert.equal(original.url, 'dash');
    if (mode === 'prepared') original.handlers.stateChange('prepared');
    if (mode === 'paused') await test.setPlaying(false);
    if (mode === 'route') route++;
    if (mode === 'exit') test.stop();
    if (mode === 'error') original.handlers.error({code: 5411006});
    if (!['prepared', 'exit', 'error'].includes(mode)) advance(200);
    await flush();
    resolve(mode === 'low' ? mp4 : { ...hd, preview: mode === 'preview' });
    await flush();
    assert.deepEqual(sources.slice(from), [true, false]);
    if (mode === 'error' || mode === 'resume') {
      assert.equal(test.engine.url, 'fallback');
      assert.equal(test.position, 12000);
    } else if (mode !== 'exit') assert.equal(test.engine, original);
    else assert.equal(test.engine, undefined);
    if (mode === 'route') route--;
    test.stop();
  }
  const from = sources.length;
  backupUrl = hd;
  test.start('BV', 42, 'surface');
  await flush();
  assert.equal(test.engine.url, 'dash');
  advance(100);
  await flush();
  assert.equal(test.engine.url, 'fallback');
  assert.deepEqual(sources.slice(from), [true, false]);
  test.stop();
  routeTiming.observe(route, 64, false);
  for (const mode of ['normal', 'preview', 'manualCodec', 'pausedStart', 'episode']) {
    const before = sources.length;
    if (mode !== 'normal') {
      routeTiming.observe(route, 64, true);
      routeTiming.observe(route, 64, true);
    }
    adaptiveSource.preview = mode === 'preview';
    test.preferred = mode === 'manualCodec' ? 1 : 0;
    test.start('BV', 42, 'surface', 0, mode === 'episode' ? 5 : 0, mode !== 'pausedStart');
    await flush();
    assert.deepEqual(sources.slice(before), [true], mode);
    test.stop();
    routeTiming.observe(route, 64, false);
  }
  adaptiveSource = undefined;
  backupUrl = mp4;
  console.log('PASS parallel HD lookup shares one request, honors timing, readiness, resume, route and quality');

  for (const mode of ['expired', 'same', 'lower', 'stall', 'progress', 'paused', 'reuse']) {
    const before = sources.length;
    test.defaults(80, 1);
    let n = 0;
    adaptiveSource = q => {
      const key = mode === 'expired' ? String(++n) : 'same';
      return { ...hd, quality: q, url: 'dash' + key, choices: [80, 64, 32],
        identity: () => key, stats: () => ['expired','same'].includes(mode) ?
          '{"a":{"exhausted":true,"refresh":true},"hd":{"exhausted":true,"refresh":true}}' : '{}' };
    };
    test.start('BV', 42, 'surface', 42000);
    await flush();
    const original = test.engine;
    if (mode === 'reuse') {
      advance(900);
      await flush();
      assert.equal(test.engine, original);
      original.handlers.error({code: 5411006});
      await flush();
      assert.deepEqual(sources.slice(before), [true, false]);
      assert.equal(test.engine.url, 'fallback');
    } else if (['stall','progress','paused'].includes(mode)) {
      original.handlers.stateChange('initialized');
      await flush();
      original.handlers.stateChange('prepared');
      await flush();
      original.handlers.seekDone(42001);
      if (mode === 'progress') original.handlers.timeUpdate(42400);
      if (mode === 'paused') await test.setPlaying(false);
      if (mode !== 'paused') advance(7000);
      await flush();
      assert.equal(test.engine === original, mode !== 'stall');
      if (mode === 'stall') assert.equal(test.position, 42001);
    } else {
      original.handlers.error({code: 5411006});
      original.handlers.error({code: 5400102});
      await flush();
      if (mode === 'lower') assert.equal(test.quality, 64);
      if (mode === 'expired') assert.equal(test.engine.url, 'dash2');
      if (mode !== 'same') test.engine.handlers.error({code: 5400102});
      await flush();
      assert.deepEqual(sources.slice(before), [true, true, false]);
      assert.equal(test.engine.url, 'fallback');
      assert.equal(test.position, 42000);
    }
    assert.equal(test.target, 80);
    test.stop();
    assert.equal(timers.size, 0);
  }
  test.defaults(0, 1);
  adaptiveSource = undefined;
  console.log('PASS DASH refresh once, unchanged addresses, downgrade, seek stall, progress, pause and backup reuse');
}

let unavailableCount = 0;
test.unavailable = () => unavailableCount++;
sourceFailure = new Error('timeout');
test.start('BV', 44, 'surface');
await flush();
assert.equal(unavailableCount, 0);
test.stop();
sourceFailure = new VideoUnavailable('视频不存在');
test.start('BV', 45, 'surface');
await flush();
assert.equal(unavailableCount, 1);
assert.match(test.error, /无播放权限/);
test.stop();
sourceFailure = undefined;

// Run the real page transition methods without ArkUI or an AVPlayer.
{
  const watch = read('player/WatchPage');
  const transitions = watch.slice(watch.indexOf('  private order:'), watch.indexOf('  private selectPart('))
    .replace(/@State /g, '');
  const onEnd = watch.slice(watch.indexOf('    this.player.completed ='), watch.indexOf('    this.system.denied ='));
  const orderContext = runInNewContext(stripTypeScriptTypes(read('player/EpisodeOrder') +
    '\nclass Watch { bind() { ' + onEnd + ' }\n' + transitions + '\n}') +
    '\n({Watch, collectionOrder})', {
      VideoUnavailable, detail: id => resolveDetail(id), Community: class {}, Suggestions: class { dispose() {} }
    });
  const { Watch, collectionOrder } = orderContext;
  assert.throws(() => checkVideoReply(-404, '不存在'), VideoUnavailable);
  assert.throws(() => checkVideoReply(1, '无权观看'), VideoUnavailable);
  for (const message of ['网络异常', '请求超时', '服务暂不可用', '没有可播放的轨道']) checkVideoReply(-1, message);
  const items = [{ bvid: 'A', cid: 11 }, { bvid: 'A', cid: 12 }, { bvid: 'B', cid: 21 }, { bvid: 'C', cid: 31 }];
  function movie(id) {
    const cid = { A: 11, B: 21, C: 31 }[id];
    return { bvid: id, cid, collection: items, parts: id === 'B' ? [{ cid }] : [{ cid }, { cid: cid + 1 }] };
  }
  const played = [], notices = [], lookups = [];
  function makeWatch(id, part, mode) {
    const w = new Watch();
    const video = movie(id);
    Object.assign(w, { video, part, order: collectionOrder(video), player: { ready: true }, page: { id: 42 },
      system: { canPlay: () => true, updateArtwork() {}, sync() {} }, plan: new PlayPlan(),
      suggestions: { dispose() {}, load() {} }, fullscreen: true, panelLocked: () => false, record() {},
      currentCid: () => w.video.parts[w.part].cid, start: () => played.push(w.currentCid()),
      feedback: msg => notices.push(msg), finishTimer: () => w.cancelSwitch(),
      initSocial() { w.social = { toast: msg => notices.push(msg), dispose() {} }; } });
    w.initSocial();
    w.plan.mode = mode;
    w.bind();
    return w;
  }
  resolveDetail = async id => { lookups.push(id); return movie(id); };
  const w = makeWatch('A', 0, 1);
  assert.deepEqual([...w.order], ['A', 'B', 'C']);
  assert.equal(w.canStep(-1), false);
  w.panel = '简介';
  w.step(1); w.step(1); await flush();
  assert.equal(w.panel, '', 'changing part closes the previous description');
  assert.deepEqual(played, [12]);
  assert.equal(lookups.length, 0);
  w.panel = '简介';
  w.player.completed(); await flush();
  assert.equal(w.panel, '', 'autoplay closes the previous video description');
  assert.equal(w.currentCid(), 21);
  w.step(-1); await flush();
  assert.equal(w.currentCid(), 12);
  assert.equal(w.page.id, 42);
  assert.equal(w.page.video.bvid, 'A');
  assert.equal(w.page.ms, 0);
  w.pickCollection({ bvid: 'C', cid: 32 }); await flush();
  assert.equal(w.currentCid(), 32);
  assert.equal(w.canStep(1), false);
  w.plan.mode = 3;
  w.step(1); await flush();
  assert.equal(w.currentCid(), 11);
  w.step(-1); await flush();
  assert.equal(w.currentCid(), 32);
  w.player.completed(); await flush();
  assert.equal(w.currentCid(), 11);
  for (const mode of [0, 1, 2, 3]) {
    const page = makeWatch('B', 0, mode);
    const before = played.length;
    page.player.completed(); await flush();
    assert.deepEqual(played.slice(before), mode === 0 ? [] : [mode === 2 ? 21 : 31]);
  }
  const timedPage = makeWatch('B', 0, 1);
  timedPage.plan.schedule(-1);
  timedPage.player.completed(); await flush();
  assert.equal(timedPage.currentCid(), 21);
  const previewPage = makeWatch('B', 0, 3);
  previewPage.player.preview = true;
  previewPage.player.completed(); await flush();
  assert.equal(previewPage.currentCid(), 21);
  const skipped = makeWatch('A', 1, 1);
  resolveDetail = async id => { if (id === 'B') throw new VideoUnavailable(); return movie(id); };
  skipped.player.completed(); await flush();
  assert.equal(skipped.currentCid(), 31);
  assert.match(notices.at(-1), /跳过/);
  const denied = makeWatch('A', 1, 1);
  resolveDetail = async id => movie(id);
  denied.player.completed(); await flush();
  denied.player.unavailable(); await flush();
  assert.equal(denied.currentCid(), 31);
  const offlinePage = makeWatch('A', 1, 1);
  resolveDetail = async () => { throw new Error('timeout'); };
  offlinePage.player.completed(); await flush();
  assert.equal(offlinePage.currentCid(), 12);
  assert.match(offlinePage.switchError, /重试/);
  resolveDetail = async id => movie(id);
  offlinePage.retrySwitch(); await flush();
  assert.equal(offlinePage.currentCid(), 21);
  const bounded = makeWatch('A', 1, 3);
  const attempted = [];
  resolveDetail = async id => { attempted.push(id); throw new VideoUnavailable(); };
  bounded.player.completed(); await flush();
  bounded.player.unavailable(); await flush();
  assert.deepEqual(attempted, ['B', 'C']);
  assert.match(notices.at(-1), /没有其他/);
  let completeRequest;
  resolveDetail = () => new Promise(resolve => { completeRequest = resolve; });
  const late = makeWatch('A', 1, 1);
  late.step(1);
  late.cancelSwitch();
  completeRequest(movie('B')); await flush();
  assert.equal(late.currentCid(), 12);
  console.log('PASS collection P order, mode boundaries, page reuse, explicit CID, skip limits, retry and cancellation');
}

// Use the production scheduler, request guard and preference adapter together.
{
  const values = new Map();
  const prefs = {
    getSync: (key, fallback) => values.get(key) ?? fallback,
    putSync: (key, value) => values.set(key, value),
    flush: async () => {}
  };
  let instant = new Date(2026, 11, 22, 12).getTime();
  class Clock extends Date { static now() { return instant; } }
  let bearers = [1];
  let metered = false;
  const requests = [];
  const net = {
    ...connection, NetBearType: { BEARER_CELLULAR: 1, BEARER_WIFI: 2 },
    getNetCapabilitiesSync: () => ({ bearerTypes: bearers }),
    isDefaultNetMeteredSync: () => metered
  };
  const details = [];
  const streams = [];
  const mobile = runInNewContext(stripTypeScriptTypes([
    read('data/StartupCache'), read('data/MediaPrefix'), read('data/PreferenceStore'), read('data/WatchHistory'), read('data/UserPreferences'), read('data/Recent'), read('player/Startup')
  ].join('\n')) + '\n({Recent, StartupBudget, startup, mediaPrefix, prefixRoute})', {
    connection: net, Date: Clock, preferences: { getPreferencesSync: () => prefs },
    setTimeout: schedule, clearTimeout: id => timers.delete(id), AGENT: '', REFERER: '', QUALITIES: [],
    clearStartup() { mobile.mediaPrefix.clear(); },
    detail: async id => {
      details.push(id);
      return { bvid: id, cid: 12, parts: [{ cid: 12 }, { cid: 19 }] };
    },
    warmStream: async (id, cid) => {
      streams.push([id, cid]);
      return 'https://test.bilivideo.com/' + id;
    },
    http: { HttpDataType: {}, createHttp: () => ({
      destroy() {}, async request(url, options) {
        requests.push([url, options.maxLimit]);
        return { responseCode: 206, header: { 'content-range': 'bytes 0-1/100' }, result: new ArrayBuffer(2) };
      }
    }) }
  });
  const { Recent, StartupBudget: Budget, startup, prefixRoute } = mobile;
  const db = new Recent();
  assert.equal(await db.reserveMobilePrefix(), false);
  db.init({});
  route = 105;
  startup.bind(db, 'a');
  const card = { bvid: 'BV8', cid: 12 };
  for (const net of [[1], [1, 2], [], [2]]) {
    bearers = net;
    metered = net[0] === 2;
    startup.press(card);
  }
  assert.deepEqual(details, []);
  metered = false;
  values.set('a', '[{"id":"BV8","cid":19,"progress":7}]');
  startup.press(card);
  assert.deepEqual(streams, [['BV8', 19]]);
  startup.open({ bvid: 'BV8', hintCid: 12 });
  startup.open({ bvid: 'BV8', cid: 12 });
  await flush();
  assert.deepEqual(streams.slice(1), [['BV8', 19], ['BV8', 12]]);
  startup.press({ bvid: 'BV9', cid: 0 });
  startup.cancelPress();
  await flush();
  assert.equal(streams.length, 3);
  startup.open({ bvid: 'BV9', hintCid: 77 });
  await flush();
  assert.deepEqual(streams.slice(-2), [['BV9', 77], ['BV9', 12]]);
  const beforeSwitch = streams.length;
  startup.press({ bvid: 'BV10', cid: 0 });
  metered = true;
  await flush();
  assert.equal(streams.length, beforeSwitch);
  metered = false;
  startup.press({ bvid: 'BV11', cid: 0 });
  startup.bind(db, 'b');
  await flush();
  assert.equal(streams.length, beforeSwitch);
  startup.bind(db, 'a');
  assert.equal(requests.length, 0);
  bearers = [1];
  console.log('PASS touch network policy, cancellation, saved part priority and stale hint correction');
  const show = async (id, home) => {
    startup.show(id, true, 0, 0, home);
    advance(380);
    await flush();
    startup.show(id, false);
  };
  await show('BV1', false);
  values.set('a', '[null,{},{"id":"BV2","cid":12,"progress":8}]');
  assert.equal(db.read('a').length, 1);
  assert.equal(db.read('b').length, 0);
  await show('BV2', true);
  assert.equal(requests.length, 0);
  await show('BV3', true);
  assert.deepEqual(requests, [['https://test.bilivideo.com/BV3', 524288]]);
  const before = prefixRoute();
  bearers = [1, 2];
  assert.equal(prefixRoute(), undefined);
  bearers = [2];
  assert.equal(before.matches(prefixRoute()), false);
  const wifi = prefixRoute();
  metered = true;
  assert.equal(wifi.matches(prefixRoute()), false);
  bearers = [1];
  let finish;
  prefs.flush = () => new Promise(resolve => { finish = resolve; });
  startup.show('BV4', true, 0, 0, true);
  advance(380);
  await flush();
  startup.scroll();
  finish();
  await flush();
  advance(380);
  await flush();
  bearers = [2];
  events.netCapabilitiesChange();
  finish();
  await flush();
  startup.dispose();
  assert.equal(requests.length, 1);
  assert.equal(values.get('startup.mobileSlots').length, 3);
  prefs.flush = async () => {};
  const restart = new Recent();
  restart.init({});
  const batch = await Promise.all(Array.from({length: 9}, () => restart.reserveMobilePrefix()));
  assert.equal(batch.filter(Boolean).length, 7);
  instant += 299999;
  assert.equal(await restart.reserveMobilePrefix(), false);
  instant++;
  for (let i = 0; i < 50; i++) {
    if (i && i % 10 === 0) instant += 300000;
    assert.equal(await restart.reserveMobilePrefix(), true);
  }
  instant += 300000;
  assert.equal(await restart.reserveMobilePrefix(), false);
  const midnight = new Date(2026, 11, 23).getTime();
  assert.equal(Budget.mobileSlots(Array(10).fill(midnight - 1), midnight), undefined);
  instant = midnight;
  assert.equal(await restart.reserveMobilePrefix(), true);
  prefs.flush = async () => { throw Error('disk'); };
  assert.equal(await restart.reserveMobilePrefix(), false);
  values.set('startup.mobileSlots', 'corrupt');
  assert.equal(await restart.reserveMobilePrefix(), false);
  console.log('PASS mobile home scope, resume, cancellation, route, metering, restart, rolling and daily quotas');
}

{
  const initial = connection.createNetConnection;
  connection.createNetConnection = () => ({ ...initial(), register: fn => fn(Error('unavailable')) });
  const repeated = new LinkMonitor();
  const seen = [];
  repeated.start(value => seen.push(value));
  connection.createNetConnection = initial;
  repeated.start(value => seen.push(value));
  for (let i = 0; i < 5; i++) {
    route = 0;
    events.netLost();
    advance(350);
    route = 120 + i;
    events.netAvailable();
    advance(350);
  }
  repeated.stop();
  assert.deepEqual(seen, Array(5).fill([false, true]).flat());
  console.log('PASS listener registration retry and five disconnect/reconnect cycles');
}

// Virtual time exercises watchdog and release paths, not physical decoding or thermal load.
{
  adaptiveSource = undefined;
  sourceFailure = undefined;
  backupUrl = undefined;
  const soak = new TestPlayer();
  const first = engines.length;
  for (let i = 0; i < 181; i++) {
    soak.start('BV' + i, i + 1, 'surface');
    await flush();
    const engine = soak.engine;
    const seconds = i === 180 ? 3600 : 10;
    engine.duration = (seconds + 1) * 1000;
    engine.handlers.stateChange('initialized');
    await flush();
    engine.handlers.stateChange('prepared');
    await flush();
    engine.handlers.stateChange('playing');
    engine.handlers.startRenderFrame();
    const tick = timers.get(soak.recovery.watchdog).fn;
    for (let j = 1; j <= seconds; j++) {
      now += 1000;
      engine.handlers.timeUpdate(j * 1000);
      tick();
    }
    assert.equal(soak.position, seconds * 1000);
    assert.equal(soak.engine, engine);
    soak.stop();
    await flush();
    assert.equal(timers.size, 0);
    assert.equal(engine.events.filter(x => x === 'release').length, 1);
    assert.equal(soak.engine, undefined);
  }
  assert.equal(engines.length - first, 181);
  console.log('PASS virtual 180 short sessions and 3600 playback ticks, no outstanding player or timer');
}

// A longer timestamp must not move the slider to a different subtree mid-gesture.
{
  const controls = read('player/PlaybackControls');
  const methods = controls.match(/^  private (?:splitSeek|previewSeek)\([^)]*\)[^{]*\{[\s\S]*?^  \}/gm);
  const Bar = runInNewContext(stripTypeScriptTypes(read('ui/Responsive') +
    '\nclass Bar {\n' + methods.join('\n') + '\n}\nBar'));
  const bar = Object.assign(new Bar(), { barWidth: 320, labelWidth: 90, drag: -1 });
  assert.equal(bar.splitSeek(), false);
  bar.previewSeek(5999000);
  bar.labelWidth = 105;
  bar.previewSeek(6000000);
  assert.equal(bar.splitSeek(), false);
  bar.previewSeek(-1);
  assert.equal(bar.splitSeek(), true);
  bar.previewSeek(6000000);
  bar.labelWidth = 90;
  assert.equal(bar.splitSeek(), true);
  bar.previewSeek(-1);
  assert.equal(bar.splitSeek(), false);
}

{
  const { resumePoint, watchProgress, panPosition, panLevel } = runInNewContext(stripTypeScriptTypes(
    read('player/WatchProgress') + '\n' + read('player/WatchGesture')) + '\n({resumePoint, watchProgress, panPosition, panLevel})');
  const video = { bvid: 'demo', cid: 1, parts: [{ cid: 1 }, { cid: 2 }] };
  const history = () => [{ id: 'demo', cid: 2, progress: 12 }];
  const noHistory = () => assert.fail('unexpected history read');
  assert.deepEqual({ ...resumePoint(video, true, 0, 0, history) }, { part: 1, position: 12000 });
  assert.deepEqual({ ...resumePoint(video, false, 2, 5000, noHistory) }, { part: 1, position: 0 });
  assert.equal(resumePoint(video, true, 9, 5000, noHistory).position, 0);
  assert.equal(resumePoint(video, true, 1, 5000, noHistory).position, 5000);
  assert.equal(resumePoint({ ...video, seasonId: 6 }, true, 0, 0, noHistory).position, 0);
  assert.equal(watchProgress(false, 2000, 5000, false, false), undefined);
  assert.equal(watchProgress(true, 999, 5000, false, true), undefined);
  assert.equal(watchProgress(true, 3999, 5000, false, false), 3);
  assert.equal(watchProgress(true, 4000, 5000, false, false), -1);
  assert.equal(watchProgress(true, 4000, 0, false, true), -1);
  assert.equal(watchProgress(true, 4000, 5000, true, true), 4);
  assert.equal(panPosition(0, 360, 360, 600000), 120000);
  assert.equal(panPosition(3000, -100, 200, 8000), 0);
  assert.equal(panLevel(0.5, 300, 200), 0);
  assert.equal(panLevel(0.5, -300, 200), 1);
  console.log('PASS watch progress, preview and gesture limits');
}

{
  const levels = [], hints = [];
  let level = 8, max = 15, min = 0;
  let change, route;
  const manager = {
    getVolumeByStream: () => level,
    getMinVolumeByStream: () => min,
    getMaxVolumeByStream: () => max,
    on: (_, usage, cb) => { assert.equal(usage, 1); change = cb; },
    off: (_, cb) => { assert.equal(cb, change); change = undefined; }
  };
  const routing = {
    on: (_, info, cb) => { assert.equal(info.usage, 1); route = cb; },
    off: (_, cb) => { assert.equal(cb, route); route = undefined; }
  };
  const audio = { StreamUsage: { STREAM_USAGE_MUSIC: 1 },
    getAudioManager: () => ({ getVolumeManager: () => manager, getRoutingManager: () => routing }) };
  const MediaVolumeGesture = runInNewContext(stripTypeScriptTypes(
    read('player/WatchGesture') + '\n' + read('player/MediaVolumeGesture')) + '\nMediaVolumeGesture', { audio, canIUse: () => true });
  const volume = new MediaVolumeGesture();
  volume.attach(value => levels.push(value), text => hints.push(text));
  assert.deepEqual(levels, []);
  volume.begin();
  volume.move(40, 150);
  volume.move(41, 150);
  assert.deepEqual(levels, [4]);
  assert.equal(hints.length, 0); // A request isn't evidence that the device applied it.
  level = 4;
  change({ volume: 4 });
  assert.equal(hints.at(-1), '音量 27%');
  volume.move(150, 150);
  assert.equal(levels.at(-1), 0);
  volume.end();
  level = 0;
  change({ volume: 0 });
  assert.equal(hints.at(-1), '音量 0%');
  level = 3;
  change({ volume: 3 });
  assert.equal(levels.at(-1), undefined);
  volume.begin();
  volume.move(-20, 150);
  assert.equal(levels.at(-1), 5);
  route([]);
  const count = levels.length;
  volume.move(-90, 150);
  assert.equal(levels.length, count);
  min = 1; max = 10; level = 6;
  volume.begin();
  volume.move(-150, 150);
  assert.equal(levels.at(-1), 10);
  const top = volume.move(-250, 150);
  volume.move(top + 18, 150);
  assert.equal(levels.at(-1), 9, 'reversing at maximum must not consume excess distance');
  volume.move(150, 150);
  assert.equal(levels.at(-1), 1);
  const bottom = volume.move(250, 150);
  volume.move(bottom - 18, 150);
  assert.equal(levels.at(-1), 2, 'reversing at minimum must not consume excess distance');
  volume.end();
  max = min;
  volume.begin();
  volume.move(10, 150);
  assert.match(hints.at(-1), /无法调节/);
  const stale = change;
  volume.detach();
  assert.equal(change, undefined);
  assert.equal(route, undefined);
  const last = hints.length;
  stale({ volume: 1 });
  assert.equal(hints.length, last);
  console.log('PASS media volume bounds, readback, keys, route changes and disposal');
}

// Exercise real watchdog callbacks, including late samples after a user decision.
{
  mobile = true;
  const active = new TestPlayer();
  const windows = [];
  adaptiveSource = { url: 'mobile', quality: 80, low: 32, initial: 200, upgrade: 500, codec: 1,
    codecs: [1], choices: [80, 32], verifyUrl: 'https://example.org/v',
    reserve: (...args) => windows.push(args) };
  active.defaults(80, 1);
  active.start('test', 45, 'surface');
  await flush();
  const p = active.engine;
  const h = p.handlers;
  h.availableBitrates([200, 500]);
  h.stateChange('initialized');
  await flush();
  assert.equal(p.strategy.preferredBufferDuration, 60);
  h.stateChange('prepared');
  h.stateChange('playing');
  h.startRenderFrame();
  h.bitrateDone(200);
  canUpgrade = true;
  const tick = timers.get(active.recovery.watchdog).fn;
  async function sample(seconds, speed) {
    p.getPlaybackInfo = async () => ({ buffer_duration: seconds, download_rate: speed });
    now += 1000;
    h.timeUpdate(active.position + 1000);
    tick();
    await flush();
  }
  for (let i = 0; i < 4; i++) await sample(40+i, 1000);
  assert.equal(p.events.at(-1)[1], 500);
  assert.equal(windows.at(-1)[1], 120000);
  h.bitrateDone(500);
  for (const value of [13, 12, 11, 10]) await sample(value, 40);
  assert.equal(p.events.at(-1)[1], 200);
  assert.equal(active.quality, 80);
  h.bitrateDone(200);
  assert.equal(active.quality, 32);
  assert.equal(active.target, 80);
  for (const value of [62,63,64,65,66]) await sample(value, 1000);
  assert.equal(p.events.at(-1)[1], 500);
  h.bitrateDone(500);
  assert.equal(active.quality, 80);
  active.networkChanged(false);
  assert.equal(windows.at(-1)[3], true);
  assert.equal(active.reconnecting, '');
  h.bufferingUpdate(1, 0);
  assert.match(active.reconnecting, /等待恢复/);
  for (let i=0; i<12; i++) { now+=1000; tick(); }
  assert.equal(active.engine, p);
  assert.equal(active.recovery.retries, 0);
  await active.setPlaying(false);
  h.stateChange('paused');
  active.networkChanged(true);
  assert.equal(active.reconnecting, '');
  assert.equal(active.wanted, false);
  assert.equal(active.engine, p);
  active.stop();
  adaptiveSource = undefined;
  mobile = false;
  assert.equal(timers.size, 0);
  console.log('PASS mobile forward reserve, bitrate hysteresis, offline drain, pause and reconnect');
}

{
  const BufferPolicy = runInNewContext(stripTypeScriptTypes(read('player/PlaybackBuffer')) + '\nPlaybackBuffer');
  const policy = new BufferPolicy();
  const coverage = JSON.stringify({ a: { disk: [18000, 91000] }, hd: { disk: [19000, 105000] } });
  assert.equal(BufferPolicy.ahead(15000, 5000, false, coverage), 86000);
  assert.equal(BufferPolicy.ahead(12000, 5000, false, coverage), 12000, 'gap before disk');
  assert.equal(BufferPolicy.ahead(15000, 5000, true, coverage), 15000, 'unrelated rendition');
  policy.sample(15000, 180000, 1, 0, 0, 0);
  assert.equal(policy.target, 60000);
  policy.sample(16000, 180000, 1, 0, 0, 0);
  assert.equal(policy.target, 120000);
  policy.sample(18000, 180000, 2, 0, 0, 0);
  assert.equal(policy.target, 0);
  policy.sample(-1, 180000, 1, 0, 0, 0);
  assert.equal(policy.direction, 0);
  BufferPolicy.pressure++;
  policy.sample(44000, 180000, 1, 999, 10, 20);
  assert.equal(policy.target, 0);
  policy.wait(true, 100);
  policy.wait(true, 200);
  policy.wait(false, 400);
  assert.match(policy.summary(), /stalls=1 waitMs=300/);
  console.log('PASS non-overlapping relay coverage, memory pressure, speed and wait accounting');
}

// A single-track decoder cannot switch mid-frame. Only reopen after the
// watchdog confirms a real stall, and keep the user's original target.
{
  mobile = true;
  adaptiveSource = quality => ({ url: 'single', quality, choices: [80, 32], codec: 1, codecs: [1] });
  const active = new TestPlayer();
  active.defaults(80, 1);
  active.start('single', 30, 'surface');
  await flush();
  const engine = active.engine;
  engine.handlers.stateChange('prepared');
  engine.handlers.stateChange('playing');
  engine.handlers.startRenderFrame();
  engine.handlers.timeUpdate(4185);
  const watch = timers.get(active.recovery.watchdog).fn;
  engine.handlers.bufferingUpdate(1, 0);
  for (let i = 0; i < 10; i++) { now += 1000; watch(); }
  assert.equal(active.engine, engine);
  now += 1000;
  watch();
  await flush();
  assert.notEqual(active.engine, engine);
  assert.equal(active.position, 4185);
  assert.equal(active.quality, 32);
  assert.equal(active.target, 80);
  assert.equal(requestedQualities.at(-1), 32);
  active.engine.handlers.stateChange('prepared');
  active.engine.handlers.startRenderFrame();
  assert.match(active.buffer.summary(), /recoveries=1/);
  active.stop();
  assert.equal(timers.size, 0);
  console.log('PASS single track waits for an actual stall, reopens lower and preserves target');
}

{
  const seeks = [];
  const player = { duration: 40000, position: 9000, seek: value => seeks.push(value) };
  const commands = new SystemPlayer(player);
  commands.skip(-1);
  commands.skip(1);
  player.position = 31000;
  commands.skip(1);
  assert.deepEqual(seeks, [0, 24000, 40000]);
  console.log('PASS system seek remains bounded independently of screen gestures');
}

{
  let url = '';
  const track = (id, codecs, bandwidth) => ({ id, codecs, bandwidth, width: 1080, height: 720,
    baseUrl: 'https://a.bilivideo.com/' + id, backupUrl: ['https://b.bilivideo.com/' + id] });
  const data = {
    dash: { video: [track(80, 'avc1', 5000000)], audio: [track(30216, 'mp4a', 64000), track(30280, 'mp4a', 192000)] },
    volume: { measured_i: -10, target_i: -14, measured_tp: -1, target_tp: -1 },
    language: { items: [{ lang: 'en', title: '英语', production_type: 2 }, { lang: 'en' }] }
  };
  const { stream } = runInNewContext(stripTypeScriptTypes(read('data/StartupCache') + '\n' + read('data/Bili'),
    { mode: 'transform' }) + '\n({stream})', {
    sessionVersion: 1, routeId: () => 42, isMediaUrl: item => item.includes('.bilivideo.com/'),
    signedQuery: fields => 'cur_language=' + fields.cur_language,
    core: { supportsVideo: () => true, manifest: () => assert.fail('audio-only must not create a video manifest') },
    requestApi: async path => {
      url = path;
      return { result: JSON.stringify({ code: 0, data }) };
    }
  });
  const choose = (mpv, choice) => stream('BV', 1, true, 80, 0, 0, 0, true, false, mpv, '', choice);
  const source = await choose(true, { host: 'b.bilivideo.com', audio: 30216 });
  assert.equal(source.url, 'https://b.bilivideo.com/80');
  assert.equal(source.audioUrl, 'https://b.bilivideo.com/30216');
  assert.deepEqual([...source.options.tracks], [30280, 30216]);
  assert.deepEqual([...source.options.languageLabels], ['原声', '英语（AI）']);
  assert.equal(source.options.gain, Math.pow(10, -4 / 20));
  await assert.rejects(choose(true, { host: 'untrusted.example' }), /线路/);
  await assert.rejects(choose(true, { language: 'en' }), /原声翻译/);
  data.cur_language = 'en';
  for (const mpv of [true, false]) {
    const result = await choose(mpv, { audioOnly: true, language: 'en' });
    assert.equal(result.url, 'https://a.bilivideo.com/30280');
    assert.equal(result.audioUrl, undefined);
    assert.equal(result.upgrade, undefined);
    assert.equal(result.choices.length, 0);
    assert.match(url, /player\/wbi\/playurl\?cur_language=en/);
  }
  console.log('PASS manifest-backed CDN, track, translation, gain and audio-only URLs for both backends');
}

{
  const active = new TestPlayer();
  const options = { hosts: ['a', 'b'], tracks: [30280], languages: [''], gain: 0.5 };
  const plan = new PlayPlan();
  plan.qualities(80, 32);
  active.networkQuality = mobile => plan.quality(mobile);
  let rejectOnce = false;
  adaptiveSource = quality => {
    if (rejectOnce) { rejectOnce = false; throw new Error('lost route'); }
    return { url: 'ok', quality, choices: [80, 32], codec: 1, codecs: [1], options };
  };
  mobile = false;
  active.start('BV', 1, 'surface', 123000, 0, false);
  await flush();
  const first = active.engine;
  first.handlers.stateChange('prepared');
  assert.equal(active.quality, 80);
  rejectOnce = true;
  active.selectStream('线路', 2);
  await flush();
  const restored = active.engine;
  restored.handlers.stateChange('prepared');
  assert.equal(active.host, '');
  assert.equal(active.position, 123000);
  assert.deepEqual(restored.events, [['seek', 123000]]);
  const volumes = [];
  restored.setVolume = level => volumes.push(level);
  active.balance(true);
  active.segmentMute(true);
  active.segmentMute(false);
  assert.deepEqual(volumes, [0.5, 0, 0.5]);
  mobile = true;
  active.networkChanged(true);
  assert.equal(active.engine, restored);
  assert.equal(active.quality, 80);
  active.start('BV', 2, 'surface');
  await flush();
  assert.equal(active.quality, 32);
  active.stop();
  adaptiveSource = undefined;
  mobile = false;
  console.log('PASS paused selection rollback, gain after segment mute and network defaults on next start');
}
