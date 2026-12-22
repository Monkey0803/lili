import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';

const read = name => readFileSync(new URL('../../entry/src/main/ets/' + name + '.ets', import.meta.url), 'utf8')
  .replace(/^import .*$/gm, '').replace(/^export /gm, '');
const requests = [];
let response;
const request = async (path, fields) => {
  requests.push({ path, fields });
  return response;
};
const { ORDERS, isFollowList, posters, follow, toVideo, stream } = runInNewContext(
  stripTypeScriptTypes([read('data/CoverUrl'), read('data/Bili'), read('series/Series'),
    '({ ORDERS, isFollowList, posters, follow, toVideo, stream })'].join('\n'), { mode: 'transform' }),
  { call: request, pgc: request, plain: String });
assert.deepEqual([...ORDERS], ['播放最多', '最新更新', '评分最高']);
for (const [index, order] of [2, 0, 4].entries()) {
  await posters(2, index, 3, '');
  assert.match(requests.pop().path, new RegExp(`season_type=2&order=${order}&.*page=3$`));
}
assert.equal(isFollowList(5), false);
await assert.rejects(posters(6, 0, 1, ''), /登录/);
response = { list: [] };
for (const kind of [6, 7]) {
  assert.equal(isFollowList(kind), true);
  await posters(kind, 0, 1, '77');
  assert.ok(requests.pop().path.includes('vmid=77&type=' + (kind - 5)));
}
for (const add of [true, false]) {
  await follow(88, add);
  const { path, fields } = requests.pop();
  assert.equal(path, 'web/follow/' + (add ? 'add' : 'del'));
  assert.equal(fields.season_id, '88');
}
const video = toVideo({ title: '剧名', cover: 'http://example.org', episodes: [
  { id: 3, cid: 22, show_title: '第一集', duration: 122000 },
  { id: 4, cid: 0 },
  { id: 5, cid: 44, title: '第二集', badge: '会员' }
] });
assert.equal(video.parts.length, 2);
assert.equal(video.parts[0].episodeLabel, '第一集');
assert.equal(video.parts[1].episodeBadge, '会员');
const special = toVideo({ title: '番剧', cover: 'cover', episodes: [
  { id: 7, cid: 8, title: 'SP', show_title: '特别篇 雪夜' },
  { id: 8, cid: 0, title: '8' }, { id: 9, cid: 10, title: '9', long_title: '重逢' }
] });
assert.deepEqual(Array.from(special.parts, p => p.episodeLabel), ['SP', '9']);
assert.equal(special.parts[1].part, '9 重逢');
const { episodeTarget, episodePages, episodePageSize, episodeColumns, episodeRows } = runInNewContext(
  stripTypeScriptTypes(read('series/EpisodeLayout') +
    '\n({ episodeTarget, episodePages, episodePageSize, episodeColumns, episodeRows })'));
const episodes = Array.from({ length: 120 }, (_, i) => ({ epId: 500 + i }));
const at = (n, progress) => ({ epId: 499 + n, progress });
assert.equal(episodeTarget([], []), -1);
assert.equal(episodeTarget(episodes, []), -1);
assert.equal(episodeTarget(episodes, [at(140, 5), at(67, 12)]), 66);
assert.equal(episodeTarget(episodes, [at(70, -1)]), 70);
assert.equal(episodeTarget(episodes, [at(120, -1)]), 119);
assert.equal(episodeTarget(special.parts, [{ epId: 7, progress: -1 }]), 1);
assert.equal(episodeTarget(episodes, [at(140, 5)]), -1);
assert.equal(episodeColumns(360), 5);
const pageFor = (n, progress, columns) => Math.floor(
  Math.max(0, episodeTarget(episodes, [at(n, progress)])) / episodePageSize(episodes.length, columns));
assert.equal(pageFor(67, 12, 5), 6);
assert.equal(pageFor(70, -1, 5), 7);
assert.equal(pageFor(120, -1, 5), 11);
assert.equal(pageFor(96, -1, 4), 12);
assert.equal(pageFor(140, 12, 4), 0);
assert.deepEqual([...episodePages(0, 5)], []);
assert.deepEqual([...episodePages(1, 5)], [0]);
assert.deepEqual([...episodePages(15, 5)], [0]);
assert.deepEqual([...episodePages(16, 5)], [0, 10]);
assert.deepEqual([...episodeRows(10, 16, 5)], [10, 15]);
assert.deepEqual([...episodeRows(90, 120, 1)].slice(-2), [118, 119]);
for (const width of [300, 360, 720]) {
  const cols = episodeColumns(width);
  const pages = episodePages(120, cols);
  const indices = pages.flatMap(start => [...episodeRows(start, Math.min(start + cols * 2, 120), cols)]
    .flatMap(i => episodes.slice(i, i + cols).map(e => e.epId)));
  assert.deepEqual([...indices], episodes.map(e => e.epId));
}
assert.equal(video.parts[0].duration, 122);
const part = video.parts[1];
assert.equal(part.part, '第二集 · 会员');
response = { is_preview: 1, durl: [{ url: 'https://example.org/v' }], quality: 16 };
assert.ok((await stream('', part.cid, false, 16, part.epId)).preview);
assert.match(requests.pop().path, /ep_id=5&cid=44&qn=16/);
response = { durl: [] };
await assert.rejects(stream('', 44, false, 16, 5), /片源/);
console.log('PASS series index, follows, episode routing, preview and missing media');

const { inRange, nextEpisode, Updates } = runInNewContext(stripTypeScriptTypes(
  read('series/Progress') + '\n' + read('series/Updates').replace('@Observed', '') +
  '\n({ inRange, nextEpisode, Updates })'
), { Recent: class {}, follow: (...args) => sendFollow(...args), posters: (...args) => fetchPage(...args) });
const credits = { start: 89, end: 179 };
assert.ok(inRange(credits, 89000, 200000));
assert.ok(!inRange(credits, 179000, 200000));
assert.ok(!inRange(credits, 100000, 120000));
assert.ok(!inRange(undefined, 0, 100000));
assert.ok(nextEpisode(0, 2, true, false));
assert.ok(!nextEpisode(1, 2, true, false));
assert.ok(!nextEpisode(0, 2, false, false));
assert.ok(!nextEpisode(0, 2, true, true));

const markers = new Map();
const recent = {
  markers: uid => new Map(markers.get(uid)),
  saveMarkers: (uid, rows) => markers.set(uid, rows)
};
let latest = 5;
let fetchPage = async (kind, order, page) => ({
  list: kind === 6 && page === 2 ? [{ season_id: 12, new_ep: { id: latest } }] : [{ season_id: 13 }],
  total: kind === 6 ? 19 : 1
});
const settle = () => new Promise(resolve => setImmediate(resolve));
const updates = new Updates();
updates.bind('a', recent);
await settle();
assert.equal(updates.pending.length, 0);
assert.equal(markers.get('a').get(12), 5);
latest++;
await updates.check(true);
assert.equal(updates.pending.length, 1);
updates.bind('b', recent);
await settle();
assert.equal(updates.pending.length, 0);
updates.bind('a', recent);
await settle();
assert.equal(updates.pending[0].new_ep.id, 6);
updates.seen(12, 6);
await updates.check(true);
assert.equal(updates.pending.length, 0);
let resolveOld;
fetchPage = () => new Promise(resolve => { resolveOld = resolve; });
const check = updates.check(true);
updates.bind('', recent);
resolveOld({ list: [{ season_id: 12, new_ep: { id: 7 } }] });
await check;
assert.equal(updates.pending.length, 0);
assert.equal(markers.get('a').get(12), 6);
console.log('PASS skip markers, autoplay boundaries, reminders, pagination, read state and stale responses');

fetchPage = async () => ({ list: [], total: 0 });
updates.bind('a', recent);
const show = toVideo({ season_id: 92, title: '番剧', cover: 'cover', type: 4, new_ep: { id: 21 }, user_status: { follow: 0 } });
assert.equal(show.followLabel, '追番');
const detailCopy = { ...show };
let finishWrite;
let sendFollow = () => new Promise(resolve => { finishWrite = resolve; });
const pendingWrite = updates.toggleFollow('a', show);
assert.equal(await updates.toggleFollow('a', detailCopy), false);
finishWrite();
assert.equal(await pendingWrite, true);
assert.equal(updates.following(detailCopy), true);
sendFollow = async () => { throw Error('network'); };
await assert.rejects(updates.toggleFollow('a', show), /network/);
assert.equal(updates.following(show), true);
assert.equal(updates.writing.length, 0);
sendFollow = async (id, add) => { assert.equal(id, 92); assert.equal(add, false); };
assert.ok(await updates.toggleFollow('a', detailCopy));
assert.equal(updates.following(show), false);
sendFollow = () => new Promise(resolve => { finishWrite = resolve; });
const staleWrite = updates.toggleFollow('a', show);
updates.bind('b', recent);
finishWrite();
assert.equal(await staleWrite, false);
assert.equal(updates.following(show), false);
assert.equal(await updates.toggleFollow('', show), false);
console.log('PASS shared follow state, duplicate submission, failure and account switch');

const seriesPage = read('series/SeriesPage');
const methods = ['indexKey', 'filtersChanged', 'reset', 'next', 'reloadLibrary', 'accountChanged'].map(name => {
  const start = seriesPage.search(new RegExp('^  (?:private )?' + name + '\\(', 'm'));
  assert.notEqual(start, -1);
  return seriesPage.slice(start, seriesPage.indexOf('\n  }', start) + 4);
});
const pending = [];
const Catalog = runInNewContext(stripTypeScriptTypes(read('ui/Pagination') + '\n' +
  read('series/SeriesIndex').replace('@Observed', '') + '\nclass Catalog {\n' + methods.join('\n') + '\n}\nCatalog'), {
  ORDERS, isFollowList, CATEGORIES: Array(8).fill(''), Edge: { Top: 0 },
  posters: (kind, order, page, uid) => new Promise((resolve, reject) =>
    pending.push({ kind, order, page, uid, resolve, reject }))
});
const catalog = Object.assign(new Catalog(), {
  uid: 'u', kind: 0, order: 0, indexes: new Map(), getUIContext() {}, changed() { this.reset(); },
  positions: { save() {}, restore() {}, cancel() {} }, navigation: { scroller: { scrollEdge() {} } }
});
const flush = () => new Promise(resolve => setImmediate(resolve));
catalog.reset();
const original = catalog.listing;
catalog.order = 1;
catalog.filtersChanged();
pending[1].resolve({ list: [] });
catalog.order = 0;
catalog.filtersChanged();
assert.equal(catalog.listing, original);
assert.equal(pending.length, 2);
pending[0].resolve({ list: [{ season_id: 1 }], has_next: true });
await flush();
catalog.next();
assert.equal(pending[2].page, 2);
catalog.order = 1;
catalog.filtersChanged();
assert.equal(catalog.listing.more, false);
pending[2].reject(new Error('offline'));
await flush();
assert.equal(catalog.listing.error, '');
catalog.order = 0;
catalog.filtersChanged();
assert.equal(catalog.listing.error, 'offline');
catalog.next();
catalog.reset();
pending[3].resolve({ list: [{ season_id: 2 }] });
pending[4].resolve({ list: [{ season_id: 3 }] });
await flush();
assert.equal(catalog.listing.items[0].season_id, 3);
catalog.kind = 6;
catalog.filtersChanged();
catalog.order = 2;
catalog.filtersChanged();
assert.equal(pending.length, 6);
catalog.reloadLibrary();
assert.equal(pending.length, 7);
catalog.uid = 'other';
catalog.accountChanged();
assert.equal(catalog.indexes.size, 1);
assert.equal(pending[7].uid, 'other');
console.log('PASS series order, cached empties, failed pagination, refresh, follow and account invalidation');
