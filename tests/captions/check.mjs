import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';
import { setImmediate as settle } from 'node:timers/promises';

const read = name => readFileSync(new URL(name, import.meta.url), 'utf8');
const source = read('../../entry/src/main/ets/player/Captions.ets')
  .replace(/^import .*$/gm, '').replace(/^export /gm, '').replace(/^@Observed$/gm, '');
const requests = [];
const files = [];
const { Captions, readStyle, parseLocal, captionAt, frameWidth, frameHeight } = runInNewContext(
  stripTypeScriptTypes(source) + '\n({ Captions, readStyle, parseLocal, captionAt, frameWidth, frameHeight })',
  { call: path => new Promise(resolve => requests.push({path, resolve})),
    subtitleText: url => new Promise(resolve => files.push({url, resolve})) });
const zh = parseLocal(read('LiliTest-ZH.srt').replaceAll('\n', '\r\n'));
const en = parseLocal(read('LiliTest-EN.vtt'));
assert.equal(captionAt(zh, 60000), zh[1].content);
assert.equal(captionAt(en, 60000), en[0].content);
assert.equal(captionAt(en, 1440000), '');
assert.equal(captionAt(zh, -1), '');
assert.throws(() => parseLocal('bad'), /字幕/);
const player = new Captions();
player.reset(21, 33);
await player.select({id:'one', local:zh}, false);
await player.select({id:'two', local:en}, true);
player.tick(68705);
assert.equal(player.first, zh[1].content);
assert.equal(player.second, en[1].content);
player.offset = 9900;
player.tick(68705);
assert.equal(player.first, zh[0].content);
assert.equal(player.second, en[1].content);
player.shift(true, -500);
assert.equal(player.search('Part TWO', 100000)[0].start, 60500);
assert.equal(player.search('第二段', 100000)[0].start, 69900);
assert.equal(player.search('第二段', 69900).length, 0);
for (const hit of player.search('', 100000)) {
  player.tick(hit.start);
  assert.equal(hit.secondary ? player.second : player.first, hit.text);
}
player.offset = -500;
player.tick(59600);
assert.equal(player.first, zh[1].content);
player.reset(42, 51);
assert.equal(player.offset, 0);
assert.equal(player.secondaryOffset, 0);
assert.equal(player.first + player.second, '');
const old = player.discover();
player.reset(43, 52);
assert.equal(player.discovering, false);
const catalog = player.discover();
requests.shift().resolve({need_login_subtitle:true});
await old;
assert.equal(player.message, '正在获取字幕…');
assert.equal(player.discovering, true);
await player.discover(true);
assert.equal(requests.length, 1);
const req = requests.shift();
assert.equal(req.path, 'player/v2?aid=43&cid=52');
const listing = {subtitle:{subtitles:[
  {lan:'zh',lan_doc:'中文',subtitle_url:'//example/zh'},
  {lan:'en',lan_doc:'英语',subtitle_url:'//example/en'}
]}};
req.resolve(listing);
await catalog;
assert.equal(player.discovering, false);
const first = player.select(player.tracks[0], false);
const second = player.select(player.tracks[1], true);
files[1].resolve(JSON.stringify({body:en}));
files[0].resolve(JSON.stringify({body:zh}));
await Promise.all([first,second]);
player.tick(60000);
assert.equal(player.first, zh[1].content);
assert.equal(player.second, en[0].content);
player.shift(true, 500);
assert.equal(player.search('Part two', 100000)[0].start, 61500);
player.tick(61500);
assert.equal(player.second, en[1].content);
files.length = 0;
player.reset(44, 53);
requests.shift().resolve(listing);
await settle();
assert.deepEqual(files.map(f=>f.url), ['//example/zh','//example/en']);
await player.select(undefined, false);
files[0].resolve(JSON.stringify({body:zh}));
files[1].resolve(JSON.stringify({body:en}));
await settle();
player.tick(60000);
assert.equal(player.first, '');
assert.equal(player.second, en[0].content);
assert.equal(readStyle('{"size":200}').size, 17);
assert.equal(readStyle('{"size":22}').size, 22);
assert.equal(frameWidth(4, 360, 180), 240);
assert.equal(frameHeight(3, 320, 300), 180);
assert.equal(frameHeight(5, 240, 300), 240);
for (const mode of [0, 1, 2]) {
  assert.equal(frameWidth(mode, 360, 180), '100%');
  assert.equal(frameHeight(mode, 360, 180), '100%');
}
console.log('PASS SRT/VTT, dual tracks, seek, offset, online fixtures, stale requests, style and aspect ratios');

const automatic = new Captions();
automatic.autoSelect = true;
automatic.reset(21, 33);
const loaded = automatic.discover();
requests.shift().resolve({ subtitle: { subtitles: [...listing.subtitle.subtitles].reverse() } });
await loaded;
assert.equal(automatic.primary.id, 'zh');
await automatic.select(undefined, false);
automatic.reset(21, 34);
const next = automatic.discover();
requests.shift().resolve(listing);
await next;
assert.equal(automatic.primary.id, '');
console.log('PASS automatic subtitle preference and explicit off');

const dual = new Captions();
dual.tracks = [
  {id:'local-a', label:'同名字幕.srt', local:zh},
  {id:'local-b', label:'同名字幕.srt', local:en}
];
await dual.select(dual.tracks[0], false);
assert.deepEqual(dual.availableTracks(true), [dual.tracks[1]]);
await dual.select(dual.availableTracks(true)[0], true);
assert.equal(dual.secondary.id, 'local-b');
assert.deepEqual(dual.availableTracks(false), [dual.tracks[0]]);
await dual.select(dual.tracks[1], false);
assert.equal(dual.primary.id, 'local-a');
dual.shift(false, 20000);
assert.equal(dual.offset, 10000);
await dual.select(undefined, false);
assert.equal(dual.offset, 0);
assert.deepEqual(dual.availableTracks(true), dual.tracks);
await dual.select(undefined, true);
assert.deepEqual(dual.availableTracks(false), dual.tracks);
console.log('PASS same-name subtitle tracks, mutual exclusion and independent off');

const overlap = new Captions();
await overlap.select({ id:'same-time', local:[
  {from:0, to:0.3, content:'expired'},
  {from:0.75, to:2, content:'active'},
  {from:0.75, to:3, content:'parallel'},
  {from:3.125, to:4.5, content:'later'}
]},false);
overlap.shift(false,-1000);
assert.deepEqual([...overlap.search('',3000)].map(v=>v.start), [0,0,2125]);
for (const hit of overlap.search('',3000)) {
  overlap.tick(hit.start);
  assert.ok(overlap.first.includes(hit.text));
}
overlap.shift(false,0);
assert.equal(overlap.search('later',4000)[0].start,3125);
console.log('PASS clipped, simultaneous and millisecond cue times');
