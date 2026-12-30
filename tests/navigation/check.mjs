import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';

const read = name => readFileSync(new URL('../../entry/src/main/ets/' + name + '.ets', import.meta.url), 'utf8');
const { ScrollNavigation, hiddenBars, SHORT_SCROLL } = runInNewContext(stripTypeScriptTypes(
  (read('ui/ScrollNavigation') + readFileSync(new URL(
    '../../entry/oh_modules/harmony_ui/src/main/ets/navigation/HuiScrollNavigation.ets', import.meta.url), 'utf8'))
    .replace(/^export /gm, '')) + '\n({ ScrollNavigation: HuiScrollNavigation, hiddenBars: huiHiddenBars, SHORT_SCROLL })');
assert.equal(SHORT_SCROLL.alwaysEnabled, true);
const ets = new URL('../../entry/src/main/ets/', import.meta.url);
const imports = new Map();
for (const path of readdirSync(ets, { recursive: true }).filter(path => path.endsWith('.ets'))) {
  const code = readFileSync(new URL(path, ets), 'utf8');
  const relative = [...code.matchAll(/from\s+['"](\.[^'"]+)['"]/g)];
  imports.set(path, relative.map(([, spec]) => new URL(spec + '.ets', new URL(path, ets)).href.slice(ets.href.length)));
  for (const binding of code.match(/\.bindMenu\(.*/g) ?? []) {
    assert.ok(binding.includes('huiMenuOptions(this.ui'), path + ' menu uses the current material policy');
  }
  const containers = code.match(/^\s*(?:List|Scroll|Grid)\(/gm) ?? [];
  const springs = code.match(/\.edgeEffect\(EdgeEffect\.Spring, SHORT_SCROLL\)/g) ?? [];
  assert.equal(springs.length, containers.length, path + ' short-content spring coverage');
}
// Settings may reuse player panels, but playback must work without personal pages.
const visited = new Set();
function verifyPlayerImports(path, trail) {
  if (visited.has(path)) return;
  visited.add(path);
  assert.ok(!path.startsWith('personal/'), [...trail, path].join(' -> '));
  for (const dependency of imports.get(path) ?? []) verifyPlayerImports(dependency, [...trail, path]);
}
for (const path of imports.keys()) {
  if (path.startsWith('player/')) verifyPlayerImports(path, []);
}
const materialSettings = read('personal/SettingsPage');
assert.match(materialSettings, /this.preference\(MATERIAL\)/);
assert.match(materialSettings, /\['自适应', '精致', '柔和', '流畅'\]/);
assert.match(read('ui/NavigationStyle'), /materialLevel: theme.materialLevel/);
assert.match(read('pages/Index'), /this.recent.materialLevel\(\)/);
assert.match(materialSettings, /SwitchControl\(\{ label: IMMERSIVE, checked: this.ui.materialEnabled/);
assert.match(materialSettings, /\.enabled\(kind !== MATERIAL \|\| \(this.ui.materialEnabled/);
await import('./settings.mjs');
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
const methodFrom = code => name => {
  const match = code.match(new RegExp('^  (?:private )?' + name + '\\([^)]*\\): [^\\n]+?(?:\\}|[\\s\\S]*?^  \\})$', 'm'));
  assert.ok(match, name);
  return match[0];
};
const method = methodFrom(source);
// Run the destination's request lifecycle with controlled response ordering.
const loading = read('player/PlayerLoading');
const videoRequests = [];
const resolved = [];
const Loader = runInNewContext(stripTypeScriptTypes(
  loading.slice(loading.indexOf('async function resolveVideo'), loading.indexOf('  @Builder'))
    .replace('@Component\nexport struct', 'class').replace(/@(State|Prop) /g, '') + '}\nPlayerLoading'), {
  detail: bvid => new Promise((resolve, reject) => videoRequests.push({ bvid, resolve, reject })),
  pgc: async path => ({ path, parts: [{ epId: 3, cid: 42 }] }), toVideo: value => value
});
const loader = Object.assign(new Loader(), { target: { bvid: 'BV1' }, ready: video => resolved.push(video) });
const offline = loader.load();
videoRequests[0].reject(new Error('offline'));
await offline;
assert.equal(loader.failed, true);
const retry = loader.load();
assert.equal(loader.failed, false);
assert.equal(videoRequests[1].bvid, 'BV1');
videoRequests[1].resolve({ bvid: 'BV1' });
await retry;
assert.equal(resolved.length, 1);
const abandoned = loader.load();
loader.aboutToDisappear();
videoRequests[2].resolve({ bvid: 'late' });
await abandoned;
assert.equal(resolved.length, 1);
loader.target = { bvid: 'ep3', cid: 40, seasonId: 7 };
await loader.load();
assert.equal(loader.failed, true);
loader.target.cid = 42;
await loader.load();
assert.equal(resolved[1].path, 'view/web/season?season_id=7');
assert.equal(videoRequests.length, 3);

// A rotation can change the first Grid row while preserving its intra-row offset.
const homeFrames = [];
const Home = runInNewContext(stripTypeScriptTypes(
  'class Home {\n' + ['homeItem', 'play', 'videoReady', 'restoreHomePosition'].map(method).join('\n') + '\n}\nHome'),
  { FeedTab: { Ranking: 2, Channel: 3 }, RestoreFrame: class { constructor(fn) { this.onFrame = fn; } }, startup: { open() {} }, NavigationPage: class { static next = 0; id = ++this.constructor.next; }, ScrollAlign: { START: 'start' }, LengthMetrics: { vp: n => n } });
const jumps = [];
let depth = 0;
let opened;
let rect = { y: -20, height: 160 };
const home = Object.assign(new Home(), {
  getUIContext: () => ({ postFrameCallback: f => homeFrames.push(f) }),
  edges: { top: 40 }, playerId: -1, tab: 0, homeFirst: 15, homeWidth: 400, rootVisible: true, rootGridInset: () => 80,
  feed: { source: { version: 1 } }, paths: { size: () => depth }, push: (route, page) => { assert.equal(route, 'player'); opened = page; depth++; },
  scroller: { getItemRect: () => rect, scrollToIndex: (...args) => jumps.push(args) }
});
home.play({ bvid: 'BV1', title: 'preview', pic: 'cover', cid: 8, progress: 15 });
const firstPlayer = opened;
assert.equal(firstPlayer.target.title, 'preview');
assert.equal(firstPlayer.ms, 15000);
assert.equal(firstPlayer.cid, 8);
assert.equal(firstPlayer.video, undefined);
assert.equal(home.pendingPlayerId, firstPlayer.id);
home.play({ bvid: 'BV2' });
assert.equal(depth, 1);
home.videoReady(firstPlayer, { bvid: 'BV1' });
assert.equal(home.pendingPlayerId, -1);
assert.equal(firstPlayer.video.bvid, 'BV1');
home.rootVisible = false;
home.homeWidth = 800;
home.homeFirst = 12;
rect = { y: 168, height: 160 };
home.edges.top = 0;
home.play({ bvid: 'BV2' }, undefined, firstPlayer.id);
assert.equal(home.playerSourceTop, 40);
home.edges.top = 40;
assert.equal(depth, 2);
const child = opened;
home.playerId = firstPlayer.id;
home.videoReady(child, { bvid: 'BV2' });
assert.equal(child.video, undefined);
depth = 1;
home.restoreHomePosition();
depth = 0;
home.playerId = -1;
home.restoreHomePosition();
home.rootVisible = true;
home.restoreHomePosition();
assert.equal(jumps.length, 0);
home.homeWidth = 400;
homeFrames.shift().onFrame();
assert.equal(jumps.length, 0);
home.restoreHomePosition();
home.restoreHomePosition();
assert.equal(jumps.length, 1);
assert.deepEqual(jumps[0].slice(0, 3), [15, false, 'start']);
assert.equal(jumps[0][3].extraOffset, 100);
home.play({ bvid: 'BV1' });
depth = 0;
home.playerId = -1;
home.restoreHomePosition();
assert.equal(home.homePosition, undefined);
home.play({ bvid: 'BV1' });
depth = 0;
home.playerId = -1;
home.feed.source.version++;
rect = { y: 0, height: 0 };
home.restoreHomePosition();
assert.equal(home.homePosition, undefined);
assert.equal(jumps.length, 1);
for (let i = 0; i < 20; i++) {
  rect = { y: -i, height: 160 };
  home.homeFirst = 2 * i;
  home.play({ bvid: 'BV' + i });
  depth = 0;
  home.playerId = -1;
  rect = undefined;
  home.restoreHomePosition();
  assert.ok(home.homePosition);
  rect = { y: 100, height: 160 };
  home.restoreHomePosition();
  home.restoreHomePosition();
  assert.equal(jumps.at(-1)[0], 2 * i);
  assert.equal(jumps.at(-1)[3].extraOffset, 80 + i);
}
assert.equal(jumps.length, 21);
home.play({ bvid: 'target' }, undefined, -1, 43);
depth = 0;
home.playerId = -1;
home.homeWidth = 720;
home.restoreHomePosition();
home.restoreHomePosition();
assert.equal(homeFrames.length, 1);
homeFrames.shift().onFrame();
assert.deepEqual(jumps.at(-1), [43, false, 'start']);
// A destination may cover the grid between scheduling and the next frame.
home.homeWidth = 820;
home.restoreHomePosition();
depth = 1;
homeFrames.shift().onFrame();
assert.equal(jumps.length, 22);
depth = 0;
home.restoreHomePosition();
assert.equal(homeFrames.length, 1);
homeFrames.shift().onFrame();
assert.equal(jumps.length, 23);
home.restoreHomePosition();
assert.equal(homeFrames.length, 0);
home.homeWidth = 830;
home.restoreHomePosition();
home.homePosition = undefined;
homeFrames.shift().onFrame();
assert.equal(jumps.length, 23);
home.scroller.getItemRect = () => { throw new Error('detached'); };
const seasonVideo = { bvid: 'season' };
home.play({ bvid: 'season', cid: 11 }, seasonVideo);
assert.equal(opened.video, seasonVideo);
assert.equal(opened.cid, 11);
assert.equal(home.pendingPlayerId, -1);
assert.equal(home.homePosition, undefined);
assert.equal(depth, 1);

const Page = runInNewContext(stripTypeScriptTypes(
  'class Page { filters = []; coverMotion = { reset() {}, interrupt() {} };\n' + ['route', 'backFromCaptions', 'onBackPress', 'closeAccounts', 'currentPage', 'popPage', 'chrome', 'scroll', 'destinationScroll', 'collapsedTitle', 'selectTab', 'chooseChannel'].map(method).join('\n') + '\n}\nPage'), { hiddenBars, FeedTab: { Channel: 3 }, HdsAnimationMode: { SCROLL_ANIMATION: 1 } });
const stack = ['season', 'player', 'player'];
const chat = { sending: true };
const routes = [{ inbox: chat }, { id: 7, cid: 12, ms: 12500 }, { id: 9 }];
const page = Object.assign(new Page(), {
  paths: { size: () => stack.length, getParamByIndex: i => routes[i], getAllPathName: () => stack.slice(), pop: () => stack.pop() },
  panel: '画质', fullscreen: true, playerId: 9,
  tab: 1, motion: new ScrollNavigation(), bottomHidden: false, accounts: { busy: true }
});
const detail = Object.assign(routes[2], { motion: new ScrollNavigation() });
const inactive = Object.assign(routes[1], { motion: new ScrollNavigation() });
page.autoTop = true;
page.destinationScroll(detail, 70, 70);
assert.equal(page.hiddenDestination, detail.id);
assert.equal(page.collapsedTitle('player', detail), false);
const visiblePage = Object.assign(new Page(), { autoTop: true, hiddenDestination: detail.id, discovery: { visible: true } });
assert.equal(visiblePage.collapsedTitle('library', detail), true);
assert.equal(visiblePage.collapsedTitle('library', inactive), false);
assert.equal(visiblePage.collapsedTitle('wall', { ...detail, timeline: { uid: '42' } }), false);
assert.equal(visiblePage.collapsedTitle('search', detail), false);
visiblePage.discovery.visible = false;
assert.equal(visiblePage.collapsedTitle('search', detail), true);
visiblePage.autoTop = false;
assert.equal(visiblePage.collapsedTitle('library', detail), false);
page.destinationScroll(inactive, 70, 70);
assert.equal(inactive.motion.hidden, false);
assert.equal(page.motion.hidden, false);
assert.equal(page.bottomHidden, false);
page.destinationScroll(detail, -14, 56);
assert.equal(page.hiddenDestination, -1);
page.autoTop = false;
page.destinationScroll(detail, 70, 126);
assert.equal(page.hiddenDestination, -1);
const back = () => assert.equal(page.onBackPress(), true);
routes[2].blocksDismiss = () => true;
back();
assert.equal(page.panel, '画质');
assert.equal(page.fullscreen, true);
routes[2].blocksDismiss = () => false;
back();
assert.equal(page.panel, '');
assert.equal(page.fullscreen, true);
page.panel = '字幕与画面';
back();
assert.equal(page.panel, '播放设置');
assert.equal(page.fullscreen, true);
back();
assert.equal(page.panel, '');
assert.equal(page.fullscreen, true);
routes[2].unlockPlayer = () => true;
back();
assert.equal(page.fullscreen, true);
routes[2].unlockPlayer = () => false;
back();
assert.equal(page.fullscreen, false);
assert.equal(page.playerId, 9);
page.pendingPlayerId = 9;
back();
assert.deepEqual([page.playerId, page.currentPage().cid, page.currentPage().ms], [7, 12, 12500]);
assert.equal(page.pendingPlayerId, -1);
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
let selecting = true;
routes[0].libraryControls = { back: () => false };
routes[1].libraryControls = { back: () => { const consumed = selecting; selecting = false; return consumed; } };
back();
assert.deepEqual(stack, ['library', 'library']);
assert.equal(selecting, false);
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

// Native HDS can return to the initial style while a restored title still overlays content.
{
  const titlePage = runInNewContext(stripTypeScriptTypes(
    read('ui/NavigationStyle').replace(/^import .*$/gm, '').replace(/^export /gm, '') +
    '\nclass Titles {\n' + method('rootTitle') + '\n}\nnew Titles()'), {
    HUI_TITLE_HEIGHT: 56, $r: key => key,
    huiTitleOptions: config => ({ content: {}, style: {
      originalStyle: { contentStyle: {}, backgroundStyle: { backgroundColor: 'clear' } },
      scrollEffectStyle: { contentStyle: {}, backgroundStyle: { backgroundColor: config.scrim } }
    } })
  });
  // All root actions live in the tab-specific builder. No native menu can leak across tabs.
  for (const tab of [0, 1, 2, 3, 0]) {
    Object.assign(titlePage, { tab, ui: { accent: 'rose' } });
    assert.equal(titlePage.rootTitle().content.menu, undefined);
  }
  const remembered = [];
  const probe = Object.assign(new Page(), {
    filters: [0, 1].map(index => ({ remember: () => remembered.push(index) })),
    getUIContext: () => ({}),
    tab: 0, paths: page.paths, motion: new ScrollNavigation(),
    autoTop: true, autoBottom: false, bottomHidden: false, feed: {}
  });
  const style = () => Object.assign(titlePage, { tab: probe.tab, ui: { immersive: true },
    autoTop: probe.autoTop }).rootTitle().style.originalStyle.backgroundStyle;
  for (const tab of [0, 1, 2]) {
    probe.selectTab(tab);
    assert.equal(style().maskExtraHeight, 0);
    probe.scroll(tab, 100, 100);
    assert.equal(probe.topHidden, true);
    probe.scroll(tab, -25, 75);
    probe.scroll(tab, -10, 65);
    assert.equal(probe.topHidden, false);
    assert.ok(style().blurRadius > 0);
    assert.equal(style().backgroundColor, 'app.color.navigation_scrim');
  }
  probe.selectTab(3);
  // Each group is remembered before hiding and again when leaving its visible tab.
  assert.deepEqual(remembered, [0, 0, 1, 1]);
  assert.equal(style().backgroundColor, 'clear');
  probe.selectTab(0);
  assert.ok(style().blurRadius > 0);
  titlePage.ui = { immersive: false, materialEnabled: false };
  const plain = titlePage.rootTitle().style.originalStyle.backgroundStyle;
  assert.equal(plain.backgroundColor, 'app.color.start');
  assert.equal(plain.blurRadius, 0);
  probe.autoTop = false;
  assert.equal(style().backgroundColor, 'clear');
}

// The native recognizer decides timing. A switch must not supply the first tap.
const Tabs = runInNewContext(stripTypeScriptTypes('class Tabs { filters = []; tab = 0; selectedPresses = 0;\n' +
  ['selectTab', 'pressTab', 'doubleTapTab'].map(method).join('\n') + '\n}\nTabs'), { Edge: { Top: 0 } });
const actions = [];
const tabs = Object.assign(new Tabs(), {
  coverMotion: { reset() {} }, chrome() {}, refresh: () => actions.push('home'),
  seriesRoot: { refresh: () => actions.push('series') },
  dynamicRoot: { refresh: () => actions.push('dynamic') },
  personalRoot: { scroller: { scrollEdge: edge => actions.push('top' + edge) } }
});
const tap = index => {
  tabs.pressTab(index);
  tabs.selectTab(index);
  tabs.selectTab(index);
};
for (const index of [0, 1, 2, 3]) {
  if (index) {
    tap(index);
    tap(index);
    tabs.doubleTapTab(index);
    assert.equal(actions.length, index);
  }
  tap(index);
  tap(index);
  tabs.doubleTapTab(index);
  tabs.doubleTapTab(index);
}
assert.deepEqual(actions, ['home', 'series', 'dynamic', 'top0']);

// A tab click and the HDS change notification describe the same selection.
Object.assign(page, { autoTop: true, seriesOrderVisible: true, channelsVisible: false });
page.scroll(1, 60, 100);
assert.equal(page.topHidden, true);
for (const tab of [2, 3, 0, 1]) {
  const previous = page.tab;
  page.selectTab(tab);
  page.selectTab(tab);
  page.scroll(previous, 60, 120);
  assert.equal(page.tab, tab);
  assert.equal(page.topHidden, false);
  assert.equal(page.bottomHidden, false);
  assert.equal(page.motion.hidden, false);
}
assert.equal(page.seriesOrderVisible, false);
back();
assert.equal(page.tab, 0);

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
assert.equal(refreshes, 0);

// Exercise the callbacks passed to the custom title bar.
{
  const events = [];
  let actions;
  const builder = source.match(/^  rootHeader\(\) \{[\s\S]*?^  \}/m)[0];
  const root = runInNewContext(stripTypeScriptTypes('class Root {\n' + builder + '\n}\nnew Root()'), {
    NavigationHeader: props => { actions = props; }, NavigationPage: class {},
    $seriesKind: 0, $seriesOrder: 0, $seriesOrderVisible: false
  });
  Object.assign(root, {
    filters: [{ remember: () => events.push('remember') }], getUIContext: () => ({}),
    refresh: () => events.push('refresh'), discovery: { input: value => events.push(value) },
    push: route => events.push(route)
  });
  root.rootHeader();
  actions.openChannels();
  assert.equal(root.channelsVisible, true);
  actions.refreshHome();
  actions.openSearch();
  assert.deepEqual(events, ['remember', 'refresh', '', 'search']);
}

const headerMethod = methodFrom(read('pages/NavigationHeader'));
const Header = runInNewContext(stripTypeScriptTypes('class Header {\n' +
  ['pickHome', 'pickSeries'].map(headerMethod).join('\n') + '\n}\nHeader'),
  { FeedTab: { Channel: 3 }, isFollowList: index => index >= 6 });
const picks = [];
const header = Object.assign(new Header(), {
  feed: { section: 0 }, seriesKind: 0, getUIContext: () => ({}),
  filters: [{ remember: () => picks.push('home') }, { remember: () => picks.push('remember') }],
  switchTo(index) { this.feed.section = index; picks.push(index); }
});
for (const index of [0, 1, 1, 2]) header.pickHome(index);
assert.equal(header.feed.section, 2);
header.feed.section = 3;
header.pickHome(0);
for (const index of [0, 5, 7, 7, 6, 1]) header.pickSeries(index);
assert.equal(header.seriesKind, 1);
assert.deepEqual(picks, [1, 2, 'home', 0, 'remember', 'remember']);

const NavigationPage = runInNewContext(stripTypeScriptTypes(
  read('ui/ScrollPage').replace('export class', 'class') + '\n' +
  read('pages/NavigationPage').replace(/^import .*$/gm, '').replace('export class', 'class')
) + '\nNavigationPage', { Scroller: class {}, HuiScrollNavigation: ScrollNavigation });
const first = new NavigationPage('剧集详情');
const second = new NavigationPage('剧集详情');
assert.notEqual(first.id, second.id);
assert.notEqual(first.scroller, second.scroller);
console.log('Navigation scroll and back tests passed');

// A disposed fullscreen player must restore bars even when the page leaves without a back gesture.
const system = { Orientation: { LANDSCAPE: 1, LANDSCAPE_INVERTED: 4, UNSPECIFIED: 0 }, getLastWindow: async () => win };
const edgeTimers = new Map();
let edgeId = 0;
const PlayerWindow = runInNewContext(stripTypeScriptTypes(
  readFileSync(new URL('../../entry/oh_modules/harmony_ui/src/main/ets/media/HuiVideoWindow.ets',
    import.meta.url), 'utf8').replace(/^import .*$/gm, '').replace('export class', 'class') + '\n' +
  read('player/PlayerWindow').replace(/^import .*$/gm, '').replace('export class', 'class')
) + '\nPlayerWindow', { window: system, deviceInfo: { deviceType: 'phone' }, canIUse: () => true,
  setTimeout(fn, ms) { assert.equal(ms, 350); edgeTimers.set(++edgeId, fn); return edgeId; },
  clearTimeout(id) { edgeTimers.delete(id); }
});
const changes = [];
const win = {
  getWindowProperties: () => ({ isLayoutFullScreen: true, isKeepScreenOn: false, brightness: -1 }),
  getPreferredOrientation: () => 2,
  setWindowSystemBarEnable: async names => changes.push(names.join(',')),
  setSpecificSystemBarEnabled: async (name, enabled) => changes.push(name + '=' + enabled),
  setPreferredOrientation: async value => changes.push(value),
  setWindowBrightness: async () => {}
};
const wakeChanges = [];
win.setWindowKeepScreenOn = async value => wakeChanges.push(value);
const wake = new PlayerWindow();
wake.keepAwake(true);
await wake.attach({ getHostContext: () => ({}) });
wake.keepAwake(true);
wake.keepAwake(false);
wake.keepAwake(true);
wake.dispose();
wake.keepAwake(true);
assert.deepEqual(wakeChanges, [true, false, true, false]);
const originalProps = win.getWindowProperties;
win.getWindowProperties = () => ({ ...originalProps(), isKeepScreenOn: true });
const alreadyOn = new PlayerWindow();
await alreadyOn.attach({ getHostContext: () => ({}) });
alreadyOn.keepAwake(true);
alreadyOn.dispose();
assert.equal(wakeChanges.at(-1), true);
win.getWindowProperties = originalProps;
console.log('PASS keep awake during playback, attach race, release and original window policy');
const player = new PlayerWindow();
await player.attach({ getHostContext: () => ({}) });
player.setFull(true);
player.dispose();
assert.deepEqual(changes, ['', 'navigationIndicator=false', 1, 'status,navigation', 2, 'navigationIndicator=true']);
changes.length = 0;
const rotated = new PlayerWindow();
rotated.setFull(true, true);
await rotated.attach({ getHostContext: () => ({}) });
rotated.rotate(false);
rotated.setFull(false);
rotated.rotate(true);
rotated.dispose();
assert.deepEqual(changes, ['', 'navigationIndicator=false', 4, 1, 'status,navigation', 2, 'navigationIndicator=true']);
console.log('Fullscreen rotation and restoration passed');

const edgeChanges = [];
let edgeEnabled = true;
win.isGestureBackEnabled = () => edgeEnabled;
win.setGestureBackEnabled = async value => { edgeEnabled = value; edgeChanges.push(value); };
const guarded = new PlayerWindow();
await guarded.attach({ getHostContext: () => ({}) });
guarded.guardDoubleTap();
guarded.guardDoubleTap();
assert.deepEqual(edgeChanges, [false]);
assert.equal(edgeTimers.size, 1);
edgeTimers.get(edgeId)();
assert.deepEqual(edgeChanges, [false, true]);
guarded.guardDoubleTap();
guarded.setFull(true);
guarded.guardDoubleTap();
assert.deepEqual(edgeChanges, [false, true, false, true]);
assert.equal(edgeTimers.size, 0);
guarded.setFull(false);
edgeEnabled = false;
guarded.guardDoubleTap();
guarded.restoreBack();
assert.equal(edgeEnabled, false);
edgeEnabled = true;
guarded.guardDoubleTap();
guarded.dispose();
guarded.guardDoubleTap();
assert.equal(edgeEnabled, true);
assert.equal(edgeTimers.size, 0);
console.log('Double tap guards only edge back and restores on timeout, fullscreen and disposal');

// Use the same HAR geometry as the app, including overlapping system and gesture areas.
const geometry = readFileSync(new URL('../../entry/oh_modules/harmony_ui/src/main/ets/layout/HuiWindowInsets.ets',
  import.meta.url), 'utf8').split('@ObservedV2')[0];
const area = (left, top, right, bottom) => ({
  leftRect: { width: left }, topRect: { height: top }, rightRect: { width: right }, bottomRect: { height: bottom }
});
const areas = [area(0, 80, 0, 40), area(30, 0, 0, 0), area(0, 0, 0, 50)];
const listeners = new Map();
let extended = true;
let status = 1;
let windowHeightPx = 2832;
const target = {
  getWindowStatus: () => status,
  getWindowProperties: () => ({ isLayoutFullScreen: extended, windowRect: {height: windowHeightPx} }),
  getWindowAvoidArea: type => areas[type],
  on: (name, callback) => listeners.set(name, callback),
  off: (name, callback) => { assert.equal(listeners.get(name), callback); listeners.delete(name); }
};
const windows = {
  WindowStatusType: { SPLIT_SCREEN: 5 },
  AvoidAreaType: { TYPE_SYSTEM: 0, TYPE_CUTOUT: 1, TYPE_NAVIGATION_INDICATOR: 2 },
  getLastWindow: async () => target
};
const runtime = (geometry + '\n' + read('ui/SafeArea')).replace(/^import .*$/gm, '').replace(/^export /gm, '');
const { SafeArea, huiClearance } = runInNewContext(stripTypeScriptTypes(runtime) +
  '\n({ SafeArea, huiClearance })', { window: windows });
const ui = { getHostContext: () => ({}), px2vp: value => value / 2 };
const binding = new SafeArea();
const snapshots = [];
const windowHeights = [];
const publish = (edges, full, height) => {
  snapshots.push({ ...edges, full });
  windowHeights.push(height);
};
const pending = binding.attach(ui, publish);
binding.detach();
await pending;
assert.equal(listeners.size, 0);
await binding.attach(ui, publish);
assert.deepEqual(snapshots.at(-1), { top: 40, bottom: 25, left: 15, right: 0, full: true });
assert.equal(windowHeights.at(-1), 1416, 'wallpaper covers the entire window including system bar areas');
const stale = listeners.get('avoidAreaChange');
await binding.attach(ui, publish);
stale();
assert.equal(snapshots.length, 2);
listeners.get('avoidAreaChange')();
assert.equal(windowHeights.at(-1), 1416, 'keyboard avoidance alone must not resize the wallpaper');
windowHeightPx = 1320;
areas[1] = area(0, 0, 100, 0);
listeners.get('windowSizeChange')();
assert.equal(snapshots.at(-1).right, 50);
const landscapeInsets = snapshots.at(-1);
assert.equal(windowHeights.at(-1), 660, 'split-screen updates the wallpaper with the window');
extended = false;
status = 5;
listeners.get('windowStatusChange')();
assert.deepEqual(snapshots.at(-1), { top: 40, bottom: 25, left: 0, right: 50, full: true });
areas[2] = area(0, 0, 0, 62);
binding.refresh();
assert.equal(snapshots.at(-1).bottom, 31, 'onPageShow re-reads navigation indicator height');
status = 3;
listeners.get('avoidAreaChange')();
assert.deepEqual(snapshots.at(-1), { top: 0, bottom: 0, left: 0, right: 0, full: false });
binding.detach();
assert.equal(listeners.size, 0);
const Layout = runInNewContext(stripTypeScriptTypes('class Layout {\n' +
  ['titleInset', 'rootGridInset', 'tabClearance', 'pageClearance', 'destinationInset', 'destinationPadding'].map(method).join('\n') + '\n}\nLayout'),
  { huiClearance, TITLE_HEIGHT: 56, $r: key => key, huiExtent: (_, key) => {
    if (key === 'app.float.hui_space_dense') return 10;
    assert.equal(key, 'app.float.hui_space_l');
    return 16;
  } });
const layout = Object.assign(new Layout(), { edges: snapshots[0], tabHeight: 48, getUIContext: () => ({}) });
assert.equal(layout.tabClearance(), 73);
assert.equal(layout.rootGridInset(), 106);
layout.tabHeight = 68;
assert.equal(layout.tabClearance(), 93);
layout.topHidden = layout.bottomHidden = true;
assert.equal(layout.tabClearance(), 93);
assert.equal(layout.titleInset(), 96);
assert.equal(layout.rootGridInset(), 106);
// A player reached from history also rotates the cached feed, series and dynamic tabs.
layout.playerSourceTop = layout.edges.top;
layout.playerId = 17;
layout.edges = { ...layout.edges, top: 0 };
assert.equal(layout.titleInset(), 96);
assert.equal(layout.rootGridInset(), 106);
assert.equal(layout.destinationInset('player'), 56);
layout.playerId = -1;
assert.equal(layout.titleInset(), 56);
layout.edges = snapshots[0];
for (const name of ['settings', 'library', 'search', 'season', 'accounts', 'inbox']) {
  assert.equal(layout.destinationInset(name, {}), 0);
}
for (const name of ['sms', 'player']) { assert.equal(layout.destinationInset(name, {}), 96); }
assert.equal(layout.destinationInset('wall', { timeline: { uid: '42' } }), 0);
assert.equal(layout.destinationInset('wall', { timeline: { uid: '' } }), 0);
// Scrolling viewports reach the screen edge. Only their content reserves the gesture inset.
assert.equal(layout.pageClearance(), 41);
for (const route of ['search', 'season', 'wall', 'accounts', 'library', 'settings', 'inbox', 'player']) {
  assert.equal(layout.destinationPadding(route, { inbox: { kind: 0, peer: '' } }).bottom, 0, route);
}
assert.equal(layout.destinationPadding('sms', {}).bottom, 25);
assert.equal(layout.destinationPadding('inbox', { inbox: { kind: -1 } }).bottom, 25);
assert.equal(layout.destinationPadding('inbox', { inbox: { kind: 1, peer: '42' } }).bottom, 25);
layout.fullscreen = true;
assert.deepEqual({ ...layout.destinationPadding('player', {}) }, {});
layout.fullscreen = false;
layout.edges = snapshots.at(-1);
assert.equal(layout.pageClearance(), 16);
assert.equal(layout.destinationPadding('sms', {}).bottom, 0);
const caption = read('player/WatchPage').match(/^  private captionPadding\(\): Padding \{[\s\S]*?^  \}/m)[0];
const Caption = runInNewContext(stripTypeScriptTypes('class Caption {\n' + caption + '\n}\nCaption'));
const overlay = Object.assign(new Caption(), { insets: landscapeInsets, heightVp: 400, look: { bottom: 4 },
  fullscreen: true, controls: true, controlsHeight: 104 });
assert.deepEqual({ ...overlay.captionPadding() }, { left: 0, right: 50, bottom: 104 });
overlay.controls = false;
assert.equal(overlay.captionPadding().bottom, 25);
overlay.fullscreen = false;
assert.deepEqual({ ...overlay.captionPadding() }, { bottom: 16 });
console.log('Window lifecycle, navigation clearance and fullscreen captions passed');

overlay.controls = true;
assert.equal(overlay.captionPadding().bottom, 104);
overlay.fullscreen = overlay.locked = true;
assert.equal(overlay.captionPadding().bottom, 25);
// Use the real list modifier with a small event source; no ArkUI or network required.
const { Pagination, PagedList } = runInNewContext(stripTypeScriptTypes(
  [read('ui/Pagination'), read('ui/PagedList')].join('\n').replace(/^import .*$/gm, '').replace(/^export /gm, '')
) + '\n({ Pagination, PagedList })', { ScrollState: { Scroll: 1 }, huiIsUserScroll: source => source === 0 });
// The child may see an @ObjectLink wrapper instead of the parent's Feed reference.
const CatalogHost = runInNewContext(stripTypeScriptTypes(
  'class Host {\n' + method('private next') + '\n}\nHost'
), { FeedTab: { Ranking: 2, Channel: 3 }, Load: { More: 2 } });
const catalogHost = Object.assign(new CatalogHost(), {
  tab: 0, paths: { size: () => 0 }, playerId: -1, discovery: { visible: false },
  searchPositions: { restoring: false }, route: () => 'search'
});
const calls = [];
for (const key of ['feed', 'results']) {
  catalogHost[key] = {
    size: 20, more: true, filters: { kind: 0 }, pagination: new Pagination(),
    load(mode) { calls.push([key, mode]); }
  };
}
const notify = runInNewContext(stripTypeScriptTypes(
  '(function () { ' + read('home/FeedCatalog').match(/this\.next\([^;]+;/)[0] + ' })'
));
for (const home of [true, false]) {
  const model = new Proxy(home ? catalogHost.feed : catalogHost.results, {});
  const grid = { model, home, columns: 2, next: catalogHost.next.bind(catalogHost) };
  model.pagination.range(12, 19);
  model.pagination.drag(10);
  catalogHost.restoring = true;
  notify.call(grid);
  catalogHost.restoring = false;
  notify.call(grid);
  notify.call(grid);
}
assert.deepEqual(calls, [['feed', 2], ['results', 2]]);
console.log('PASS catalog pagination routes wrapped feeds to home and search once per drag');
const pages = new Pagination();
let count = 20;
let requests = 0;
let reverse = false;
const events = {
  onScrollIndex(fn) { this.range = fn; return this; },
  onWillScroll(fn) { this.source = fn; return this; },
  onDidScroll(fn) { this.move = fn; return this; },
  onScrollStop(fn) { this.stop = fn; return this; }
};
function bindPages() {
  new PagedList(pages, () => {
    if (pages.take(count, 4, reverse)) requests++;
  }, reverse).applyNormalAttribute(events);
  events.source(0, 1, 0);
}
bindPages();
events.range(0, 6);
events.move(8, 1);
events.range(8, 14);
assert.equal(requests, 0);
events.range(9, 15);
events.move(8, 1);
events.range(12, 19);
assert.equal(requests, 1);
events.stop();
pages.reset();
requests = 0;
for (count of [2, 3, 4, 4]) events.range(0, count - 1);
assert.equal(requests, 2);
events.move(15, 2); // spring or momentum
events.move(-8, 1);
assert.equal(requests, 2);
events.move(10, 1);
assert.equal(requests, 3);
pages.reset();
reverse = true;
requests = 0;
bindPages();
events.range(0, 3);
events.source(-9, 1, 6); // Programmatic chat placement must not load earlier messages.
events.move(-9, 1);
assert.equal(requests, 0);
events.source(9, 1, 0);
events.move(9, 1);
assert.equal(requests, 0);
events.move(-9, 1);
events.range(0, 1);
assert.equal(requests, 1);
events.stop();
events.range(0, 3);
assert.equal(requests, 1);
console.log('PASS pagination threshold, fill budget, drag direction and reverse scrolling');

{
  const Positions = runInNewContext(stripTypeScriptTypes(read('ui/ListPositions')
    .replace(/^import .*$/gm, '').replace(/^export /gm, '')) + '\nListPositions', {
    FrameCallback: class {}, ScrollAlign: { START: 'start' }, Edge: { Top: 'top' }, LengthMetrics: { vp: n => n }
  });
  const positions = new Positions();
  const frames = [];
  const effects = [];
  const ui = { postFrameCallback: frame => frames.push(frame) };
  const scroller = {
    getItemRect: index => ({ height: 90, y: -index }),
    scrollEdge: edge => effects.push(edge),
    scrollToIndex: (index, animated, align, offset) => effects.push([index, animated, align, offset.extraOffset])
  };
  const first = new Pagination();
  const second = new Pagination();
  first.range(12, 19);
  positions.save(scroller, first);
  positions.restore(ui, scroller, second);
  positions.save(scroller, second);
  positions.restore(ui, scroller, first, 24);
  frames.shift().onFrame();
  assert.equal(positions.restoring, true);
  frames.shift().onFrame();
  assert.deepEqual(effects, [[12, false, 'start', 36]]);
  positions.restore(ui, scroller, first);
  positions.reset(first);
  frames.shift().onFrame();
  positions.restore(ui, scroller, first);
  frames.shift().onFrame();
  assert.deepEqual(effects, [[12, false, 'start', 36], 'top']);
  assert.equal(positions.restoring, false);
  positions.save(scroller, first, 96);
  positions.restore(ui, scroller, first, 48);
  frames.shift().onFrame();
  assert.deepEqual(effects.at(-1), [12, false, 'start', 108]);
  console.log('PASS list anchor, inset, rapid switches, cancelled restore and refresh reset');
}

const responsive = runInNewContext(stripTypeScriptTypes(read('ui/Responsive').replace(/^export /gm, '')) +
  '\n({ posterCount, tileCount, detailWidth, separateSeek })');
assert.equal(responsive.posterCount(307, 10, 1), 2);
assert.equal(responsive.posterCount(308, 10, 1), 3);
assert.equal(responsive.posterCount(308, 10, 1.75), 1);
assert.equal(responsive.tileCount(0, 64, 8), 1);
assert.equal(responsive.detailWidth(691, 600, 1), 0);
assert.equal(responsive.detailWidth(692, 347, 1), 320);
assert.equal(responsive.detailWidth(900, 346, 1), 0);
assert.equal(responsive.detailWidth(707, 600, 1.75), 0);
for (let w = 240; w <= 2400; w++) {
  const pane = responsive.detailWidth(w, 800, 1);
  if (pane) assert.ok(pane >= 320 && pane <= 720 && w - pane - 12 >= 360);
}
assert.equal(responsive.separateSeek(360, 2, 80), false);
assert.equal(responsive.separateSeek(280, 2, 100), true);
assert.equal(responsive.separateSeek(360, 4, 80), true);
console.log('PASS poster, split pane and seek bar boundaries');
