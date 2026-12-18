import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';

const read = file => readFileSync(new URL('../../entry/src/main/ets/' + file + '.ets', import.meta.url), 'utf8')
  .replace(/^import .*$/gm, '').replace(/^export /gm, '').replace(/^@Observed$/gm, '');
const requests = [];
const api = runInNewContext(stripTypeScriptTypes(read('player/Danmaku') + '\n' + read('data/Form')) +
  '\n({styleFrom, arrange, Composer, authenticatedForm})', {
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
