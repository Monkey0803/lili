import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';

const read = name => readFileSync(new URL('../../entry/src/main/ets/' + name + '.ets', import.meta.url), 'utf8')
  .replace(/^import .*$/gm, '').replace(/^export /gm, '');
let request;
const { VideoInfo, Suggestions, chapters, publicLink } = runInNewContext(
  stripTypeScriptTypes([read('data/CoverUrl'), read('data/Bili'), read('player/VideoDetails').replace(/^@Observed$/gm, ''),
    '({ VideoInfo, Suggestions, chapters, publicLink })'].join('\n'), { mode: 'transform' }),
  { requestApi: path => request(path), plain: (text = '') => text });
const item = { bvid: 'BV1', pic: '//cover', title: 'A', cid: 11 };
const other = { ...item, bvid: 'BV2', cid: 12 };
const video = new VideoInfo({ ...item, ugc_season: { title: 'Group', sections: [
  { episodes: [item, item, {}, { ...item, cid: 13 }] },
  { title: 'Second', episodes: [{ ...other, title: '', arc: { title: 'B' } }] }
] } });
assert.deepEqual(Array.from(video.collection, v => v.cid), [11, 13, 12]);
assert.equal(video.collection[2].title, 'B');
assert.equal(video.collection[2].section, 'Second');
assert.equal(publicLink(video), 'https://www.bilibili.com/video/BV1');
assert.equal(publicLink(video, { page: 2 }), publicLink(video) + '?p=2');
assert.equal(publicLink(video, { page: 2, epId: 42 }), 'https://www.bilibili.com/bangumi/play/ep42');
const point = { type: 2, from: 34, to: 98, content: 'B' };
assert.deepEqual(chapters([point, { ...point, from: 0 }, point, { ...point, from: -1 },
  { ...point, from: 98 }, { ...point, type: 1, from: 10 }, { ...point, from: 20, content: ' ' }
]).map(p => p.from), [0, 34]);
const state = new Suggestions();
request = async () => { throw Error('offline'); };
await state.load('BV1');
assert.ok(state.error && !state.busy && !state.loaded);
request = async path => {
  assert.match(path, /related\?bvid=BV1$/);
  return { result: JSON.stringify({ code: 0, data: [item, other, other, {}] }) };
};
await state.load('BV1');
assert.deepEqual(Array.from(state.rows, v => v.bvid), ['BV2']);
assert.ok(state.loaded && !state.error);
const stale = new Suggestions();
const pending = stale.load('BV1');
stale.dispose();
await pending;
assert.equal(stale.rows.length, 0);

let calls = 0;
request = async () => {
  calls++;
  return { result: JSON.stringify({ code: 0, data: [] }) };
};
const empty = new Suggestions();
await Promise.all([empty.load('BV1'), empty.load('BV1')]);
await empty.load('BV1');
assert.equal(calls, 1);
assert.equal(empty.loaded, true);
assert.equal(empty.rows.length, 0);

// Large ranking payloads, transient failures and paging must preserve the selected feed.
const rankCalls = [];
let replies = [];
const feedApi = runInNewContext(stripTypeScriptTypes([
  read('data/CoverUrl'), read('data/Bili'), read('ui/Pagination'), read('data/Feed').replace(/^@Observed$/gm, ''),
  '({ browse, FeedTab, Feed, Load, VideoSource })'
].join('\n'), { mode: 'transform' }), {
  plain: (text = '') => text, Query: class {}, DataOperationType: { ADD: 'add', RELOAD: 'reload' },
  util: { TextDecoder: { create: () => ({ decodeToString: bytes => new TextDecoder().decode(bytes) }) } },
  setTimeout: callback => callback(),
  requestRanking: async rid => {
    rankCalls.push(rid);
    const next = replies.shift();
    if (next instanceof Error) throw next;
    return { responseCode: typeof next === 'number' ? next : 200,
      result: new TextEncoder().encode(typeof next === 'string' ? next : JSON.stringify(next)).buffer };
  }
});
const ranked = { code: 0, data: { list: [{ ...item, desc: '中'.repeat(70000), title: '完整的游戏标题' }] } };
const feed = new feedApi.Feed();
const snapshots = new Map();
feed.rankStore = { readRank: rid => snapshots.get(rid), saveRank: (rid, data) => snapshots.set(rid, data) };
feed.section = feedApi.FeedTab.Channel;
replies = ['{"code":0,', ranked];
await feed.load(feedApi.Load.Initial);
assert.deepEqual(rankCalls, [1008, 1008]);
assert.equal(feed.source.getData(0).title, '完整的游戏标题');
assert.equal(feed.more, false);
replies = [503, new Error('timeout')];
await feed.load(feedApi.Load.Refresh);
assert.match(feed.error, /保留/);
assert.equal(feed.size, 1);
for (const failure of [403, 429, { code: -352 }]) {
  replies = [failure, ranked];
  await assert.rejects(feedApi.browse(feedApi.FeedTab.Ranking, '', 1008, 1, 1, false));
  assert.equal(replies.length, 1);
  assert.equal(rankCalls.at(-1), 0);
}
replies = [new Error('offline'), ranked];
await assert.rejects(feedApi.browse(feedApi.FeedTab.Ranking, '', 0, 1, 1, false, {}, () => false));
assert.equal(replies.length, 1);
replies = [{ code: -352 }];
await feed.load(feedApi.Load.Refresh);
assert.match(feed.error, /请求受限.*保留/);
assert.equal(feed.size, 1);
replies = [{ code: 0, data: { list: [] } }, ranked];
assert.equal((await feedApi.browse(feedApi.FeedTab.Ranking, '', 1008, 1, 1, false)).videos.length, 1);
const updates = [];
const source = new feedApi.VideoSource();
source.registerDataChangeListener({ onDatasetChange: ops => updates.push(...ops) });
source.replace([item]);
source.append([other, { ...item, bvid: 'BV3' }]);
source.append([]);
assert.deepEqual(JSON.parse(JSON.stringify(updates)), [{ type: 'reload' }, { type: 'add', index: 1, count: 2 }]);
assert.equal(source.totalCount(), 3);
const restoredRank = new feedApi.Feed();
restoredRank.rankStore = feed.rankStore;
restoredRank.section = feedApi.FeedTab.Ranking;
replies = [{ code: -352 }];
await restoredRank.load(feedApi.Load.Initial);
assert.equal(restoredRank.size, 0);
assert.match(restoredRank.error, /请求受限/);
restoredRank.section = feedApi.FeedTab.Channel;
replies = [{ code: -352 }];
await restoredRank.load(feedApi.Load.Initial);
assert.equal(restoredRank.cachedRank, true);
assert.equal(restoredRank.source.getData(0).title, '完整的游戏标题');
assert.ok(!snapshots.get(1008).includes('desc'));
replies = [ranked];
await restoredRank.load(feedApi.Load.Refresh);
assert.equal(restoredRank.cachedRank, false);
assert.equal(restoredRank.error, '');
for (const saved of [0, Date.now() + 60000]) {
  const staleFeed = new feedApi.Feed();
  staleFeed.section = feedApi.FeedTab.Channel;
  staleFeed.rankStore = { readRank: () => JSON.stringify({rid: 1008, saved, rows: [item]}) };
  replies = [{code: -352}];
  await staleFeed.load(feedApi.Load.Initial);
  assert.equal(staleFeed.size, 0);
}
console.log('Video details, ranking and pagination checks passed');

// A single automatic append may otherwise skip three all-duplicate recommendation pages.
const fetchedPages = [];
const auto = runInNewContext(stripTypeScriptTypes([
  read('ui/Pagination'), read('data/Feed').replace(/^@Observed$/gm, ''), '({ Feed, Load })'
].join('\n'), { mode: 'transform' }), {
  Query: class {}, FeedTab: { Recommend: 0, Search: 1, Channel: 2, Ranking: 3 },
  browse: async (_section, _query, _rid, page) => {
    fetchedPages.push(page);
    return { videos: [{ bvid: page < 4 ? 'BV1' : 'BV2' }], hasMore: true };
  }
});
const short = new auto.Feed();
await short.load(auto.Load.Initial);
short.pagination.range(0, 0);
assert.ok(short.pagination.take(short.size));
await short.load(auto.Load.More);
assert.deepEqual(fetchedPages, [1, 2, 3]);
assert.equal(short.size, 1);
assert.equal(short.more, true);
assert.equal(short.pagination.take(short.size), false);
short.pagination.drag(1);
assert.ok(short.pagination.take(short.size));
await short.load(auto.Load.More);
assert.equal(short.size, 2);
assert.deepEqual(fetchedPages, [1, 2, 3, 4]);

// Retry retains the original page and account changes invalidate pending completions.
{
  const pending = [];
  const { Feed, Load } = runInNewContext(stripTypeScriptTypes([
    read('ui/Pagination'), read('data/Feed').replace(/^@Observed$/gm, ''), '({ Feed, Load })'
  ].join('\n'), { mode: 'transform' }), {
    Query: class {}, FeedTab: { Recommend: 0, Search: 1, Channel: 2, Ranking: 3 },
    RANK_RESTRICTED: 'restricted',
    browse: (_section, _query, _rid, page) => new Promise((resolve, reject) => {
      pending.push({ page, resolve, reject });
    })
  });
  const model = new Feed();
  const initial = model.load(Load.Initial);
  pending.shift().reject(Error('offline'));
  await initial;
  assert.ok(model.error);
  model.retry();
  model.retry();
  assert.equal(pending.length, 1);
  pending.shift().resolve({ videos: [item], hasMore: true });
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(model.size, 1);
  const more = model.load(Load.More);
  pending.shift().reject(Error('offline'));
  await more;
  assert.equal(model.source.getData(0), item);
  model.retry();
  assert.equal(pending[0].page, 2);
  const previous = pending.shift();
  const refresh = model.load(Load.Refresh);
  pending.shift().resolve({ videos: [other], hasMore: true });
  await refresh;
  previous.resolve({ videos: [item], hasMore: true });
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(model.source.getData(0), other);
  assert.equal(model.size, 1);
  const oldAccount = model.load(Load.Refresh);
  model.clearAccount();
  assert.equal(model.busy || model.refreshing, false);
  pending.shift().resolve({ videos: [item], hasMore: true });
  await oldAccount;
  assert.equal(model.size, 0);
  assert.equal(model.source.totalCount(), 0);
  console.log('PASS feed errors, retry deduplication, stale pagination and account invalidation');
}
