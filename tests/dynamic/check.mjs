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
