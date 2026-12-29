import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';

const read = file => readFileSync(new URL('../../entry/src/main/ets/' + file + '.ets', import.meta.url), 'utf8')
  .replace(/^import .*$/gm, '').replace(/^export /gm, '');
let system = '0';
let observer;
let listener;
const settings = {
  general: { ACCELEROMETER_ROTATION_STATUS: 'rotation' }, domainName: { USER_PROPERTY: 'user' },
  registerKeyObserver(ctx, key, domain, callback) {
    assert.equal(observer, undefined);
    observer = callback;
    return true;
  },
  unregisterKeyObserver() { observer = undefined; },
  getValueSync() { return system; }
};
const sensor = {
  SensorId: { GRAVITY: 257 },
  on(id, callback) { assert.equal(listener, undefined); listener = callback; },
  off(id, callback) { assert.equal(callback, listener); listener = undefined; }
};
const { PhoneRotation, phonePose, followsPhone, rotationMode, ROTATION_KEY, UserPreferences } =
  runInNewContext(stripTypeScriptTypes(['data/UserPreferences', 'player/VideoRotation', 'player/PhoneRotation']
    .map(read).join('\n')) + '\n({ PhoneRotation, phonePose, followsPhone, rotationMode, ROTATION_KEY, UserPreferences })',
    { sensor, settings, deviceInfo: { deviceType: 'phone' } });

const data = new Map();
const store = new UserPreferences({
  store: { getSync: (key, fallback) => data.get(key) ?? fallback },
  write: (key, value) => data.set(key, value)
});
assert.equal(rotationMode(store, ''), 0);
store.saveOption('a', ROTATION_KEY, 1);
store.saveOption('', ROTATION_KEY, 2);
store.saveOption('bad', ROTATION_KEY, 77);
assert.deepEqual(['a', '', 'b', 'bad'].map(uid => rotationMode(store, uid)), [1, 2, 0, 0]);
for (const enabled of [true, false]) {
  assert.deepEqual([0, 1, 2].map(mode => followsPhone(mode, enabled)), [enabled, true, false]);
}
for (const xyz of [[0,0,0], [0,0,9.8], [0,-9.8,0], [7,6.9,0], [6.9,7,0], [1,1,-9]]) {
  assert.equal(phonePose(...xyz), undefined);
}
const left = { x: 9.8, y: 0, z: 0 };
// Inclined phone, gravity samples captured on PLR-AL00.
assert.equal(phonePose(-0.0083, 8.4083, 5.0468), 'portrait');
assert.equal(phonePose(7.6493, 1.0722, 6.0421), 'left');
assert.equal(phonePose(-7.6493, 1.0722, 6.0421), 'right');
assert.equal(phonePose(6, 0, 7.75), undefined);
const right = { x: -9.8, y: 0, z: 0 };
const up = { x: 0, y: 9.8, z: 0 };
const ctx = {};
const changes = [];
const rotation = new PhoneRotation(pose => changes.push(pose));
rotation.start(ctx, 0);
assert.equal(listener, undefined);
system = '1';
observer();
listener(up);
listener(up);
listener(left);
listener(right);
assert.deepEqual(changes, ['portrait', 'left', 'right']);
rotation.manual();
const old = listener;
const stale = observer;
rotation.stop();
assert.equal(listener, undefined);
assert.equal(observer, undefined);
old(up);
stale();
assert.equal(listener, undefined);
rotation.start(ctx, 0);
old(up);
listener(right);
listener(left);
assert.equal(changes.length, 3);
listener(up);
listener(left);
assert.deepEqual(changes.slice(3), ['portrait', 'left']);
system = '';
observer();
assert.equal(listener, undefined);
rotation.start(ctx, 1);
assert.equal(observer, undefined);
listener(up);
rotation.manual();
rotation.stop();
rotation.start(ctx, 1);
listener(up);
assert.equal(changes.length, 6);
listener(right);
listener(up);
assert.deepEqual(changes.slice(6), ['right', 'portrait']);
rotation.start(ctx, 2);
assert.equal(listener, undefined);
rotation.stop();
console.log('PASS phone rotation, preferences, system lock, manual override, resume and stale events');

// Execute the page's real layout callbacks with the window and player measured separately.
const page = read('player/WatchPage');
const methods = ['applyPose', 'modeChanged', 'fullLayout', 'updateViewport', 'frameBoxWidth', 'frameBoxHeight',
  'stableFrame', 'sourceScale', 'displayScale', 'settleLayout', 'resetChrome']
  .map(name => page.match(new RegExp('^  (?:private )?' + name + '\\(.*(?: }$|\\n[\\s\\S]*?^  })', 'm'))[0]).join('\n');
const Watch = runInNewContext(stripTypeScriptTypes('class Watch {\n' + methods + '\n}\nWatch'), {
  PHONE_ROTATION: true, MotionPolicy: { reduced: false }, RestoreFrame: class {},
  Motion: { options() {} }, Tempo: {}, MotionStyle: {}, PANE_GAP: 12, PLAYER_FOOTER: 48
});
const immediateMotion = () => ({ cancel() {}, run(ui, options, apply, done) { apply(); done(); } });
const watch = Object.assign(new Watch(), {
  updateDetailPane() { this.detailPane = 0; }, layoutRequest: 0, active: true, controls: false, chromeProgress: 1, hideTimer: { cancel() {} },
  surface: { getXComponentSurfaceId: () => 'fixed', getXComponentSurfaceRect: () => ({}) },
  rotation: { manual() {} }, cancelGesture() {},
  layoutMotion: immediateMotion(), chromeMotion: immediateMotion(),
  reveals: 0, reveal() { this.reveals++; },
  displayWindow: { setFull() {} }, getUIContext: () => ({ postFrameCallback() {} }),
  widthVp: 368, heightVp: 207, detailPane: 0, settleChrome() { this.chromeProgress = 1; }
});
const box = () => [watch.frameBoxWidth(), watch.frameBoxHeight()];
watch.updateViewport(368, 710);
watch.fullscreen = true;
watch.modeChanged();
watch.updateViewport(368, 810);
assert.equal(watch.enteringLandscape, true);
assert.deepEqual(box(), [368, 207]);
assert.equal(watch.fullLayout(), false);
watch.updateViewport(0, 0);
assert.equal(watch.enteringLandscape, true);
watch.updateViewport(810, 368);
assert.equal(watch.fullLayout(), true);
assert.deepEqual(box(), [810, 368]);
watch.settleLayout();
assert.equal(watch.awaitingLayout, true);
watch.widthVp = 810;
watch.heightVp = 368;
watch.settleLayout();
assert.equal(watch.awaitingLayout, false);
assert.equal(watch.reveals, 0);
watch.fullscreen = false;
watch.modeChanged();
watch.detailPane = 320;
watch.updateViewport(810, 320);
watch.settleLayout();
assert.equal(watch.fullLayout(), true, 'never render dual pane while returning');
assert.equal(watch.awaitingLayout, true);
watch.detailPane = 0;
let finishResize;
watch.layoutMotion.run = (ui, options, apply, done) => { apply(); finishResize = done; };
watch.updateViewport(368, 710);
assert.equal(watch.fullLayout(), false, 'allow portrait measurement before showing controls');
watch.settleLayout();
assert.equal(watch.awaitingLayout, true);
watch.widthVp = 368;
watch.heightVp = 207;
watch.settleLayout();
assert.equal(watch.awaitingLayout, true, 'keep chrome hidden while the surface is animating');
finishResize();
watch.layoutMotion = immediateMotion();
assert.equal(watch.awaitingLayout, false);
assert.equal(watch.reveals, 0);

const finishes = [];
watch.chromeMotion.run = (ui, options, apply, done) => { apply(); finishes.push(done); };
watch.controls = true;
watch.fullscreen = true;
watch.modeChanged();
watch.widthVp = 810;
watch.heightVp = 368;
watch.settleLayout();
watch.updateViewport(810, 368);
watch.settleLayout();
assert.equal(watch.awaitingLayout, true, 'measurements precede fade completion');
finishes.shift()();
assert.equal(watch.reveals, 1);
watch.fullscreen = false;
watch.modeChanged();
watch.fullscreen = true;
watch.modeChanged();
finishes.shift()();
assert.equal(watch.awaitingLayout, true, 'old fade cannot finish reverse transition');
assert.equal(watch.restorePortrait, true);
watch.settleLayout();
assert.equal(watch.reveals, 2);
watch.fullscreen = false;
watch.modeChanged();
watch.resetChrome();
finishes.shift()();
assert.equal(watch.awaitingLayout, false);
assert.equal(watch.restoringPortrait, false);
assert.equal(watch.chromeProgress, 1);
watch.fullscreen = true;
watch.modeChanged();
assert.equal(watch.enteringLandscape, false, 'already wide');
watch.updateViewport(368, 710);
watch.modeChanged();
watch.fullscreen = false;
watch.modeChanged();
watch.updateViewport(810, 368);
assert.equal(watch.enteringLandscape, false, 'late resize after cancellation');

// Drive the real pose policy and page together, simulating ArkUI's @Watch notification.
watch.resetChrome();
watch.fullscreen = false;
watch.updateViewport(368, 710);
watch.controls = false;
watch.chromeMotion = immediateMotion();
const requests = [];
watch.displayWindow.setFull = (full, inverted) => requests.push([full, inverted]);
const auto = new PhoneRotation(pose => {
  const previous = watch.fullscreen;
  watch.applyPose(pose);
  if (previous !== watch.fullscreen) watch.modeChanged();
});
auto.start(ctx, 1);
listener(up);
for (const direction of [left, right]) {
  for (let round = 0; round < 3; round++) {
    listener(direction);
    assert.deepEqual(requests.shift(), [true, direction === right]);
    watch.updateViewport(810, 368);
    Object.assign(watch, { widthVp: 810, heightVp: 368 });
    watch.settleLayout();
    assert.equal(watch.awaitingLayout, false);
    listener(up);
    assert.deepEqual(requests.shift(), [false, false]);
    assert.equal(watch.fullLayout(), true);
    watch.updateViewport(368, 710);
    Object.assign(watch, { widthVp: 368, heightVp: 207 });
    watch.settleLayout();
    assert.equal(watch.awaitingLayout, false);
    assert.equal(watch.controls, false);
  }
}
auto.stop();
console.log('PASS simulated left/right rotation with hidden controls, three round trips each');

// Use one decoder buffer across orientation changes; only the presentation scale moves.
for (const [width, height] of [[1920, 1080], [1080, 1920], [1920, 800], [640, 480]]) {
  Object.assign(watch, { player: { width, height }, ratio: 0, surfaceShort: 368, surfaceLong: 810,
    widthVp: 368, heightVp: 207, fullscreen: false, mini: false });
  const scale = watch.sourceScale();
  const size = () => [width, height].map(n => Math.round(n * scale * watch.displayScale()));
  const fit = (w, h) => [width, height].map(n => Math.round(n * Math.min(w / width, h / height)));
  assert.deepEqual(size(), fit(368, 207));
  watch.fullscreen = true;
  watch.modeChanged();
  assert.deepEqual(size(), fit(368, 207));
  watch.updateViewport(810, 368);
  assert.deepEqual(size(), fit(810, 368));
  Object.assign(watch, { widthVp: 810, heightVp: 368 });
  watch.settleLayout();
  watch.fullscreen = false;
  watch.modeChanged();
  // A temporary player measurement can arrive before the window swaps axes.
  Object.assign(watch, { widthVp: 368, heightVp: 368 });
  assert.deepEqual(size(), fit(810, 368), 'retain the last landscape scale until the window turns');
  watch.updateViewport(368, 710);
  assert.equal(watch.sourceScale(), scale);
  assert.deepEqual(size(), fit(368, 207), 'portrait target before area callback');
  Object.assign(watch, { widthVp: 368, heightVp: 207 });
  watch.settleLayout();
  for (const mode of [1, 2, 3, 4, 5]) {
    watch.ratio = mode;
    assert.equal(watch.displayScale(), 1);
  }
  watch.ratio = 0;
  watch.mini = true;
  assert.equal(watch.displayScale(), 1);
}
console.log('PASS stable output, portrait, landscape, ultrawide, fixed ratios and mini player');

const PlayerWindow = runInNewContext(stripTypeScriptTypes(read('player/PlayerWindow')) + '\nPlayerWindow');
const display = new PlayerWindow();
const rejects = [];
let failures = 0;
display.win = { setWindowBrightness: async () => {} };
const restoreFailures = [];
display.presentation = { setFull(full, failed) { if (!full) restoreFailures.push(failed); }, rotate: () => new Promise((_, reject) => rejects.push(reject)) };
display.onRotationFailed = () => failures++;
display.setFull(true);
display.setFull(false);
display.setFull(true);
rejects.shift()();
await Promise.resolve();
assert.equal(failures, 0);
rejects.shift()();
await Promise.resolve();
assert.equal(failures, 1);
restoreFailures.shift()();
assert.equal(failures, 1, 'ignore restore failure after reentry');
display.setFull(false);
restoreFailures.shift()();
assert.equal(failures, 2, 'current restore failure reaches page');
display.setFull(false);
display.dispose();
restoreFailures.shift()();
assert.equal(failures, 2, 'ignore failure after disposal');
console.log('PASS live surface sizing, cancellation and stale orientation failures');
