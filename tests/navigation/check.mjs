import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';

const read = name => readFileSync(new URL('../../entry/src/main/ets/' + name + '.ets', import.meta.url), 'utf8');
const { ScrollNavigation, hiddenBars } = runInNewContext(stripTypeScriptTypes(
  read('ui/ScrollNavigation').replace(/^export /gm, '')) + '\n({ ScrollNavigation, hiddenBars })');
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
  const match = source.match(new RegExp('^  (?:private )?' + name + '\\([^)]*\\): [^\\n]+?(?:\\}|[\\s\\S]*?^  \\})$', 'm'));
  assert.ok(match, name);
  return match[0];
};
const Page = runInNewContext(stripTypeScriptTypes(
  'class Page {\n' + ['route', 'onBackPress', 'closeAccounts', 'currentPage', 'popPage', 'chrome', 'scroll', 'chooseChannel'].map(method).join('\n') + '\n}\nPage'), { hiddenBars, FeedTab: { Channel: 3 }, HdsAnimationMode: { SCROLL_ANIMATION: 1 } });
const stack = ['season', 'player', 'player'];
const chat = { sending: true };
const routes = [{ inbox: chat }, { id: 7, cid: 12, ms: 12500 }, { id: 9 }];
const page = Object.assign(new Page(), {
  paths: { size: () => stack.length, getParamByIndex: i => routes[i], getAllPathName: () => stack.slice(), pop: () => stack.pop() },
  panel: '画质', fullscreen: true, playerId: 9,
  tab: 1, accounts: { busy: true }, selection: 0
});
const back = () => assert.equal(page.onBackPress(), true);
routes[2].blocksDismiss = () => true;
back();
assert.equal(page.panel, '画质');
assert.equal(page.fullscreen, true);
routes[2].blocksDismiss = () => false;
back();
assert.equal(page.panel, '');
assert.equal(page.fullscreen, true);
back();
assert.equal(page.fullscreen, false);
assert.equal(page.playerId, 9);
page.loadingId = 'pending';
back();
assert.equal(page.selection, 1);
assert.equal(page.playerId, 9);
back();
assert.deepEqual([page.playerId, page.currentPage().cid, page.currentPage().ms], [7, 12, 12500]);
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
assert.equal(chat.sending, true);
back();
assert.deepEqual(stack, ['inbox']);
chat.sending = false;
back();
assert.equal(stack.length, 0);
stack.push('library', 'library');
back();
assert.deepEqual(stack, ['library']);
back();
assert.equal(stack.length, 0);
for (const top of [true, false]) {
  for (const bottom of [true, false]) {
    const bars = hiddenBars(true, top, bottom);
    assert.equal(bars.topHidden, top);
    assert.equal(bars.bottomHidden, bottom);
    assert.equal(hiddenBars(false, top, bottom).topHidden, false);
    assert.equal(hiddenBars(false, top, bottom).bottomHidden, false);
  }
}
// Small per-frame deltas must accumulate until the visibility actually changes.
const animations = [];
Object.assign(page, {
  tab: 1, motion: new ScrollNavigation(), autoTop: false, autoBottom: true,
  topHidden: false, bottomHidden: false,
  controller: { applyHideAnimation: () => animations.push('hide'), applyShowAnimation: () => animations.push('show') }
});
for (let y = 5; y <= 80; y += 5) { page.scroll(1, 5, y); }
assert.equal(page.topHidden, false);
assert.equal(page.bottomHidden, true);
stack.push('season');
page.scroll(1, -30, 50);
stack.pop();
page.scroll(2, -30, 50);
assert.deepEqual(animations, ['hide']);
page.scroll(1, -12, 68);
assert.deepEqual(animations, ['hide', 'show']);

let refreshes = 0;
const selections = [];
Object.assign(page, {
  tab: 0, channelsVisible: true, feed: { section: 0, channel: 0 },
  switchTo: (section, channel) => { page.feed = { section, channel }; selections.push(channel); },
  refresh: () => refreshes++
});
back();
assert.equal(page.channelsVisible, false);
assert.equal(page.feed.section, 0);
for (const index of [0, 1, 1]) {
  page.channelsVisible = true;
  page.chooseChannel(index);
  assert.equal(page.channelsVisible, false);
}
assert.deepEqual(selections, [0, 1]);
assert.equal(refreshes, 1);

const NavigationPage = runInNewContext(stripTypeScriptTypes(
  read('ui/NavigationPage').replace(/^import .*$/gm, '').replace('export class', 'class')
) + '\nNavigationPage', { Scroller: class {} });
const first = new NavigationPage('剧集详情');
const second = new NavigationPage('剧集详情');
assert.notEqual(first.id, second.id);
assert.notEqual(first.scroller, second.scroller);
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
