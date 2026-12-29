import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';

const read = file => readFileSync(new URL('../../entry/src/main/ets/' + file + '.ets', import.meta.url), 'utf8')
  .replace(/^import .*$/gm, '').replace(/^export /gm, '').replace(/^@Observed$/gm, '');
const requests = [];
const api = runInNewContext(stripTypeScriptTypes(read('player/Danmaku') + '\n' + read('data/Form')) +
  '\n({styleFrom, arrange, Composer, authenticatedForm, resetDisplay, ownsLine, interact})', {
    call: (path, fields) => new Promise((resolve, reject) => requests.push({ path, fields, resolve, reject }))
  });

const style = api.styleFrom('{');
assert.equal(style.size, 16);
assert.equal(api.styleFrom('{"speed":0}').speed, 100);
const lines = ['intro BAD', 'good', '屏蔽词', 'last'].map((text, i) =>
  ({ text, at: i === 3 ? 800 : 0, color: '#123456' }));
const names = () => api.arrange(lines, 120, style, () => 80).map(c => c.text).join(',');
assert.equal(names(), 'intro BAD,good,屏蔽词');
style.blocked = ['bad', '屏蔽'];
style.area = 20;
assert.equal(names(), 'good');
style.speed = 200;
assert.equal(names(), 'good,last');
style.speed = 100;
style.area = 40;
assert.equal(names(), 'good,last');
style.size = 28;
assert.equal(names(), 'good');
style.color = '#56D8FF';
style.small = true;
assert.equal(JSON.stringify(api.styleFrom(JSON.stringify(style))), JSON.stringify(style));

const composer = new api.Composer();
composer.target(40, 51, 4234.9);
composer.draft = ' A + 中文& ';
composer.target(40, 51, 9000);
assert.equal(await composer.send('', style), false);
assert.equal(requests.length, 0);
const first = composer.send('12', style);
assert.equal(await composer.send('12', style), false);
assert.equal(requests.length, 1);
const req = requests.shift();
assert.equal(req.path, 'v2/dm/post');
const form = new URLSearchParams(api.authenticatedForm('bili_jct=mock', req.fields));
for (const [name, value] of Object.entries({ aid: '40', oid: '51', progress: '4234', fontsize: '18',
  color: String(0x56D8FF), csrf: 'mock', msg: 'A + 中文&', mode: '1', type: '1' })) {
  assert.equal(form.get(name), value);
}
req.reject(new Error('failed'));
assert.equal(await first, false);
assert.equal(composer.draft.trim(), 'A + 中文&');
assert.equal(composer.busy, false);
const retry = composer.send('12', style);
requests.shift().resolve({ dmid_str: '123' });
assert.equal(await retry, true);
assert.equal(composer.draft, '');
composer.draft = 'old';
const old = composer.send('12', style);
composer.reset();
composer.target(41, 52, 0);
composer.draft = 'new';
requests.shift().resolve({ dmid: 20 });
assert.equal(await old, false);
assert.equal(composer.draft, 'new');
console.log('PASS danmaku layout, blocking, speed, style, timestamps, encoding, guest, send lock, retry and stale responses');

const rules = api.styleFrom(JSON.stringify({ merge: true, level: 5, protect: true, blocked: ['skip'],
  patterns: ['[', '^(a+)+$', '^ad[0-9]+'] }));
assert.equal(rules.patterns.join(), '^ad[0-9]+');
assert.equal(api.resetDisplay(rules).level, 5);
assert.equal(JSON.stringify(api.styleFrom(JSON.stringify(rules))), JSON.stringify(rules));
const sample = ['skip', 'Ad900', 'keep', 'KEEP', 'low', 'move', 'keep'].map((text, i) =>
  ({ text, at: i === 6 ? 8000 : i, level: i === 4 ? 4 : 5, color: '#FFFFFF', motion: i === 5 ? {} : undefined }));
assert.equal(api.arrange(sample, 200, rules, () => 50).map(v => v.text).join(), 'keep ×2,move,keep');
rules.advanced = false;
assert.equal(api.arrange(sample, 200, rules, () => 50).length, 2);
const own = { id: '9007199254740993', sender: 'cbf43926' };
assert.equal(api.ownsLine('123456789', own), true);
await assert.rejects(api.interact('撤回', '987', 123, own, 0), /无权/);
await assert.rejects(api.interact('点赞', '', 123, own, 0), /登录/);
assert.equal(requests.length, 0);
const recall = api.interact('撤回', '123456789', 123, own, 0);
const recallReq = requests.shift();
assert.equal(recallReq.fields.dmid, own.id);
recallReq.resolve({});
await recall;
const report = api.interact('举报', '987', 123, own, 6);
requests.shift().resolve({ block: -4 });
await assert.rejects(report, /举报未成功/);

const segments = [];
const { Barrage } = runInNewContext(stripTypeScriptTypes(read('player/Danmaku') + '\n' + read('player/Barrage')) +
  '\n({Barrage})', {
    segment: () => new Promise(resolve => segments.push(resolve)),
    CanvasRenderingContext2D: class { width = 400; height = 200; measureText() { return { width: 30 }; } },
    RenderingContextSettings: class {}, PortraitMask: class { clear() {} }, core: { clock: ms => ms }
  });
const barrage = new Barrage();
barrage.ensure(1, 0);
barrage.reset();
barrage.ensure(2, 0);
segments.pop()([{ id: '2', at: 0, text: 'new' }]);
segments.pop()([{ id: '1', at: 0, text: 'old' }]);
await new Promise(resolve => setImmediate(resolve));
assert.equal(barrage.page.rows.map(row => row.text).join(), 'new');
barrage.remove('2');
assert.equal(barrage.page.rows.length, 0);
console.log('PASS local danmaku filters, merged widths, advanced mode, sender permissions, stale segments');

const drawn = [];
Object.assign(barrage.canvas, {
  clearRect() { drawn.length = 0; }, fillText(text) { drawn.push(text); },
  save() {}, translate() {}, rotate() {}, restore() {}, strokeText() {}
});
const animation = { duration: 30000, movement: 1000, delay: 0, rotation: 0,
  x: 0, y: 0, endX: 1, endY: 1, from: 1, to: 0 };
barrage.reset();
barrage.ensure(3, 359000);
segments.pop()([{ at: 330000, text: 'expired', motion: animation },
  { at: 359000, text: 'crossing', motion: animation }]);
await new Promise(resolve => setImmediate(resolve));
barrage.render(3, 360000, true, true, 1);
assert.deepEqual(drawn, ['crossing']);
segments.pop()([]);
await new Promise(resolve => setImmediate(resolve));
assert.equal(barrage.page.rows.length, 0);
barrage.render(3, 388999, true, true, 1);
assert.deepEqual(drawn, ['crossing']);
barrage.render(3, 389000, true, true, 1);
assert.deepEqual(drawn, []);
barrage.reset();
barrage.render(4, 360000, true, true, 1);
assert.deepEqual(drawn, []);
console.log('PASS advanced comments survive segment loading, expire on time and reset across videos');
