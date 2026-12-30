// Use the same ArkTS mappers and state machine without network access.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';

const read = name => readFileSync(new URL('../../entry/src/main/ets/dynamic/' + name + '.ets', import.meta.url), 'utf8')
  .replace(/^import .*$/gm, '').replace(/^export /gm, '').replace(/^@Observed$/gm, '');
const requests = [];
let result;
const env = {
  call: async path => { requests.push(path); return result; },
  FeedTab: { Search: 4 },
  signedQuery: async () => 'signed',
  browse: async () => ({ videos: [
    { bvid: 'BV1', creator: 88, title: 'target' }, { bvid: 'BV2', creator: 89, title: 'namesake' }
  ], hasMore: false })
};
const { Timeline, Post, uploads } = runInNewContext(stripTypeScriptTypes(read('../ui/Pagination') + '\n' + read('Activity') + '\n' + read('Timeline')) +
  '\n({Timeline, Post, uploads})', env);
const guest = new Timeline('');
await guest.load();
assert.equal(requests.length, 0);
const id = '1150000000000000001';
const one = { id_str: id, modules: { module_author: { mid: 88, name: 'A' }, module_dynamic: {
  major: { opus: { summary: { text: 'full' }, pics: [{ url: '//i.example/1' }, { url: 'file:///tmp/x' }] } }
} } };
const two = { id_str: '1150000000000000002', modules: { module_dynamic: { major: {
  archive: { bvid: 'BV1', title: 'Video', cover: 'http://i.example/c' }
} } }, orig: one };
result = { items: [one], has_more: true, offset: '9007199254740995' };
const feed = new Timeline('10');
await feed.load();
assert.equal(feed.list.rows[0].id, id);
assert.equal(feed.list.rows[0].pictures.length, 1);
assert.equal(feed.list.rows[0].pictures[0], 'https://i.example/1');
result.items = [one, two];
await feed.load(true);
assert.match(requests.at(-1), /offset=9007199254740995/);
assert.equal(feed.list.next, '');
assert.equal(feed.list.rows.length, 2);
assert.equal(feed.list.rows[1].original.text, 'full');
assert.equal(feed.list.rows[1].bvid, 'BV1');
const page = new Timeline('10', '', '', new Post(one));
result = { item: two };
await page.load();
assert.equal(page.current.id, id);
assert.ok(page.list.error);
result = { item: one };
await page.load();
assert.equal(page.list.error, '');
result = undefined;
const filtered = await uploads('88', 'A', '', false);
assert.equal(filtered.partial, true);
assert.equal(filtered.rows.length, 1);
assert.equal(filtered.rows[0].id, 'BV1');
let finish;
result = new Promise(resolve => { finish = resolve; });
const stale = feed.load();
feed.dispose();
finish({ items: [one] });
await stale;
assert.equal(feed.list.rows.length, 0);
console.log('PASS guest, long IDs, images, pagination, forwards, detail ID, UID fallback, stale responses');

const space = new Timeline('10', '88', 'A');
result = undefined;
await space.load();
const videos = space.list;
assert.equal(videos.partial, true);
result = new Promise(resolve => { finish = resolve; });
space.switchTab(false);
const activities = space.list;
await new Promise(resolve => setImmediate(resolve));
const started = requests.length;
space.switchTab(true);
assert.equal(space.list, videos);
assert.equal(space.list.rows[0].id, 'BV1');
space.switchTab(false);
assert.equal(space.list, activities);
assert.equal(requests.length, started);
space.switchTab(true);
finish({ items: [], has_more: false });
await new Promise(resolve => setImmediate(resolve));
assert.equal(activities.loading, false);
assert.equal(activities.error, '');
assert.equal(activities.rows.length, 0);
space.switchTab(false);
assert.equal(requests.length, started);
result = { items: [one], has_more: true, offset: '123' };
await space.load();
space.switchTab(true);
assert.equal(space.list.partial, true);
space.switchTab(false);
assert.equal(space.list.next, '123');
assert.equal(space.list.rows[0].id, id);
console.log('PASS UP scoped uploads, pending switches, empty results and refresh');

// Both Swiper children stay mounted. Only the selected page owns the request.
assert.equal(space.list, space.activities);
assert.equal(space.submissions, videos);
const beforeSwitch = requests.length;
space.switchTab(false);
assert.equal(requests.length, beforeSwitch);
result = new Promise(resolve => { finish = resolve; });
const nextPosts = space.load(true);
await new Promise(resolve => setImmediate(resolve));
space.switchTab(true);
assert.equal(space.list.loading, false);
assert.equal(space.activities.loading, true);
assert.notEqual(space.activities.pagination, space.submissions.pagination);
space.submissions.pagination.range(6, 11);
space.activities.pagination.range(2, 5);
finish({ items: [two], has_more: false });
await nextPosts;
assert.equal(space.list.rows[0].id, 'BV1');
assert.equal(space.list.pagination.firstVisible, 6);
space.switchTab(false);
assert.equal(space.list.rows[1].id, two.id_str);
assert.equal(space.list.pagination.firstVisible, 2);
assert.equal(requests.length, beforeSwitch + 1);
space.dispose();
space.switchTab(true);
assert.equal(space.list, activities);
console.log('PASS creator swipe selection, independent visible ranges and inactive pagination');

const emptySpace = new Timeline('10', '90', '超长昵称'.repeat(12));
result = { list: { vlist: [] }, page: { count: 0 } };
await emptySpace.load();
assert.equal(emptySpace.submissions.rows.length, 0);
assert.equal(emptySpace.submissions.partial, false);
assert.equal(emptySpace.submissions.next, '');
assert.equal(emptySpace.submissions.error, '');
result = { items: [one], has_more: false };
emptySpace.switchTab(false);
await new Promise(resolve => setImmediate(resolve));
assert.equal(emptySpace.activities.rows[0].id, id);
const beforeReturn = requests.length;
emptySpace.switchTab(true);
assert.equal(requests.length, beforeReturn);
assert.equal(emptySpace.list.rows.length, 0);
result = undefined;
await emptySpace.load();
assert.equal(emptySpace.list.rows.length, 0);
assert.equal(emptySpace.list.partial, true);
assert.equal(emptySpace.activities.rows[0].id, id);
emptySpace.dispose();
console.log('PASS empty creator uploads, independent activities and restricted search fallback');

const flush = () => new Promise(resolve => setImmediate(resolve));
const directCreator = new Timeline('', '88');
result = new Promise(resolve => { finish = resolve; });
const profile = directCreator.author();
const directUploads = directCreator.load();
await flush();
result = undefined;
finish({ card: { mid: 88, name: 'A', face: '' } });
await Promise.all([profile, directUploads]);
assert.equal(directCreator.list.error, '');
assert.equal(directCreator.list.partial, true);
assert.deepEqual([...directCreator.list.rows.map(row => row.id)], ['BV1']);
const creator = new Timeline('10', '88', 'A');
let query;
env.signedQuery = async fields => { query = fields; return 'signed'; };
result = new Promise(resolve => { finish = resolve; });
const previous = creator.load();
await flush();
result = { list: { vlist: [{ mid: 88, bvid: 'BV3' }, { mid: 22, bvid: 'BV4' }] }, page: { count: 31 } };
creator.searchUploads('  first   ');
await flush();
assert.equal(query.keyword, 'first');
assert.equal(query.mid, '88');
finish({ list: { vlist: [{ mid: 88, bvid: 'stale' }] } });
await previous;
assert.deepEqual([...creator.list.rows.map(row => row.id)], ['BV3']);
await creator.load(true);
assert.equal(query.pn, '2');
assert.equal(query.keyword, 'first');
console.log('PASS scoped upload search, stale results, UID filtering and query-preserving pagination');

const changes = [];
const mock = {
  sessionVersion: 1, FOLLOWING: '我的关注', FAVORITES: '我的收藏',
  folders: async () => [{ id: 7, attr: 1, title: 'private' }, { id: 9, attr: 2, title: 'public' }],
  library: async () => ({ rows: [{ id: '11' }, { id: '12' }], next: '' }),
  call: async (path, fields) => {
    if (path === 'relation/tags') return [{ tagid: 5, name: 'Group' }];
    if (path.startsWith('relation/tag/user')) return { '-10': 'special', 6: 'other' };
    if (fields) {
      changes.push([path, fields]);
      if (fields.fids === '12' && changes.length === 2) throw new Error('failure');
      return;
    }
    if (path.startsWith('relation/fans')) return { list: [], total: 0 };
    return { list: [{ mid: 88, uname: 'A' }], total: 1 };
  }
};
const { CreatorDirectory, FANS, FOLLOWS, PUBLIC, SPECIAL, COMMON } = runInNewContext(stripTypeScriptTypes(
  ['../ui/Pagination', '../data/LibraryEntry', '../personal/Management', 'CreatorDirectory'].map(read).join('\n')) +
  '\n({CreatorDirectory, FANS, FOLLOWS, PUBLIC, SPECIAL, COMMON})', mock);
const directory = new CreatorDirectory();
directory.open('88', '10', SPECIAL);
assert.equal(directory.section, '');
directory.open('88', '10', PUBLIC);
await flush();
assert.deepEqual([...directory.rows.map(row => row.id)], ['9']);
directory.open('88', '10', FANS);
await flush();
assert.equal(directory.rows.length, 0);
assert.equal(directory.error, '');
directory.open('88', '10', COMMON);
await flush();
assert.equal(directory.editable, true);
assert.equal(directory.rows.length, 1);
directory.open('10', '10', FOLLOWS);
await flush();
directory.toggle('11');
directory.toggle('12');
await directory.apply(5);
assert.deepEqual([...directory.selected], ['12']);
assert.equal(changes[0][1].tagids, '6,-10,5');
await directory.apply(5);
assert.deepEqual(changes.map(c => c[1].fids), ['11', '12', '12']);
assert.equal(directory.selected.length, 0);
directory.open('10', '10', SPECIAL);
await flush();
directory.toggle('11');
await directory.apply(-10);
assert.equal(changes.at(-1)[0], 'relation/tag/special/del');
assert.equal(directory.rows.length, 1);
mock.library = async () => { throw new Error('该用户已隐藏关注列表'); };
directory.open('88', '10', FOLLOWS);
await flush();
assert.match(directory.error, /隐藏/);
mock.library = () => new Promise(resolve => { finish = resolve; });
directory.open('10', '10', FOLLOWS);
directory.close();
finish({ rows: [{ id: '13' }], next: '' });
await flush();
assert.equal(directory.rows.length, 0);
console.log('PASS public folder privacy, hidden vs empty, special and common follows, partial batch retry, stale requests');

mock.sessionVersion++;
directory.open('10', '10', FOLLOWS);
assert.equal(directory.loading, true);
mock.sessionVersion++;
finish({ rows: [{ id: 'expired' }], next: '' });
await flush();
assert.equal(directory.loading, false);
assert.equal(directory.rows.length, 0);
mock.library = async () => ({ rows: [{ id: '11' }, { id: '12' }], next: '' });
directory.open('10', '10', FOLLOWS);
await flush();
directory.toggle('11');
directory.toggle('12');
const originalCall = mock.call;
let lookups = 0;
mock.call = async (path, fields) => {
  if (path.startsWith('relation/tag/user')) {
    lookups++;
    return new Promise(resolve => { finish = resolve; });
  }
  return originalCall(path, fields);
};
const countBeforeRenewal = changes.length;
const interrupted = directory.apply(5);
assert.equal(directory.writing, true);
mock.sessionVersion++;
finish({ 6: 'other' });
await interrupted;
assert.equal(directory.writing, false);
assert.equal(lookups, 1);
assert.equal(changes.length, countBeforeRenewal);
directory.open('10', '10', FOLLOWS);
await flush();
directory.toggle('11');
const oldBatch = directory.apply(5);
const finishOld = finish;
directory.close();
directory.open('10', '10', FOLLOWS);
await flush();
directory.toggle('12');
const newBatch = directory.apply(5);
finishOld({});
await oldBatch;
assert.equal(directory.writing, true);
finish({});
await newBatch;
assert.equal(directory.writing, false);
assert.equal(changes.at(-1)[1].fids, '12');
console.log('PASS session renewal during fetch and batch, reopen and old task lock isolation');

mock.call = async path => {
  if (path.includes('seasons_series_list')) return { items_lists: {
    seasons_list: [{meta:{season_id:6,name:'Album'}}], series_list:[{meta:{series_id:6,name:'Series'}}], page:{total:2} } };
  if (path.includes('series/archives') && path.includes('series_id=6')) return {archives:[{bvid:'BV1ZnCyzUEUg',title:'clip'}]};
  throw new Error('unexpected path');
};
directory.open('88','10','合集');
await flush();
assert.deepEqual(Array.from(directory.rows, r => r.id),['season:6','series:6']);
directory.open('88','10','合集',directory.rows[1]);
await flush();
assert.equal(directory.rows[0].id,'BV1ZnCyzUEUg');
console.log('PASS creator seasons and series keep independent identities');

// The creator scroll view extends behind the HDS title just like Settings.
const spaceView = read('DynamicPage').split('  space() {')[1].split('  build() {')[0];
const navigation = read('../pages/Index');
assert.match(navigation, /CreatorHeader\(\{ isToolbar: true, model: page\.timeline/);
assert.doesNotMatch(navigation, /hideTitleBar\(!!page\.timeline/);
assert.match(navigation, /bindToScrollable\([\s\S]*?page\.scroller, page\.creator\.uploads, page\.creator\.activities/);
assert.match(navigation, /bottomBuilder = .*this\.creatorBar\(page\)/);
assert.doesNotMatch(spaceView, /isToolbar: true/);
assert.match(spaceView, /Scroll\(this\.page\.scroller\)[\s\S]*padding\(\{ top: this\.topInset \}\)/);
assert.match(spaceView, /\.height\('100%'\)\s+\}\.width\('100%'\)\.padding\(\{ top: this\.topInset \}\)/);
assert.doesNotMatch(read('CreatorHeader'), /label: '返回'/);
console.log('PASS creator profile scrolls beneath the native title with a reserved tab viewport');

const creatorView = read('DynamicPage');
const uploadGrid = read('CreatorUploads');
assert.match(spaceView, /position\(\{ x: 0, y: -this\.contentInset\(\)/);
assert.match(spaceView, /clip\(!this\.model\.compactHeader\)/);
assert.match(uploadGrid, /contentStartOffset\(this\.contentInset\(\)\)/);
assert.match(uploadGrid, /Grid\(this\.scroller\) \{\s*if \(this\.list\.partial\)/);
assert.match(read('CreatorControls'), /HuiSegmentButton\([\s\S]*if \(this.model.videos\) \{\s*Stack\(\) \{\s*HuiSearch\(/);
assert.doesNotMatch(uploadGrid, /HuiSearch|creator-search/);
assert.doesNotMatch(creatorView, /onContentDidScroll|hui_indicator_height/);
assert.doesNotMatch(read('CreatorHeader').split('identity(small: boolean)')[1].split('CreatorFollow(')[0], /readingSurface/);
const methods = ['searchUploads', 'changeSection', 'updateHeader'].map(name => {
  const start = creatorView.indexOf('  private ' + name + '(');
  assert.ok(start >= 0);
  return creatorView.slice(start, creatorView.indexOf('\n  }', start) + 4);
});
const Bar = runInNewContext(stripTypeScriptTypes('class Bar {\n' + methods.join('\n') + '\n}\nBar'), { Edge: { Top: 0 } });
let focusClears = 0;
let jumps = 0;
const transitions = [];
let offset = 0;
creator.uploadDraft = '未提交';
const scroll = { focused: true, restoreFocus: false, uploads: { scrollEdge: () => jumps++ } };
const bar = Object.assign(new Bar(), { model: creator, headerHeight: 160,
  page: { creator: scroll, scroller: { currentOffset: () => ({ yOffset: offset }) } },
  pinned: value => transitions.push(value),
  getUIContext: () => ({ getFocusController: () => ({ clearFocus: () => focusClears++ }) }) });
const savedUploads = creator.submissions.rows;
bar.updateHeader();
offset = 160;
bar.updateHeader();
assert.equal(scroll.restoreFocus, true);
scroll.focused = false;
bar.updateHeader();
offset = 70;
bar.updateHeader();
assert.equal(scroll.restoreFocus, false);
assert.deepEqual(transitions, [true, false]);
assert.equal(creator.compactHeader, false);
creator.activities.started = true;
bar.changeSection(1);
assert.equal(creator.videos, false);
assert.equal(focusClears, 1);
bar.searchUploads('未提交');
bar.changeSection(0);
assert.equal(creator.videos, true);
assert.equal(creator.submissions.keyword, 'first');
assert.equal(creator.submissions.rows, savedUploads);
assert.equal(creator.uploadDraft, '未提交');
assert.equal(jumps, 0);
bar.searchUploads('second');
await flush();
assert.equal(creator.submissions.keyword, 'second');
assert.equal(jumps, 1);
console.log('PASS creator segment selection preserves drafts, results and scroll until submission');
