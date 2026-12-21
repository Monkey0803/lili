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
assert.equal(feed.rows[0].id, id);
assert.equal(feed.rows[0].pictures.length, 1);
assert.equal(feed.rows[0].pictures[0], 'https://i.example/1');
result.items = [one, two];
await feed.load(true);
assert.match(requests.at(-1), /offset=9007199254740995/);
assert.equal(feed.next, '');
assert.equal(feed.rows.length, 2);
assert.equal(feed.rows[1].original.text, 'full');
assert.equal(feed.rows[1].bvid, 'BV1');
const page = new Timeline('10', '', '', new Post(one));
result = { item: two };
await page.load();
assert.equal(page.current.id, id);
assert.ok(page.error);
result = { item: one };
await page.load();
assert.equal(page.error, '');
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
assert.equal(feed.rows.length, 0);
console.log('PASS guest, long IDs, images, pagination, forwards, detail ID, UID fallback, stale responses');
