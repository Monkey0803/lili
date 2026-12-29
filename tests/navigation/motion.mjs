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
const native = load('NativeMotion');
class RestoreFrame { constructor(fn) { this.onFrame = fn; } }
const environment = { ...motion, ...native, RestoreFrame, nativeCover: true, Curve: { EaseOut: 1 },
  ...load('Geometry'), ...load('Controller'), coverRuntime };
const Transition = runInNewContext(stripTypeScriptTypes(source) + '\nHomeTransition', environment);
const finishes = [];
const queue = [];
let x = 10;
const ui = {
  getComponentUtils: () => ({getRectangleById: id => ({
    windowOffset: { x: id.includes('tile') ? x : 0, y: 0 },
    size: { width: id.includes('tile') ? 100 : 320, height: 180 }
  })}),
  animateTo(options, apply) { apply(); if (options.onFinish) finishes.push(options.onFinish); },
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
assert.equal(c.image,'url');
assert.equal(c.alpha,0);
finishes.shift()();
assert.equal(c.image,'url','finishing movement must not cut off a running fade');
finishes.shift()();
assert.equal(c.image,'');
assert.equal(c.coverFor(1),'url');
assert.ok(c.back(ui,1,3,'bv','url'));
c.reveal(1);
assert.ok(c.image);
c.reset();
queue.splice(0).forEach(f=>f.onFrame());
assert.equal(c.image,'');
assert.ok(start());
c.layout(ui,1,320);
const entering = finishes.at(-1);
const base = c.base;
assert.ok(c.back(ui,1,3,'bv','url'));
entering();
assert.equal(c.image,'url');
assert.equal(c.base,base);
assert.equal(c.box.x,10);
assert.equal(c.coverFor(1),'');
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
const Batch = readClass('FirstBatch', 'FirstBatch', { ...motion, ...native,
  Motion: { options: () => ({duration:150}) }, RestoreFrame });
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
  ...motion, ...native, deviceInfo: { apiAvailable: n => n === 23 },
  accessibility: {
    isAnimationReduceEnabledSync: () => false,
    onAnimationReduceStateChange: fn => { assert.equal(listener, undefined); listener = fn; },
    offAnimationReduceStateChange: fn => { assert.equal(fn, listener); listener = undefined; }
  }
});
let cancelled = 0;
const prefs = new Prefs();
prefs.attach(value => { if (value) cancelled++; });
prefs.attach(value => { if (value) cancelled++; });
assert.equal(motion.MotionPolicy.reduced, false);
listener(true);
assert.equal(motion.MotionPolicy.reduced, true);
assert.equal(cancelled, 1);
prefs.detach();
assert.equal(listener, undefined);
console.log('PASS reduced motion listener, foreground re-entry and cleanup');

motion.MotionPolicy.reduced = false;
const late = new Transition();
assert.ok(late.begin(ui, 17, 5, 'cover', 'wait.webp', 8));
late.layout(ui, 17, 320);
assert.equal(late.base.width, 100);
assert.equal(late.sx, 3.2);
assert.equal(late.sy, 1);
assert.equal(late.zoom, 3.2);
finishes.at(-1)();
assert.equal(late.image, '', 'root layer yields to the static player cover');
assert.equal(late.coverFor(17), 'wait.webp');
assert.equal(late.coverFor(18), '');
assert.ok(late.back(ui, 17, 5, 'cover', 'wait.webp'));
late.reveal(17);
assert.equal(late.image, 'wait.webp');
queue.splice(0).forEach(f => f.onFrame());
finishes.at(-1)();
assert.equal(late.image, '');
assert.equal(late.coverFor(17),'');
console.log('PASS late frame, static handoff and stale callback during return');

const fresh = new Batch();
fresh.show(ui, data, 7);
assert.equal(fresh.opacity,0.72);
assert.equal(fresh.offset,6);
queue.splice(0).forEach(f=>f.onFrame());
assert.equal(fresh.opacity,1);
const oldEnd = finishes.at(-1);
fresh.show(ui,data,8);
oldEnd();
assert.equal(fresh.progress,0);
fresh.stop();
queue.splice(0).forEach(f=>f.onFrame());
assert.equal(fresh.progress,1);
assert.equal(fresh.offset,0);
console.log('PASS native list transactions and interruption prevent stale revision cleanup');

const legacyPreset = structuredClone(preset);
legacyPreset.steps[0].duration = 777;
legacyPreset.steps[0].curve = motion.Easing.Spring;
legacyPreset.exitMs = 321;
legacyPreset.locked = true;
coverRuntime.replace(JSON.stringify(legacyPreset));
environment.nativeCover = false;
const legacy = new Transition();
assert.ok(legacy.begin(ui, 99, 0, 'override', 'pic', 8));
legacy.layout(ui, 99, 320);
assert.equal(legacy.nominal,777);
assert.ok(legacy.flight);
assert.ok(legacy.back(ui, 99, 0, 'override', 'pic'));
assert.equal(legacy.nominal,321);
legacy.reset();
queue.splice(0).forEach(f => f.onFrame());
assert.equal(legacy.image, '');
console.log('PASS developer override preserves explicit timing and sampled spring');

environment.nativeCover = true;
const warm = new Transition();
warm.prime(ui,'one','one.webp');
assert.equal(warm.primed,true);
assert.equal(warm.alpha,0);
warm.releasePrime(ui,false);
assert.ok(warm.begin(ui,31,1,'one','one.webp',8));
queue.splice(0).forEach(f=>f.onFrame());
assert.equal(warm.image,'one.webp');
assert.equal(warm.alpha,1);
warm.prime(ui,'another','two.webp');
assert.equal(warm.image,'one.webp');
warm.reset();
warm.prime(ui,'one','one.webp');
warm.releasePrime(ui,true);
assert.equal(warm.image,'');
warm.prime(ui,'one','one.webp');
warm.releasePrime(ui,false);
queue.splice(0).forEach(f=>f.onFrame());
assert.equal(warm.image,'');
console.log('PASS primed cover survives click and clears on cancelled or unclaimed touches');
