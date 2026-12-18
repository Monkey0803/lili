import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';

const read = name => readFileSync(new URL('../../entry/src/main/ets/' + name + '.ets', import.meta.url), 'utf8')
  .replace(/^import .*$/gm, '').replace(/^export /gm, '');
let request;
const { VideoInfo, Suggestions, chapters, publicLink } = runInNewContext(
  stripTypeScriptTypes([read('data/Bili'), read('player/VideoDetails').replace(/^@Observed$/gm, ''),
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
console.log('Video details checks passed');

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
