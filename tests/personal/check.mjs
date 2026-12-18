import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';

const read = file => readFileSync(new URL('../../entry/src/main/ets/personal/' + file + '.ets', import.meta.url), 'utf8')
  .replace(/^import .*$/gm, '').replace(/^export /gm, '');
const values = new Map();
const prefs = {
  getSync: (key, fallback) => values.get(key) ?? fallback,
  putSync: (key, value) => values.set(key, value),
  deleteSync: key => values.delete(key),
  flush: async () => {}
};
let result;
const paths = [];
const app = runInNewContext(stripTypeScriptTypes(read('Library') + '\n' + read('Recent')) +
  '\n({Recent, library, merge, HISTORY, FAVORITES, FOLLOWING, PROFILE})', {
  preferences: { getPreferencesSync: () => prefs },
  call: async path => { paths.push(path); return result; }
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
db.setSetting('b', 'skip', true);
assert.equal(db.setting('', 'skip', false), false);
assert.equal(db.setting('b', 'skip', false), true);
db.saveMarkers('b', new Map([[42, 11]]));
assert.equal(db.markers('b').get(42), 11);
assert.equal(db.markers('a').size, 0);
db.clear('b');
assert.equal(db.setting('b', 'skip', false), false);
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
await db.saveTheme(true);
const afterRestart = new app.Recent();
afterRestart.init({});
assert.equal(afterRestart.blueTheme(), true);
for (const uid of ['', 'a', 'b']) {
  afterRestart.clear(uid);
  assert.equal(afterRestart.blueTheme(), true);
}
await afterRestart.saveTheme(false);
assert.equal(db.blueTheme(), false);
await assert.rejects(new app.Recent().saveTheme(true), /外观设置不可用/);
const flush = prefs.flush;
prefs.flush = async () => { throw new Error('write failed'); };
await assert.rejects(db.saveTheme(true), /write failed/);
prefs.flush = flush;
console.log('PASS global theme defaults, restart, invalid value, account cleanup and write failure');
