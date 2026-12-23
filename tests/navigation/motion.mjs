import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';
import assert from 'node:assert/strict';
import load from '../../../HAR/harmony-motion/tools/load.cjs';

const motion = load('Motion');
const preset = JSON.parse(readFileSync(new URL('../../motion-presets/VideoDetailExpand.json', import.meta.url)));
const coverRuntime = new motion.MotionRuntime(preset, ['cover']);
const source = readFileSync(new URL('../../entry/src/main/ets/motion/HomeTransition.ets', import.meta.url),'utf8')
  .split('@Component')[0].replace(/^import .*$/gm,'').replace(/^export /gm,'').replace('@Observed','');
const Transition = runInNewContext(stripTypeScriptTypes(source) + '\nHomeTransition',
  { ...motion, ...load('Geometry'), ...load('Controller'), coverRuntime });
const queue = [];
let x = 10;
const ui = {
  getComponentUtils: () => ({getRectangleById: id => ({
    windowOffset: { x: id.includes('tile') ? x : 0, y: 0 },
    size: { width: id.includes('tile') ? 100 : 320, height: 180 }
  })}),
  px2vp: v => v,
  postFrameCallback: frame => queue.push(frame)
};
const c = new Transition();
const start = () => c.begin(ui,1,3,'bv','url',8);
assert.ok(start());
assert.ok(c.back(ui,1,3,'bv','url'));
assert.equal(c.image,'');
assert.ok(start());
c.layout(ui,1,320);
c.reveal(2);
assert.ok(c.image);
c.reveal(1);
assert.equal(c.image,'');
assert.ok(c.back(ui,1,3,'bv','url'));
c.reveal(1);
assert.ok(c.image);
c.reset();
queue.splice(0).forEach(f=>f.onFrame());
assert.equal(c.image,'');
assert.ok(start());
c.layout(ui,1,320);
assert.ok(c.back(ui,1,3,'bv','url'));
assert.equal(c.back(ui,1,3,'bv','url'),false);
c.reset();
assert.ok(start());
c.layout(ui,1,320);
assert.equal(c.back(ui,1,4,'bv','url'),false);
assert.equal(c.image,'');
assert.ok(start());
c.layout(ui,1,320);
assert.equal(c.back(ui,1,3,'changed','url'),false);
x=400;
assert.equal(start(),false);
x=10;
motion.MotionPolicy.reduced=true;
assert.equal(start(),false);
console.log('PASS cover ownership, early frame, reversal, stale callbacks, revision, offscreen and reduced motion');

// A nested player unmounts the previous surface. Only a remounted, visible
// source with the correct key may finish the pending return.
motion.MotionPolicy.reduced = false;
const outer = new Transition();
const inner = new Transition();
assert.ok(outer.begin(ui, 1, 4, 'feed:BV', 'outer', 8));
outer.layout(ui, 1, 320);
outer.interrupt();
assert.ok(inner.begin(ui, 2, 0, 'screen:BV', 'inner', 8));
inner.layout(ui, 2, 320);
inner.reveal(2);
x = 400;
assert.ok(inner.back(ui, 2, 0, 'screen:BV', 'inner', true));
assert.equal(inner.image, 'inner');
x = 10;
inner.finishReturn(ui);
inner.interrupt();
assert.equal(inner.image, '');
assert.ok(outer.back(ui, 1, 4, 'feed:BV', 'outer'));
assert.equal(outer.image, 'outer');
outer.reset();
assert.ok(start());
c.reveal(1);
x = 400;
assert.ok(c.back(ui, 1, 3, 'bv', 'url', true));
c.finishReturn(ui);
assert.equal(c.image, '');
x = 10;
assert.ok(c.begin(ui, 3, 0, 'poster', 'poster.jpg', 8, true));
assert.equal(c.image, '');
c.layout(ui, 3, 0);
assert.equal(c.image, 'poster.jpg');
c.reset();
console.log('PASS nested anchors, remount, missing card fallback and poster layout');

function readClass(file, name, context) {
  const text = readFileSync(new URL('../../entry/src/main/ets/motion/' + file + '.ets', import.meta.url), 'utf8')
    .replace(/^import .*$/gm, '').replace(/^export /gm, '').replace('@Observed', '');
  return runInNewContext(stripTypeScriptTypes(text) + '\n' + name, context);
}
const Batch = readClass('FirstBatch', 'FirstBatch', { ...motion, ...load('Controller') });
const batch = new Batch();
const data = {};
batch.show(ui, data, 0);
assert.equal(batch.progress, 1);
batch.show(ui, data, 1);
assert.ok(batch.progress < 1);
batch.stop();
queue.splice(0).forEach(f => f.onFrame());
batch.show(ui, data, 1);
assert.equal(batch.progress, 1);
batch.visibility(false);
batch.show(ui, data, 2);
batch.visibility(true);
batch.show(ui, data, 2);
assert.equal(batch.progress, 1);
batch.show(ui, data, 3);
assert.ok(batch.progress < 1);
batch.stop();
motion.MotionPolicy.reduced = true;
batch.show(ui, data, 4);
assert.equal(batch.progress, 1);
console.log('PASS one entrance per batch, scroll interruption, hidden loads and reduced motion');

let listener;
const Prefs = readClass('Preferences', 'MotionPreferences', {
  ...motion, deviceInfo: { apiAvailable: n => n === 23 },
  accessibility: {
    isAnimationReduceEnabledSync: () => false,
    onAnimationReduceStateChange: fn => { assert.equal(listener, undefined); listener = fn; },
    offAnimationReduceStateChange: fn => { assert.equal(fn, listener); listener = undefined; }
  }
});
let cancelled = 0;
const prefs = new Prefs();
prefs.attach(() => cancelled++);
prefs.attach(() => cancelled++);
assert.equal(motion.MotionPolicy.reduced, false);
listener(true);
assert.equal(motion.MotionPolicy.reduced, true);
assert.equal(cancelled, 1);
prefs.detach();
assert.equal(listener, undefined);
console.log('PASS reduced motion listener, foreground re-entry and cleanup');
