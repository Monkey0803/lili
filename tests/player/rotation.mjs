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
