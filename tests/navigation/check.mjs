import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';

const read = name => readFileSync(new URL('../../entry/src/main/ets/' + name + '.ets', import.meta.url), 'utf8');
const ScrollNavigation = runInNewContext(stripTypeScriptTypes(
  read('ui/ScrollNavigation').replace('export class', 'class')) + '\nScrollNavigation');
const motion = new ScrollNavigation();
assert.equal(motion.move(45, 45), false);
assert.equal(motion.move(15, 60), true);
assert.equal(motion.move(-8, 52), true);
assert.equal(motion.move(2, 54), true);
assert.equal(motion.move(-9, 45), true);
assert.equal(motion.move(-3, 42), false);
assert.equal(motion.move(50, 92), true);
assert.equal(motion.move(-5, 0), false);
assert.equal(motion.move(-60, -60), false);
assert.equal(motion.move(60, 0), false);
motion.move(35, 100);
motion.reset();
assert.equal(motion.move(10, 110), false);

// Run the actual page back handler against a stack double without starting ArkUI.
const source = read('pages/Index');
const method = name => {
  const match = source.match(new RegExp('^  (?:private )?' + name + '\\(\\): [^\\n]+?(?:\\}|[\\s\\S]*?^  \\})$', 'm'));
  assert.ok(match, name);
  return match[0];
};
const Page = runInNewContext(stripTypeScriptTypes(
  'class Page {\n' + ['route', 'onBackPress', 'closeAccounts'].map(method).join('\n') + '\n}\nPage'));
const stack = ['season', 'player'];
const page = Object.assign(new Page(), {
  paths: { getAllPathName: () => stack.slice(), pop: () => stack.pop() },
  panel: '画质', fullscreen: true, previousVideos: [{ video: 'first', cid: 7, ms: 12500 }],
  tab: 1, accounts: { busy: true }, selected: 'second', selection: 0
});
const back = () => assert.equal(page.onBackPress(), true);
back();
assert.equal(page.panel, '');
assert.equal(page.fullscreen, true);
back();
assert.equal(page.fullscreen, false);
assert.equal(page.selected, 'second');
page.loadingId = 'pending';
back();
assert.equal(page.selection, 1);
assert.equal(page.selected, 'second');
back();
assert.deepEqual([page.selected, page.resumeCid, page.resume], ['first', 7, 12500]);
assert.deepEqual(stack, ['season', 'player']);
back();
assert.deepEqual(stack, ['season']);
back();
assert.equal(page.tab, 1);
assert.equal(stack.length, 0);
back();
assert.equal(page.tab, 0);
assert.equal(page.onBackPress(), false);
stack.push('inbox', 'accounts');
back();
assert.equal(stack.length, 2);
page.accounts.busy = false;
back();
assert.deepEqual(stack, ['inbox']);
page.inbox = { back: () => true };
back();
assert.deepEqual(stack, ['inbox']);
page.inbox = { back: () => false, reset: () => {} };
back();
assert.equal(stack.length, 0);
console.log('Navigation scroll and back tests passed');

// A disposed fullscreen player must restore bars even when the page leaves without a back gesture.
const system = { Orientation: { LANDSCAPE: 1, UNSPECIFIED: 0 }, getLastWindow: async () => win };
const PlayerWindow = runInNewContext(stripTypeScriptTypes(
  read('player/PlayerWindow').replace(/^import .*$/m, '').replace('export class', 'class')
) + '\nPlayerWindow', { window: system });
const changes = [];
const win = {
  getWindowProperties: () => ({ isLayoutFullScreen: true, brightness: -1 }),
  getPreferredOrientation: () => 2,
  setWindowSystemBarEnable: async names => changes.push(names.join(',')),
  setSpecificSystemBarEnabled: async (name, enabled) => changes.push(name + '=' + enabled),
  setPreferredOrientation: async value => changes.push(value),
  setWindowBrightness: async () => {}
};
const player = new PlayerWindow();
await player.attach({ getHostContext: () => ({}) });
player.setFull(true);
player.dispose();
assert.deepEqual(changes, ['', 'navigationIndicator=false', 1, 'status,navigation', 'navigationIndicator=true', 2]);
console.log('Fullscreen restoration passed');
