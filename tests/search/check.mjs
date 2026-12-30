import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';
import { setImmediate as settle } from 'node:timers/promises';

const read = name => readFileSync(new URL('../../entry/src/main/ets/' + name + '.ets', import.meta.url), 'utf8')
  .replace(/^import .*$/gm, '').replace(/^export /gm, '').replace(/^@Observed$/gm, '');
const storage = new Map();
const requests = [];
const env = {
  preferences: { getPreferencesSync: () => ({
    getSync: (k, d) => storage.get(k) ?? d,
    getAllSync: () => Object.fromEntries(storage),
    putSync: (k, v) => storage.set(k, v),
    deleteSync: k => storage.delete(k),
    flush: async () => {}
  }) },
  count: String, clearTimeout, setTimeout,
  call: path => new Promise(resolve => requests.push({ path, resolve }))
};
const files = ['data/CoverUrl', 'data/PreferenceStore', 'data/WatchHistory', 'data/UserPreferences', 'data/Recent', 'search/Query', 'search/Discovery', 'search/Lookup'];
const { Recent, Discovery, Query, Hit, TYPES } = runInNewContext(stripTypeScriptTypes(files.map(read).join('\n')) +
  '\n({ Recent, Discovery, Query, Hit, TYPES })', env);
assert.equal(new Query(1).hasFilters(), false);
assert.equal(new Query(0, 1).hasFilters(), true);
assert.equal(new Query(1, 0, 2).hasFilters(), true);
assert.equal(new Query(0, 0, 0, 3).hasFilters(), true);
const db = new Recent();
db.init({});
const d = new Discovery();
d.bind(db, '');
d.remember('   ');
d.remember(' Rust ');
d.remember('rust');
assert.equal(d.history.length, 1);
d.bind(db, '100');
for (let i = 0; i < 24; i++) d.remember('test' + i);
assert.equal(d.history.length, 20);
assert.equal(d.history[0], 'test23');
d.remove('test23');
assert.equal(db.terms('100').length, 19);
d.bind(db, '101');
assert.equal(d.history.length, 0);
d.remember('hidden');
db.clear('101');
assert.equal(db.terms('101').length, 0);
d.bind(db, '100');
d.remove('');
assert.equal(db.terms('100').length, 0);
assert.equal(db.terms('')[0], 'rust');
d.input('');
requests[0].resolve({ top_list: [{keyword:'A'}], list:[{keyword:'A'}, {show_name:'B'}] });
await settle();
assert.equal(d.hot.join(','), 'A,B');
d.input('a');
d.input('ab');
await new Promise(resolve => setTimeout(resolve, 310));
assert.equal(requests.length, 2);
assert.match(requests[1].path, /term=ab&/);
d.input('abc');
await new Promise(resolve => setTimeout(resolve, 310));
requests[2].resolve({result:{tag:[{term:'new'}]}});
requests[1].resolve({result:{tag:[{term:'old'}]}});
await settle();
assert.equal(d.hints.join(), 'new');
d.close();
assert.equal(d.hints.length + d.hot.length, 0);
const path = new Query(0, 2, 3, 5).path('A+B & 中文', 2);
assert.equal(new URLSearchParams(path.split('?')[1]).get('keyword'), 'A+B & 中文');
assert.match(path, /page=2&order=pubdate&duration=3&tids=36/);
assert.match(new Query(1, 2, 1).path('x', 1), /order=fans&order_sort=1&user_type=1/);
assert.equal(TYPES.join(','), '视频,用户,专栏,番剧,影视');
const categories = ['video', 'bili_user', 'article', 'media_bangumi', 'media_ft'];
categories.forEach((name, index) => {
  assert.equal(new URLSearchParams(new Query(index).path('x', 1).split('?')[1]).get('search_type'), name);
});
assert.match(new Query(2, 3).path('x', 1), /order=attention/);
assert.equal(new Hit({ id: 234 }, 2).link, 'https://www.bilibili.com/read/cv234');
assert.doesNotMatch(new Query(3, 1, 3, 2).path('x', 1), /order|duration|tids/);
assert.equal(new Hit({ mid: 77, uname: '<em>Rust</em>' }, 1).title, 'Rust');
for (const kind of [3, 4]) { assert.equal(new Hit({ season_id: 123 }, kind).season, true); }
console.log('PASS history isolation, removal, limit, debounce, stale responses, encoding, filters, category links');

d.bind(db, 'private');
d.remember('existing');
db.setSetting('private', 'searchLog', false);
db.setSetting('private', 'suggest', false);
const before = requests.length;
d.input('unsubmitted');
d.remember('secret');
await new Promise(resolve => setTimeout(resolve, 320));
assert.equal(requests.length, before);
assert.equal(d.pending, false);
assert.equal(d.history.join(), 'existing');
assert.equal(db.terms('private').join(), 'existing');
d.remove('');
assert.equal(db.terms('private').length, 0);
db.clear('private');
assert.equal(db.setting('private', 'suggest', true), true);
console.log('PASS search logging, suggestion opt-out and clear while disabled');

// Exercise the destination's actual switching code with a mounted video source.
const index = read('pages/Index');
const routing = index.slice(index.indexOf('  private clearResults('), index.indexOf('  private openSeries('));
const calls = [];
const { SearchPage, Feed, Load } = runInNewContext(stripTypeScriptTypes(
  read('search/ContentLink') + '\n' + read('ui/Pagination') + '\n' + read('data/Feed') + '\nclass SearchPage {\n' + routing +
  '}\n({ SearchPage, Feed, Load })', { mode: 'transform' }), {
  $r: key => key, huiExtent: (_, key) => ({ 'app.float.hui_tap_target_size': 48, 'app.float.hui_space_s': 8 })[key],
  Query, FeedTab: { Search: 4 }, CHANNELS: [{ id: 0 }], Edge: { Top: 0 },
  browse: (_section, keyword, _rid, page) => new Promise(resolve => calls.push({ keyword, page, resolve })),
  lookup: (keyword, page, q) => new Promise(resolve => calls.push({ keyword, page, q, resolve }))
});
const restoredInsets = [];
const searchPage = Object.assign(new SearchPage(), {
  results: new Feed(), searches: new Map(), discovery: { close() {} },
  getUIContext: () => ({ getFocusController: () => ({ clearFocus() {} }) }),
  titleInset: () => 80, searchScroll: { scrollEdge() {} },
  searchPositions: { save() {}, restore(_ui, _scroll, _pagination, inset) { restoredInsets.push(inset); }, cancel() {}, reset() {} }
});
const videoSource = searchPage.results.source;
searchPage.search('music');
assert.equal(searchPage.results.source, videoSource);
searchPage.search('music', new Query(1));
searchPage.search('music', new Query(1, 2));
searchPage.search('music', new Query(0));
assert.deepEqual(restoredInsets, [136]);
assert.equal(calls.length, 3);
calls[0].resolve({ videos: [{ bvid: 'v' }], hasMore: true });
calls[2].resolve({ rows: [], more: false });
calls[1].resolve({ rows: [{ id: 'old' }], more: true });
await settle();
assert.equal(videoSource.totalCount(), 1);
searchPage.results.load(Load.More);
assert.equal(calls[3].page, 2);
searchPage.search('music', new Query(1));
assert.equal(searchPage.results.filters.order, 2);
assert.equal(searchPage.results.size, 0);
assert.equal(calls.length, 4);
searchPage.search('music');
assert.equal(searchPage.searches.size, 1);
calls[3].resolve({ videos: [{ bvid: 'late' }], hasMore: false });
calls[4].resolve({ videos: [{ bvid: 'new' }], hasMore: false });
await settle();
assert.equal(searchPage.results.source.getData(0).bvid, 'new');
searchPage.search('other');
assert.equal(searchPage.results.size, 0);
searchPage.clearResults();
calls[5].resolve({ videos: [{ bvid: 'stale' }], hasMore: false });
await settle();
assert.equal(searchPage.results.size, 0);
assert.equal(searchPage.searches.size, 0);
let topCalls = 0;
let offset = 0;
searchPage.searchScroll = { currentOffset: () => ({ yOffset: offset }), scrollEdge: () => topCalls++ };
searchPage.toggleSearchFilters();
assert.equal(topCalls, 1);
for (const kind of [0, 1, 2, 3, 4]) {
  searchPage.results.filters = new Query(kind);
  assert.equal(searchPage.searchInset(), kind < 3 ? 184 : 136);
}
searchPage.results.filters = new Query();
offset = 500;
searchPage.toggleSearchFilters();
assert.equal(searchPage.searchInset(), 136);
searchPage.toggleSearchFilters();
assert.equal(topCalls, 1);
searchPage.clearResults();
assert.equal(searchPage.searchExpanded, false);
console.log('PASS search category filters, empty results, stale queries, pagination and submit reset');

const coverUrl = runInNewContext(stripTypeScriptTypes(read('data/CoverUrl')) + '\ncoverUrl');
assert.equal(coverUrl('//cdn/a'), 'https://cdn/a');
assert.equal(coverUrl('http://cdn/a'), 'https://cdn/a');
assert.equal(coverUrl('https://cdn/a'), 'https://cdn/a');
assert.equal(coverUrl('http://cdn/a?url=http://nested'), 'https://cdn/a?url=http://nested');

const { contentLink, linkInbox, resolveLink, Article } = runInNewContext(stripTypeScriptTypes(
  ['search/ContentLink','data/CoverUrl','search/Query','article/Article'].map(read).join('\n')) +
  '\n({contentLink, linkInbox, resolveLink, Article})', { shortTarget: async () => 'https://evil.example/video/BV1ZnCyzUEUg' });
assert.equal(contentLink('普通关键词'), undefined);
assert.equal(contentLink('https://www.bilibili.com.evil.org/video/BV1ZnCyzUEUg'), undefined);
assert.equal(contentLink('https://space.bilibili.com/123').kind, 'uid');
assert.equal(contentLink('https://t.bilibili.com/9876543210123456789').id, '9876543210123456789');
assert.equal(contentLink('uid:123').id, '123');
assert.equal(contentLink('AV42').kind, 'av');
assert.equal(contentLink('https://www.bilibili.com/read/cv345').kind, 'cv');
assert.equal(contentLink('【分享】 https://www.bilibili.com/video/BV1ZnCyzUEUg?p=3&t=47').part, 3);
assert.equal(contentLink('https://www.bilibili.com/video/BV1ZnCyzUEUg?p=3&t=47').seconds, 47);
await assert.rejects(resolveLink(contentLink('https://b23.tv/abc')));
const opened = [];
linkInbox.accept('av123');
linkInbox.listener = v => opened.push(v);
linkInbox.consume();
linkInbox.consume();
linkInbox.accept('ss456');
linkInbox.acceptShare(['分享给你', '', 'https://SPACE.bilibili.com/123', 'av456']);
linkInbox.acceptShare(['无链接']);
assert.deepEqual(opened,['av123','ss456','https://SPACE.bilibili.com/123']);
const article = new Article();
article.parse({title:'文章',content:'<p>开头</p><img src="//i0.hdslb.com/a.jpg"><script>alert(1)</script><img src="file:///b"><p>结尾</p>'});
assert.deepEqual(Array.from(article.blocks, b => b.image || b.text), ['开头','https://i0.hdslb.com/a.jpg','结尾']);
const opus = new Article();
opus.parse({title:'图文', opus:{content:{paragraphs:[{heading:{nodes:[{word:{words:'标题'}}]}},{pic:{pics:[{url:'//i0.hdslb.com/a.jpg',live_url:'//i0.hdslb.com/a.mp4'}]}}]}}});
assert.equal(opus.blocks[0].heading,true);
assert.equal(opus.blocks[1].motion,'https://i0.hdslb.com/a.mp4');
console.log('PASS direct links, allowed hosts, cold and hot dispatch, article text and live photos');

const { DirectRoute, resumePoint } = runInNewContext(stripTypeScriptTypes(
  read('pages/DirectRoute') + '\n' + read('player/WatchProgress')) + '\n({DirectRoute, resumePoint})',
  { resolveLink, pgc: async () => ({seasonId:5, parts:[{epId:41,cid:71},{epId:42,cid:72}]}), toVideo: data => data,
    detail: async bvid => ({bvid,parts:[{cid:1},{cid:2}]}) });
const episode = new DirectRoute();
await episode.resolve(contentLink('https://www.bilibili.com/bangumi/play/ep42?t=47'));
assert.equal(episode.target.cid,72);
assert.equal(episode.target.bvid,'ep42');
assert.equal(episode.target.seasonId,5);
assert.equal(resumePoint(episode.info,false,episode.target.cid,0,()=>[],episode.target.explicitSeconds).position,47000);
const atZero = new DirectRoute();
await atZero.resolve(contentLink('https://www.bilibili.com/video/BV1ZnCyzUEUg?t=0'));
assert.equal(resumePoint(atZero.info,true,0,0,()=>{throw Error('unexpected resume')},atZero.target.explicitSeconds).position,0);
assert.equal(contentLink('https://www.bilibili.com/video/BV1ZnCyzUEUg').seconds,undefined);
assert.equal(contentLink('https://www.bilibili.com/read/readlist/rl23').kind,'volume');
console.log('PASS direct episode identity and explicit timestamps override resume policy');

const homeTabs = { Recommend: 0, Popular: 1, Ranking: 2, Weekly: 3, Classics: 4, Desktop: 5, Channel: 6, Search: 7 };
const { Feed: HomeFeed } = runInNewContext(stripTypeScriptTypes(
  read('ui/Pagination') + '\n' + read('data/Feed') + '\n({Feed})', { mode:'transform' }), {
  Query, FeedTab:homeTabs, CHANNELS:[{id:1008}],
  browse:async (section, _q, _rid, page) => ({
    videos:[{bvid:'shared'},{bvid:section + '-' + page}],hasMore:true,fallback:false
  })
});
const home = new HomeFeed();
home.select(homeTabs.Recommend,0,'',0);
await settle();
home.select(homeTabs.Weekly,0,'',74);
await settle();
home.select(homeTabs.Desktop,0,'',143);
await settle();
home.dismiss('shared');
assert.equal(home.size,1);
assert.equal(home.select(homeTabs.Recommend,0,'',33),74);
assert.equal(home.size,1);
assert.equal(home.select(homeTabs.Weekly,0,'',74),143);
assert.equal(home.size,2);
assert.equal(home.select(homeTabs.Desktop,0,'',143),33);
home.clearAccount();
home.select(homeTabs.Recommend,0,'',0);
await settle();
assert.equal(home.size,2);
console.log('PASS feed offsets, recommendation-only dismissal and account reset');

let shortReply = {statusCode:302,headers:{location:'https://www.bilibili.com/video/BV1ZnCyzUEUg?t=37'}};
let closed = 0;
const shortTransport = read('data/Transport').split('async function shortTarget(')[1].split('\n}')[0];
const shortRoute = runInNewContext(stripTypeScriptTypes(
  'async function shortTarget(' + shortTransport + '\n}\n' + read('search/ContentLink')) + '\nresolveLink', {
  AGENT:'Lili', rcp:{createSession(config) {
    assert.equal(config.requestConfiguration.transfer.autoRedirect,false);
    assert.equal(config.headers.Cookie,undefined);
    return {get:async () => shortReply,close:() => { closed++; }};
  }}
});
const short = contentLink('https://b23.tv/BV1ZnCyzUEUg');
assert.equal((await shortRoute(short)).seconds,37);
shortReply = {statusCode:302,headers:{Location:'https://evil.example/'}};
await assert.rejects(shortRoute(short));
shortReply = {statusCode:200,headers:{location:'https://www.bilibili.com/video/BV1ZnCyzUEUg'}};
await assert.rejects(shortRoute(short));
assert.equal(closed,3);
console.log('PASS anonymous single-hop redirect, status and destination validation, session close');
