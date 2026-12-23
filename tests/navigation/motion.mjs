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
