import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';

const read = file => readFileSync(new URL('../../entry/src/main/ets/personal/' + file + '.ets', import.meta.url), 'utf8')
  .replace(/^import .*$/gm, '').replace(/^export /gm, '');
const values = new Map();
const prefs = {
  getAllSync: () => Object.fromEntries(values),
  getSync: (key, fallback) => values.get(key) ?? fallback,
  putSync: (key, value) => values.set(key, value),
  deleteSync: key => values.delete(key),
  flush: async () => {}
};
let result;
let failStats = false;
const paths = [];
const capability = readFileSync(new URL('../../entry/oh_modules/harmony_ui/src/main/ets/material/HuiMaterialCapability.ets',
  import.meta.url), 'utf8').replace(/^import .*$/gm, '').replace(/^export /gm, '');
const HuiMaterialCapability = runInNewContext(stripTypeScriptTypes(capability) + '\nHuiMaterialCapability');
const app = runInNewContext(stripTypeScriptTypes(['../data/LibraryEntry', '../data/WatchLater', 'Library', '../data/PreferenceStore', '../data/WatchHistory',
  '../data/UserPreferences', '../data/Recent'].map(read).join('\n')) +
  '\n({Recent, library, merge, HISTORY, FAVORITES, FOLLOWING, PROFILE})', {
  HuiMaterialCapability,
  preferences: { getPreferencesSync: () => prefs },
  call: async path => {
    paths.push(path);
    if (failStats && path === 'web-interface/nav/stat') throw new Error('offline');
    return result;
  }
});
const db = new app.Recent();
db.init({});
assert.equal(db.autoHide(true), true);
assert.equal(db.autoHide(false), true);
await db.saveAutoHide(true, false);
db.clear('guest');
const reopened = new app.Recent();
reopened.init({});
assert.equal(reopened.autoHide(true), false);
assert.equal(reopened.autoHide(false), true);
await reopened.saveAutoHide(false, false);
await reopened.saveAutoHide(true, true);
assert.equal(db.autoHide(false), false);
assert.equal(db.autoHide(true), true);
for (let i = 0; i < 33; i++) {
  db.save('a', { bvid: 'BV' + i, title: 'local' }, 50, i);
}
assert.equal(db.read('a').length, 30);
db.save('a', { bvid: 'BV32', title: 'other part' }, 51, 42);
assert.equal(db.read('a')[0].cid, 51);
assert.equal(db.read('a').length, 30);
assert.equal(db.read('b').length, 0);
assert.equal(db.read('').length, 0);
await app.library('', app.HISTORY, '', '');
assert.equal(paths.length, 0);
result = { list: [{ title: 'old', view_at: 300, history: { bvid: 'BV32', cid: 50 }, progress: 10 }],
  cursor: { max: 32, business: 'archive', view_at: 300 } };
const page = await app.library('a', app.HISTORY, '', '');
assert.equal(app.merge(db.read('a'), page.rows)[0].progress, 42);
assert.equal((await app.library('a', app.HISTORY, '', page.next)).next, '');
assert.match(paths.at(-1), /max=32&view_at=300&business=archive/);
result = { medias: [{ bv_id: 'BV123', type: 2, title: 'saved' }], has_more: true };
const saved = await app.library('a', app.FAVORITES, '11', '');
assert.equal(saved.rows[0].id, 'BV123');
assert.equal(saved.next, '2');
result = { list: [{ mid: 123, uname: 'A' }], total: 21 };
assert.equal((await app.library('a', app.FOLLOWING, '', '')).next, '2');
result = { mid: 12 };
await assert.rejects(app.library('a', app.PROFILE, '', ''), /登录/);
result = { mid: 12, level_info: { current_level: 5 }, vipStatus: 1, money: 7.5, following: 0, follower: 30, dynamic_count: 16 };
const overview = async () => Object.fromEntries((await app.library('12', app.PROFILE, '', '')).rows.map(row => [row.id, row.note]));
const base = { level: 'LV5', vip: '大会员', coins: '7.5' };
assert.deepEqual(await overview(), { ...base, following: '0', followers: '30', posts: '16' });
failStats = true;
assert.deepEqual(await overview(), { ...base, following: '—', followers: '—', posts: '—' });
failStats = false;
db.clear('a');
assert.equal(db.read('a').length, 0);
console.log('PASS recent limit, account isolation, merge, guest, pagination, favorite IDs and profile mismatch');

const season = { seasonId: 42, title: '番剧', parts: [
  { cid: 1, epId: 11, part: '第一集' }, { cid: 2, epId: 12, part: '第二集' }
] };
db.save('', season, 1, 60);
db.save('', season, 1, -1);
db.save('', season, 2, 93);
assert.equal(db.episodes('', 42).length, 2);
assert.equal(db.episodes('', 42)[0].id, 'ep12');
assert.equal(db.episodes('', 42)[1].progress, -1);
assert.equal(db.episodes('b', 42).length, 0);
db.setSetting('b', 'episodeList', true);
assert.equal(db.setting('b', 'episodeList', false), true);
assert.equal(db.setting('', 'episodeList', false), false);
db.setSetting('b', 'skip', true);
assert.equal(db.setting('', 'skip', false), false);
assert.equal(db.setting('b', 'skip', false), true);
db.saveMarkers('b', new Map([[42, 11]]));
assert.equal(db.markers('b').get(42), 11);
assert.equal(db.markers('a').size, 0);
db.clear('b');
assert.equal(db.setting('b', 'skip', false), false);
assert.equal(db.setting('b', 'episodeList', false), false);
assert.equal(db.markers('b').size, 0);
console.log('PASS episode history, settings, update markers and account removal');

db.saveDanmaku('a', 'style-a');
db.saveDanmaku('', 'guest-style');
assert.equal(db.danmaku('a'), 'style-a');
assert.equal(db.danmaku('b'), '');
db.clear('a');
assert.equal(db.danmaku('a'), '');
assert.equal(db.danmaku(''), 'guest-style');
console.log('PASS danmaku preference isolation and removal');

assert.equal(db.playbackMode('b', true), 1);
assert.equal(db.playbackMode('b', false), 0);
db.setSetting('b', 'auto', false);
assert.equal(db.playbackMode('b', true), 0);
db.saveMode('b', true, 3);
db.saveMode('b', false, 2);
assert.equal(db.playbackMode('b', false), 2);
assert.equal(db.playbackMode('b', true), 3);
assert.equal(db.playbackMode('', false), 0);
db.clear('b');
assert.equal(db.playbackMode('b', true), 1);
assert.equal(db.playbackMode('b', false), 0);
console.log('PASS playback mode migration, isolation and removal');

db.saveCaptionStyle('a', 'yellow');
assert.equal(db.captionStyle('a'), 'yellow');
assert.equal(db.captionStyle(''), '');
db.clear('a');
assert.equal(db.captionStyle('a'), '');
console.log('PASS caption preference isolation and removal');

db.save('user', { bvid: 'BV1', title: 'keep' }, 11, 12);
db.save('user', { bvid: 'BV2', title: 'remove' }, 12, 9);
db.saveTerms('user', ['Rust']);
db.saveMode('user', false, 2);
await db.removeHistory('user', 'BV2');
assert.equal(db.read('user')[0].id, 'BV1');
await db.removeHistory('user');
assert.equal(db.read('user').length, 0);
assert.equal(db.playbackMode('user', false), 2);
assert.equal(db.terms('user')[0], 'Rust');
assert.equal(db.episodes('', 42).length, 2);
const writes = [];
const mgr = runInNewContext(stripTypeScriptTypes(read('Library') + '\n' + read('Management')) +
  '\n({removeVideo, clearList, moveVideo, assign, memberships, nameFolder, nameGroup, deleteContainer, LATER})', {
  call: async (path, fields) => { writes.push([path, fields]); return result; },
  saveFolders: async (aid, add, remove) => writes.push([aid, add.join(','), remove.join(',')])
});
result = { list: [{ history: { bvid: 'BV1', business: 'archive', oid: 7 }, title: 'old', view_at: 1 }] };
const cloud = await app.library('user', app.HISTORY, '', '');
const merged = app.merge([{ id: 'BV1', viewed: 2, title: 'new' }], cloud.rows);
assert.equal(merged[0].title, 'new');
await mgr.removeVideo(app.HISTORY, merged[0], '', '');
assert.equal(writes.length, 0);
await mgr.removeVideo(app.HISTORY, merged[0], '', 'user');
assert.equal(writes.pop()[1].kid, 'archive_7');
await mgr.clearList(mgr.LATER, true);
assert.equal(writes.pop()[1].viewed, 'true');
await mgr.moveVideo({ aid: 7 }, '11', 22);
assert.deepEqual(writes.pop(), [7, '22', '11']);
await assert.rejects(mgr.moveVideo({ aid: 7 }, '11', 11));
result = { attr: 3, intro: 'old', cover: 'pic' };
await mgr.nameFolder({ id: '22', editable: true }, ' New ', false, () => true);
const edit = writes.pop()[1];
assert.equal(edit.title, 'New');
assert.equal(edit.privacy, '1');
assert.equal(edit.intro, 'old');
await mgr.nameFolder({ id: '22', editable: true }, 'New', false, () => false);
assert.equal(writes.pop()[0], 'v3/fav/folder/info?media_id=22');
await assert.rejects(mgr.deleteContainer(false, 0));
result = { '-10': 'special', 5: 'A', 9: 'B' };
assert.equal((await mgr.memberships('88')).join(','), '5,9');
await mgr.assign('88', []);
assert.equal(writes.pop()[1].tagids, '0');
await mgr.assign('88', [5, 9]);
assert.equal(writes.pop()[1].tagids, '5,9');
result = [{ mid: 88, uname: 'B' }];
assert.equal((await app.library('user', app.FOLLOWING, '', '', 5)).rows[0].id, '88');
assert.match(paths.at(-1), /relation\/tag\?tagid=5/);
console.log('PASS selective history removal, scoped clears, private folders, moves, group filtering and membership');

db.saveOption('A', 'quality', 32);
db.saveOption('A', 'rate', 1.5);
db.setSetting('A', 'watchLog', false);
db.setSetting('A', 'startPlay', false);
db.setSetting('A', 'showSub', true);
db.setSetting('A', 'showDm', false);
db.setSetting('A', 'resume', false);
db.save('A', { bvid: 'BVX', title: 'private' }, 1, 12);
assert.equal(db.read('A').length, 0);
const restored = new app.Recent();
restored.init({});
assert.equal(restored.option('A', 'rate', [1, 1.5], 1), 1.5);
assert.equal(restored.option('A', 'quality', [0, 32], 0), 32);
assert.equal(restored.option('A', 'quality', [0, 16], 0), 0);
assert.equal(restored.option('', 'rate', [1, 1.5], 1), 1);
assert.equal(restored.setting('B', 'watchLog', true), true);
for (const key of ['resume', 'startPlay', 'showDm']) assert.equal(restored.setting('A', key, true), false);
restored.clear('A');
assert.equal(restored.option('A', 'rate', [1, 1.5], 1), 1);
assert.equal(restored.setting('A', 'showSub', false), false);
assert.equal(restored.setting('A', 'watchLog', true), true);
console.log('PASS playback defaults, account isolation, history privacy and removal');

// Appearance is shared by guests and signed-in users, independent of playback history.
assert.equal(db.blueTheme(), false);
values.set('appearance.theme', 'invalid');
assert.equal(db.blueTheme(), false);
assert.equal(db.materialLevel(), 'adaptive');
values.set('appearance.materialLevel', 'invalid');
assert.equal(db.materialLevel(), 'adaptive');
for (const level of HuiMaterialCapability.levels) {
  await db.saveMaterialLevel(level);
  assert.equal(db.materialLevel(), level);
}
await db.saveTheme(true);
assert.equal(db.materialEnabled(), true);
await db.saveMaterialEnabled(false);
assert.equal(db.materialLevel(), 'smooth');
const afterRestart = new app.Recent();
afterRestart.init({});
assert.equal(afterRestart.blueTheme(), true);
for (const uid of ['', 'a', 'b']) {
  afterRestart.clear(uid);
  assert.equal(afterRestart.materialLevel(), 'smooth');
  assert.equal(afterRestart.materialEnabled(), false);
  assert.equal(afterRestart.blueTheme(), true);
}
await afterRestart.saveTheme(false);
assert.equal(db.blueTheme(), false);
await assert.rejects(new app.Recent().saveTheme(true), /外观设置不可用/);
const flush = prefs.flush;
prefs.flush = async () => { throw new Error('write failed'); };
await assert.rejects(db.saveMaterialEnabled(true), /write failed/);
assert.equal(db.materialEnabled(), false);
await assert.rejects(db.saveMaterialLevel('gentle'), /write failed/);
assert.equal(db.materialLevel(), 'smooth');
await assert.rejects(db.saveTheme(true), /write failed/);
prefs.flush = flush;
await db.saveMaterialEnabled(true);
assert.equal(db.materialEnabled(), true);
assert.equal(db.materialLevel(), 'smooth');
console.log('PASS global theme defaults, restart, invalid value, account cleanup and write failure');

// Exercise the real header menu definitions without rendering ArkUI or performing account writes.
const menuSource = readFileSync(new URL('../../entry/oh_modules/harmony_ui/src/main/ets/overlays/MenuSpec.ets',
  import.meta.url), 'utf8').replace(/^import .*$/gm, '').replace(/^export /gm, '');
const { LibraryControls, compactLibrary, LATER, libraryLabels, writableLibrary, matches, folderDirectory } = runInNewContext(stripTypeScriptTypes(
  [menuSource, read('Library'), read('LibraryControls').replace(/^@Observed$/gm, '')].join('\n')) +
  '\n({LibraryControls, compactLibrary, LATER, libraryLabels, writableLibrary, matches, folderDirectory})');
for (const section of [app.HISTORY, LATER, app.FAVORITES, app.FOLLOWING]) assert.ok(compactLibrary(section));
assert.equal(compactLibrary(app.PROFILE), false);
assert.equal(compactLibrary(''), false);
const controls = new LibraryControls();
const menu = (section, signedIn = true) => controls.actions(section, signedIn).sections[0];
assert.equal(menu(app.HISTORY, false).items.length, 1);
assert.match(menu(app.HISTORY, false).header, /游客/);
assert.match(menu(app.HISTORY).header, /云端/);
assert.deepEqual(Array.from(menu(app.HISTORY).items, v => v.id), ['pause', 'local', 'cloud']);
assert.equal(menu(app.HISTORY).items[0].enabled, false);
controls.pauseError = true;
assert.equal(menu(app.HISTORY).items[0].label, '重试读取平台历史状态');
controls.pauseError = false;
controls.paused = false;
assert.equal(menu(app.HISTORY).items[0].label, '暂停平台历史');
controls.paused = true;
assert.equal(menu(app.HISTORY).items[0].label, '恢复平台历史');
assert.deepEqual(Array.from(menu(LATER).items, v => v.id), ['bulk', 'viewed', 'all']);
assert.ok(menu(LATER).items.slice(1).every(v => v.danger));
assert.deepEqual(Array.from(libraryLabels(LATER, '', true)), ['全部', '未看完', '已看完']);
assert.deepEqual(Array.from(libraryLabels(app.FAVORITES, '', true)), ['自建', '订阅', '跨夹', '专栏', '话题']);
assert.equal(libraryLabels(app.HISTORY, '', false).length, 0);
for (const folder of ['season:3', 'sub:4', '32']) {
  assert.equal(libraryLabels(app.FAVORITES, folder, true).length, 0);
  const actions = controls.actions(app.FAVORITES, true, folder).sections.flatMap(section => section.items);
  assert.deepEqual(Array.from(actions, v => v.id), folder === '32' ? ['bulk', 'clean', 'create'] : []);
}
assert.equal(menu(app.FAVORITES).items[0].label, '新建收藏夹');
const calls = [];
controls.clear = local => calls.push(local);
const historyMenu = menu(app.HISTORY);
historyMenu.items[2].action();
controls.detach();
historyMenu.items[1].action();
assert.deepEqual(calls, [false]);
controls.groups = [{ tagid: -20, name: '全部关注' }, { tagid: 2, name: '技术' }];
assert.equal(menu(app.FOLLOWING).items.length, 1);
controls.group = 2;
assert.equal(controls.groupLabel(), '技术');
assert.equal(controls.groupOptions().firstSelectedId(), 'group:2');
assert.equal(menu(app.FOLLOWING).items[1].id, 'edit');

// Run the page refresh lifecycle against delayed and failed reads.
const personal = read('PersonalPage');
const methods = ['visibleRows', 'localFavorites', 'selectableRows', 'selectAll', 'selectRow', 'writable',
  'setBulk', 'backFromSelection', 'playAll', 'processRows', 'clear', 'apply', 'switchScope', 'aboutToAppear', 'refreshList', 'load', 'valid', 'pickGroup', 'deleteCurrent', 'clearanceChanged', 'contentResized'].map(name => {
  const start = personal.search(new RegExp('^  (?:private )?(?:async )?' + name + '\\(', 'm'));
  assert.notEqual(start, -1);
  return personal.slice(start, personal.indexOf('\n  }', start) + 4);
});
let finish;
const groupsRequested = [];
let directories = 0;
const { Page, LibraryList } = runInNewContext(stripTypeScriptTypes(
  read('../ui/Pagination') + '\n' + read('LibraryListModel').replace(/^@Observed$/gm, '') +
  '\nclass Page { model = new LibraryListModel();\n' + methods.join('\n') + '\n}\n({Page, LibraryList})'), {
  ...app, LATER, matches, folderDirectory, writableLibrary, organize: (...args) => organizeMock(...args), deleteContainer: async () => {}, Edge: { Top: 0, Bottom: 1 }, followingRevision: () => 1,
  listGroups: async () => { directories++; return controls.groups.slice(1); },
  library: async (_uid, _section, _folder, _cursor, group) => {
    groupsRequested.push(group);
    return new Promise((resolve, reject) => { finish = { resolve, reject }; });
  },
  Toast: { showIn: () => {} }
});
const historyControls = new LibraryControls();
const historyLoads = [];
const historyPage = Object.assign(new Page(), { section: app.HISTORY, controls: historyControls,
  readPause: () => {}, page: { scroller: { scrollEdge: edge => assert.equal(edge, 0) } },
  load: () => historyLoads.push([historyControls.scope, historyControls.query, historyPage.listing?.next]) });
historyPage.aboutToAppear();
historyControls.busy = true;
historyControls.query = '流浪地球';
historyControls.draft = ' 流浪地球2 ';
historyControls.filterList('视频');
assert.deepEqual(historyLoads.at(-1), ['视频', '流浪地球2', '']);
historyPage.listing.next = '2';
historyControls.draft = '';
historyControls.filterList('直播');
assert.deepEqual(historyLoads.at(-1), ['直播', '', '']);
historyControls.detach();
historyControls.filterList('专栏');
assert.equal(historyLoads.length, 3);
// Swapping panes adds the gesture inset while a destination covers the personal tab.
const jumps = [];
let offset = 186;
let limit = offset;
const mine = Object.assign(new Page(), { section: '', page: { scroller: {
  currentOffset: () => ({ yOffset: offset }),
  isAtEnd: () => offset === limit,
  scrollEdge: edge => jumps.push([edge, limit])
} } });
mine.clearanceChanged();
assert.equal(jumps.length, 0);
limit += 34;
mine.contentResized();
mine.contentResized();
assert.deepEqual(jumps, [[1, 220]]);
for (const [section, position, end] of [['', 0, 0], ['', 80, 220], [app.HISTORY, 220, 220]]) {
  mine.section = section;
  offset = position;
  limit = end;
  mine.clearanceChanged();
  mine.contentResized();
}
assert.equal(jumps.length, 1);
console.log('PASS split inset keeps the personal tab at the bottom without moving short or partially scrolled pages');

const view = Object.assign(new Page(), { controls, accounts: { current: 'u' }, section: app.FOLLOWING,
  listing: Object.assign(new LibraryList(), { rows: [{ id: 'old' }], next: '2' }),
  positions: { reset() {}, save() {}, restore() {} },
  page: { scroller: { scrollEdge() {} } }, getUIContext: () => ({}) });
const pendingRefresh = view.refreshList();
await view.refreshList();
await view.load(true);
assert.deepEqual(groupsRequested, [2]);
finish.reject(new Error('offline'));
await pendingRefresh;
assert.equal(view.listing.rows[0].id, 'old');
assert.equal(view.listing.next, '2');
assert.equal(view.listing.retryMore, false);
assert.equal(view.refreshing, false);
assert.equal(controls.busy, false);
const retryRefresh = view.refreshList();
await new Promise(resolve => setImmediate(resolve));
finish.resolve({ rows: [{ id: 'new' }], next: '3' });
await retryRefresh;
assert.equal(view.listing.rows[0].id, 'new');
assert.equal(controls.group, 2);
assert.equal(view.listing.error, '');
console.log('PASS compact library headers, scoped menus, refresh isolation and retry');

view.pickGroup(-20);
const firstGroup = finish;
view.pickGroup(2);
assert.equal(view.listing.next, '3');
const moreGroup = view.load(true);
const moreResult = finish;
view.pickGroup(-20);
assert.equal(controls.busy, true);
moreResult.resolve({ rows: [{ id: 'extra' }], next: '4' });
await moreGroup;
assert.equal(controls.busy, true);
firstGroup.resolve({ rows: [], next: '' });
await new Promise(resolve => setImmediate(resolve));
view.pickGroup(2);
assert.equal(view.listing.next, '4');
assert.equal(view.listing.rows.length, 2);
view.pickGroup(-20);
assert.equal(view.listing.rows.length, 0);
assert.equal(controls.busy, false);
assert.equal(directories, 2);
assert.deepEqual(groupsRequested, [2, 2, -20, 2]);
view.pickGroup(2);
const late = view.load(true);
const lateResult = finish;
view.pickGroup(-20);
const refreshed = view.refreshList();
await new Promise(resolve => setImmediate(resolve));
finish.resolve({ rows: [{ id: 'updated' }], next: '' });
await refreshed;
lateResult.resolve({ rows: [{ id: 'stale' }], next: '5' });
await late;
view.pickGroup(2);
assert.equal(directories, 3);
assert.equal(view.listing.rows.length, 0);
assert.equal(controls.busy, true);
view.accounts.current = 'different';
finish.resolve({ rows: [{ id: 'old-account' }], next: '' });
await new Promise(resolve => setImmediate(resolve));
assert.equal(view.listing.rows.length, 0);
console.log('PASS following groups, pending pagination, directory reuse, empty results and invalidation');

view.accounts.current = 'u';
view.listing.rows = [{ id: 'removed-group' }];
let deletion;
view.confirm = (_title, _body, run) => { deletion = run(); };
view.deleteCurrent();
await deletion;
assert.equal(controls.group, -20);
assert.equal(controls.groups.some(group => group.tagid === 2), false);
assert.equal(view.listing.rows.length, 0);
const failedRead = view.load();
await new Promise(resolve => setImmediate(resolve));
finish.reject(new Error('offline'));
await failedRead;
assert.equal(view.listing.rows.length, 0);
assert.equal(view.listing.error, 'offline');

db.saveSegmentModes('reader',[1,2,3]);
db.setSetting('reader','segments',true);
db.saveOption('reader','segments.minimum',5);
assert.deepEqual([...db.segmentModes('reader',[0,0,0])],[1,2,3]);
assert.deepEqual([...db.segmentModes('',[0,0,0])],[0,0,0]);
db.clear('reader');
assert.equal(db.setting('reader','segments',false),false);
assert.equal(db.option('reader','segments.minimum',[0,5],0),0);
assert.deepEqual([...db.segmentModes('reader',[0,0,0])],[0,0,0]);

const operations = [];
const replies = [];
const extra = runInNewContext(stripTypeScriptTypes(['../data/LibraryEntry', 'Library', 'Management'].map(read).join('\n')) +
  '\n({library, clearList, organize, moveUp, historyPaused, setHistoryPaused, matches, EntryItem, clearCloudHistory, cleanInvalid})', {
  folders: async () => [{ id: 15 }],
  call: async (path, fields) => {
    operations.push({ path, fields });
    const reply = replies.shift();
    if (reply instanceof Error) throw reply;
    return reply;
  }
});
replies.push({ list: [{ title: '直播', kid: 55, history: { business: 'live', oid: 99 } }] });
const live = await extra.library('7', app.HISTORY, '', '', -20, '直播');
assert.equal(live.rows[0].link, 'https://live.bilibili.com/99');
assert.equal(live.rows[0].cloudKey, 'live_55');
assert.match(operations.at(-1).path, /type=live/);
replies.push({ list: null, has_more: false });
const emptyHistory = await extra.library('7', app.HISTORY, '', '', -20, '直播', 'GPT');
assert.equal(emptyHistory.rows.length, 0);
assert.equal(emptyHistory.next, '');
for (const malformed of [{ has_more: false }, { list: null, has_more: true }]) {
  replies.push(malformed);
  await assert.rejects(extra.library('7', app.HISTORY, '', '', -20, '直播', 'GPT'), /历史列表读取未完成/);
}
replies.push({ list: null, has_more: false });
await assert.rejects(extra.library('7', app.HISTORY, '', '', -20, '直播', '', true), /历史列表读取未完成/);
replies.push({ list: [{ title: '专栏', kid: 8, history: { business: 'article', oid: 8 } }], has_more: true });
assert.equal((await extra.library('7', app.HISTORY, '', '2', -20, '专栏', 'a & b')).next, '3');
assert.match(operations.at(-1).path, /business=article&pn=2&keyword=a%20%26%20b/);
replies.push({ list: [{ id: 10, type: 21, title: '合集' }, { media_id: 15, type: 11, title: '订阅夹' }] });
const subscription = await extra.library('7', app.FAVORITES, '', '', -20, '订阅');
assert.equal(subscription.rows.map(v => v.id).join(), 'season:10,sub:15');
replies.push({ medias: [{ id: 70, type: 12, title: '音频' }] });
const cross = await extra.library('7', app.FAVORITES, '', '2', -20, '跨夹', '音频');
assert.match(operations.at(-1).path, /media_id=15&type=1&keyword=.*pn=2/);
assert.equal(cross.rows[0].link, 'https://www.bilibili.com/audio/au70');
assert.equal(extra.matches(cross.rows[0], '音'), true);
const items = [1, 2, 3].map(id => new extra.EntryItem('BV' + id, 'title', '', '', id));
const valid = () => true;
replies.push({}, new Error('error'), {});
const failed = await extra.organize(app.FAVORITES, items, '1', 2, false, '7', valid);
assert.equal(failed.map(v => v.id).join(), 'BV2');
const beforeRetry = operations.length;
assert.equal((await extra.organize(app.FAVORITES, failed, '1', 2, false, '7', valid)).length, 0);
assert.equal(operations.length, beforeRetry + 1);
assert.equal(operations.at(-1).fields.resources, '2:2');
assert.equal(operations.at(-1).fields.del_media_ids, '1');
await assert.rejects(extra.organize(app.FAVORITES, items, 'sub:10', 2, false, '7', valid));
await assert.rejects(extra.organize(app.FAVORITES, items, '2', 2, false, '7', valid));
await assert.rejects(extra.organize(app.FAVORITES, items, '1', 2, false, '7', () => false));
await assert.rejects(extra.moveUp(items, items[1], ''), /默认夹/);
assert.equal((await extra.moveUp(items, items[2], '5')).map(v => v.id).join(), 'BV1,BV3,BV2');
assert.equal(operations.at(-1).fields.sort, '1:2:3:2');
replies.push({}, true);
await extra.setHistoryPaused(true, valid);
assert.equal(operations.at(-2).fields.switch, 'true');
assert.match(operations.at(-1).path, /history\/shadow\?/);
replies.push({}, true);
await assert.rejects(extra.setHistoryPaused(false, valid), /未确认/);
replies.push(new Error('offline'));
await assert.rejects(extra.historyPaused(), /offline/);
const cancelled = operations.length;
await extra.setHistoryPaused(false, () => false);
assert.equal(operations.length, cancelled);
let active = true;
await extra.setHistoryPaused(false, () => {
  const before = active;
  active = false;
  return before;
});
assert.equal(operations.length, cancelled + 1);
console.log('PASS subscriptions, cross-folder paging, category links, sorting, failed-only retry and cloud history readback');
const scopedStart = operations.length;
replies.push({ list: [{ title: 'live', kid: 42, history: { oid: 55, business: 'live' } }],
  cursor: { max: 42, view_at: 30, business: 'live' } },
  { list: [{ title: 'old', kid: 41, history: { oid: 54, business: 'live' } }] }, {}, { list: [] });
await extra.clearCloudHistory('7', '直播', valid);
assert.equal(operations.at(-2).fields.kid, 'live_42,live_41');
assert.match(operations.at(-1).path, /cursor\?type=live/);
assert.equal(operations.slice(scopedStart).some(v => v.path.includes('/clear')), false);
replies.push({ list: [{ title: 'wrong', kid: 1, history: { business: 'article', oid: 5 } }] });
await assert.rejects(extra.clearCloudHistory('7', '直播', valid), /分类不一致/);
assert.match(operations.at(-1).path, /cursor\?type=live/);
await assert.rejects(extra.cleanInvalid('sub:3'));
await extra.cleanInvalid('15');
assert.equal(operations.at(-1).fields.media_id, '15');
assert.equal(operations.at(-1).path, 'v3/fav/resource/clean');
console.log('PASS scoped cloud clear, mismatched-category rejection, readback and invalid-resource cleanup');

const badStart = operations.length;
const repeated = { list: [{ kid: 42, history: { oid: 55, business: 'live' } }],
  cursor: { max: 42, view_at: 30, business: 'live' } };
replies.push(repeated, repeated);
await assert.rejects(extra.clearCloudHistory('7', '直播', valid), /分页读取未完成/);
replies.push({ list: repeated.list, has_more: true });
await assert.rejects(extra.clearCloudHistory('7', '直播', valid), /分页读取未完成/);
replies.push({ list: [{}] });
await assert.rejects(extra.clearCloudHistory('7', '直播', valid), /分页读取未完成/);
assert.ok(operations.slice(badStart).every(v => v.path.includes('/cursor?')));
replies.push({ list: [] }, {});
await assert.rejects(extra.clearCloudHistory('7', '直播', valid), /列表读取未完成/);
console.log('PASS history rejects incomplete pages, repeated cursors and missing readback');


// Exercise the same callbacks used by the title, list and fixed action bar.
const batch = new LibraryControls();
const rows = Array.from({ length: 40 }, (_, i) => new extra.EntryItem('BV' + i, '测试' + i, '', '', i + 1));
const mockPage = Object.assign(new Page(), { section: LATER, controls: batch, accounts: { current: '7' },
  folder: '', readPause() {}, load() {}, page: { scroller: { scrollEdge() {} } },
  getUIContext: () => ({}), positions: { save() {}, restore() {} }, selectionChanged() {},
  listing: Object.assign(new LibraryList(), { rows: rows.slice(0, 20) }) });
mockPage.aboutToAppear();
batch.draft = '测试';
batch.filterList('未看完');
batch.setBulk(true);
batch.selectAll();
assert.equal(batch.chosen.length, 20);
assert.equal(batch.allSelected(), true);
mockPage.listing.rows.push(...rows.slice(20), { title: '测试', aid: 0, progress: 0 },
  { title: '测试', aid: 44, unavailable: true, progress: 0 }, { title: '测试', aid: 45, progress: -1 });
mockPage.model.load = async () => {};
await Page.prototype.load.call(mockPage, true);
assert.equal(batch.chosen.length, 20);
assert.equal(batch.allSelected(), false);
batch.selectAll();
assert.equal(batch.chosen.length, 40);
batch.selectAll();
assert.equal(batch.chosen.length, 0);
mockPage.selectRow(rows[0]);
mockPage.editing = true;
assert.equal(batch.back(), true);
assert.equal(batch.chosen.length, 1);
assert.equal(batch.back(), true);
assert.equal(batch.back(), false);
assert.equal(batch.chosen.length, 0);
assert.equal(batch.query, '测试');
assert.equal(batch.scope, '未看完');
let playlist = [];
mockPage.play = (_, __, order) => { playlist = Array.from(order); };
batch.draft = '测试39';
batch.filterList('未看完');
batch.playAll();
assert.deepEqual(playlist, ['BV39']);
batch.filterList('已看完');
playlist = [];
batch.playAll();
assert.deepEqual(playlist, []);
batch.draft = '';
batch.filterList('');
batch.setBulk(true);
assert.equal(batch.back(), true);
assert.equal(batch.chosen.length, 0);
mockPage.section = app.FAVORITES;
mockPage.folder = '32';
batch.setBulk(true);
batch.chosen = rows.slice(0, 3);
let task;
mockPage.confirm = (_, __, run, reload) => { task = mockPage.apply(run, reload); };
const submitted = [];
const organizeMock = async (_, chosen) => {
  submitted.push(chosen.map(row => row.id).join());
  return submitted.length === 1 ? [chosen[1]] : [];
};
mockPage.processRows(0, false);
assert.equal(batch.back(), true);
assert.equal(batch.bulk, true);
mockPage.processRows(0, false);
await task;
assert.equal(batch.bulk, true);
assert.equal(batch.chosen.length, 1);
assert.equal(mockPage.listing.rows[0], rows[1]);
mockPage.processRows(0, false);
await task;
assert.equal(batch.bulk, false);
assert.deepEqual(submitted, ['BV0,BV1,BV2', 'BV1']);
console.log('PASS filtered select-all snapshot, layered back and retry only failed items');

const race = Object.assign(new Page(), { controls: new LibraryControls(), section: app.FAVORITES, folder: '',
  accounts: { current: '7' }, page: { scroller: { scrollEdge() {} } }, listing: new LibraryList() });
race.switchScope('跨夹', '科技');
const oldRead = finish;
race.switchScope('专栏', '科技');
finish.resolve({ rows: [rows[1]], next: '2' });
await new Promise(resolve => setImmediate(resolve));
oldRead.resolve({ rows: [rows[0]], next: '3' });
await new Promise(resolve => setImmediate(resolve));
assert.equal(race.listing.rows[0].id, rows[1].id);
assert.equal(race.listing.next, '2');
assert.equal(race.controls.busy, false);
console.log('PASS late cross-folder response cannot replace newer category or cursor');

const beforeEmptyCross = operations.length;
assert.equal((await extra.library('7', app.FAVORITES, '', '', -20, '跨夹', '')).rows.length, 0);
assert.equal(operations.length, beforeEmptyCross);
replies.push({ medias: [] });
await extra.library('7', app.FAVORITES, 'sub:20', '', -20, '', 'test');
assert.match(operations.at(-1).path, /media_id=20&type=0&keyword=test/);
const readCount = groupsRequested.length;
race.listing.rows = rows;
race.switchScope('专栏', '测试39');
assert.deepEqual(Array.from(race.visibleRows(), item => item.id), ['BV39']);
assert.equal(groupsRequested.length, readCount);
console.log('PASS local article filter, empty cross-folder guard and subscription folder search');

replies.push({}, {});
await extra.clearList(LATER, true);
assert.equal(operations.at(-1).path, 'v2/history/toview/del');
assert.equal(operations.at(-1).fields.viewed, 'true');
await extra.clearList(LATER);
assert.equal(operations.at(-1).path, 'v2/history/toview/clear');
console.log('PASS watched and full later-list clears target distinct mock operations');

// Episode progress outlives eviction from the recent list and is isolated by owner and season.
const longSeries = { seasonId: 910, title: '长剧', parts: Array.from({length: 100}, (_, i) =>
  ({ cid: i + 1, epId: 10001 + i, part: '第' + (i + 1) + '集' })) };
const legacy = { id: 'ep10001', seasonId: 910, epId: 10001, cid: 1, progress: 42, viewed: 101 };
values.set('legacy', JSON.stringify([legacy, {...legacy, epId: 0}, {...legacy, id: 'ep10002', epId: 10002, progress: -1}]));
assert.equal(db.episodes('legacy', 910).length, 2);
db.save('legacy', longSeries, 1, 600);
const restart = new app.Recent();
restart.init({});
assert.equal(restart.episodes('legacy', 910)[0].progress, 600);
for (let cid = 1; cid <= 100; cid++) db.save('long', longSeries, cid, cid);
for (let i = 0; i < 30; i++) db.save('long', { bvid: 'BV' + i, title: '普通' }, 99, 10);
assert.equal(db.read('long').length, 30);
assert.equal(restart.episodes('long', 910).length, 100);
assert.equal(restart.episode('long', 910, 10001)?.progress, 1);
db.save('long', longSeries, 22, -1);
db.save('long', longSeries, 22, 600);
assert.equal(db.episodes('long', 910)[0].progress, 600);
db.setSetting('long', 'watchLog', false);
db.save('long', longSeries, 22, 100);
assert.equal(db.episode('long', 910, 10022)?.progress, 600);
db.setSetting('long', 'watchLog', true);
await db.clearEpisodes('long', 910, 10022);
assert.ok(!db.read('long').some(row => row.epId === 10022));
assert.equal(restart.episodes('long', 910).length, 99);
db.save('long', season, 1, 11);
await db.clearEpisodes('long', 910);
assert.equal(restart.episodes('long', 910).length, 0);
assert.equal(db.episodes('long', 42).length, 1);
assert.equal(db.episodes('legacy', 910).length, 2);
await db.removeHistory('legacy', 'ep10001');
assert.equal(db.episodes('legacy', 910).length, 1);
await db.removeHistory('legacy');
assert.equal(restart.episodes('legacy', 910).length, 0);
db.clear('long');
assert.equal(restart.episodes('long', 42).length, 0);
console.log('PASS migration, eviction, rewatch, privacy, single episode and season clears');
result = { list: [{ title: '番剧', kid: 910, history: { bvid: 'BVX', epid: 10001, business: 'pgc' } }] };
const pgcRow = (await app.library('long', app.HISTORY, '', '')).rows[0];
assert.equal(pgcRow.id, 'ep10001');
assert.equal(pgcRow.cloudKey, 'pgc_910');
db.save('long', longSeries, 1, 60);
prefs.flush = async () => { throw new Error('offline'); };
await assert.rejects(db.clearEpisodes('long', 910, 10001), /清除失败/);
prefs.flush = flush;
assert.equal(db.episode('long', 910, 10001).progress, 60);
assert.equal(db.read('long')[0].id, 'ep10001');
await assert.rejects(db.clearEpisodes('long', 0));
await assert.rejects(db.clearEpisodes('long', 910, 0));
await db.removeHistory('long', pgcRow.id);
assert.equal(db.episode('long', 910, 10001), undefined);
values.set('interrupted', JSON.stringify([legacy]));
const put = prefs.putSync;
prefs.putSync = (key, value) => { if (key.startsWith('episode.')) throw Error('interrupted'); put(key, value); };
assert.equal(db.episodes('interrupted', 910)[0].progress, 42);
prefs.putSync = put;
assert.equal(db.episodes('interrupted', 910)[0].progress, 42);
for (let i = 0; i < 31; i++) db.save('interrupted', { bvid: 'BV' + i, title: '普通' }, 9, 10);
assert.equal(restart.episode('interrupted', 910, 10001).progress, 42);
console.log('PASS interrupted migration, failed deletion rollback and matching cloud episode identity');

// A failed import must not block an unrelated save or evict the last copy of an old episode.
values.set('retry', JSON.stringify(Array.from({ length: 30 }, (_, i) =>
  ({ ...legacy, epId: 10001 + i, id: 'ep' + (10001 + i), cid: i + 1, viewed: 100 - i }))));
prefs.putSync = (key, value) => { if (key.startsWith('episode.retry.')) throw Error('interrupted'); put(key, value); };
db.save('retry', { bvid: 'BVnew', title: '普通视频' }, 234, 80);
assert.equal(db.read('retry')[0].id, 'BVnew');
assert.equal(db.read('retry').length, 30);
prefs.putSync = put;
assert.equal(restart.episodes('retry', 910).length, 30);
assert.equal(restart.episode('retry', 910, 10030).progress, 42);

// Repeated season reads, including writes from another Recent instance, must not scan unrelated settings.
db.episodes('retry', 910);
let fullReads = 0;
const getAll = prefs.getAllSync;
prefs.getAllSync = () => { fullReads++; return getAll(); };
restart.save('retry', longSeries, 31, 90);
assert.equal(db.episodes('retry', 910)[0].epId, 10031);
assert.equal(db.episodes('retry', 910).length, 31);
assert.equal(fullReads, 0);
prefs.getAllSync = getAll;
await restart.clearEpisodes('retry', 910, 10031);
assert.equal(db.episodes('retry', 910).length, 30);
console.log('PASS interrupted migration preserves ordinary saves and evicted episodes; season lookup avoids repeat scans');

// Local and cloud progress can share an id. A failed reload must not resurrect the local winner.
db.save('merged', longSeries, 1, 60);
const remoteRow = { ...pgcRow, viewed: 1, progress: 20 };
const mergedList = Object.assign(new LibraryList(), {
  rows: app.merge(db.read('merged'), [remoteRow]), next: 'old-cursor'
});
assert.equal(mergedList.rows[0].progress, 60);
let clearing;
const mergedPage = Object.assign(new Page(), {
  section: app.HISTORY, folder: '', accounts: { current: 'merged' }, recent: db,
  listing: mergedList, controls: new LibraryControls(),
  confirm(_title, _message, task) { clearing = this.apply(task); }
});
mergedPage.clear(true);
await clearing;
assert.equal(mergedList.rows.length, 0);
assert.equal(mergedList.next, '');
finish.reject(new Error('offline'));
await new Promise(resolve => setImmediate(resolve));
assert.equal(mergedList.rows.length, 0);
assert.equal(mergedList.error, 'offline');
const reloadCloud = mergedPage.load();
finish.resolve({ rows: [remoteRow], next: '' });
await reloadCloud;
assert.equal(mergedList.rows[0].progress, 20);
assert.equal(mergedList.rows[0].link, remoteRow.link);
console.log('PASS clearing local progress discards merged rows before cloud failure and retry');
