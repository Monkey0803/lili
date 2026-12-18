import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';

const read = file => readFileSync(new URL('../../entry/src/main/ets/' + file + '.ets', import.meta.url), 'utf8')
  .replace(/^import .*$/gm, '').replace(/^export /gm, '').replace(/^@Observed$/gm, '');
const { PlayPlan } = runInNewContext(stripTypeScriptTypes(read('series/Progress') + '\n' + read('player/PlayPlan')) +
  '\n({PlayPlan})');
const plan = new PlayPlan();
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
const playback = { playing: true, setActive(value) { this.active = value; } };
const system = new SystemPlayer(playback);
system.visibility(false);
assert.equal(playback.active, false);
system.context = {};
system.agent = {};
system.allow(true);
system.sync();
assert.equal(playback.active, true);
assert.deepEqual(calls, ['start']);
system.dispose();
started({continuousTaskId: 9});
await new Promise(resolve => setImmediate(resolve));
assert.deepEqual(calls, ['start', 'stop:9']);
assert.equal(system.canPlay(), false);
console.log('PASS background gating and disposal during pending task start');
