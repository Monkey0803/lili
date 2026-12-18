// Run the ArkTS data layer with in-memory service doubles. No network or live credentials.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';

const read = name => readFileSync(new URL('../../entry/src/main/ets/account/' + name + '.ets', import.meta.url), 'utf8')
  .replace(/^import .*$/gm, '').replace(/^export /gm, '').replace(/^@Observed$/gm, '');
const storage = new Map();
let unavailable = false;
class Vault {
  async read(name) { return storage.get(name) ?? ''; }
  async save(name, value) {
    if (unavailable) throw new Error('unavailable');
    storage.set(name, value);
  }
  async remove(name) { storage.delete(name); }
}
let active = '';
let offline = false;
let invalid = false;
let mismatch = false;
const api = {
  Vault, setTimeout, clearTimeout, setInterval, clearInterval,
  useSession: cookie => { active = cookie; },
  requestApi: async (path, binary, cookie) => {
    assert.equal(path, 'web-interface/nav');
    if (offline) throw new Error('offline');
    const mid = mismatch ? 3 : cookie === 'SESSDATA=a' ? 1 : 2;
    return { result: JSON.stringify(invalid ? { code: -101 } :
      { code: 0, data: { isLogin: true, mid, uname: 'test' + mid } }) };
  }
};
const source = read('Passport') + '\n' + read('Accounts') + '\n;({ Accounts, loginCookie })';
const { Accounts, loginCookie } = runInNewContext(stripTypeScriptTypes(source, { mode: 'transform' }), api);
assert.equal(loginCookie('SESSDATA=a%2Cb; Path=/; HttpOnly, bili_jct=c; unwanted=no', ''), 'SESSDATA=a%2Cb; bili_jct=c');
assert.equal(loginCookie('', 'https://example.invalid/?DedeUserID=2&SESSDATA=b&Expires=12'), 'SESSDATA=b; DedeUserID=2');
assert.throws(() => loginCookie('other=x; bili_jct=c', ''));
assert.throws(() => loginCookie('SESSDATA=bad value', ''));
const a = new Accounts();
await a.restore();
assert.equal(active, '');
await a.accept('SESSDATA=a', a.epoch);
await a.accept('SESSDATA=b', a.epoch);
await a.accept('SESSDATA=b', a.epoch);
assert.equal(a.profiles.length, 2);
assert.equal(active, 'SESSDATA=b');
unavailable = true;
await a.choose('1');
assert.equal(active, 'SESSDATA=b');
unavailable = false;
offline = true;
const b = new Accounts();
await b.restore();
assert.equal(active, '');
assert.equal(b.profiles.length, 2);
offline = false;
await b.choose('1');
assert.equal(active, 'SESSDATA=a');
mismatch = true;
await b.choose('2');
assert.equal(active, 'SESSDATA=a');
assert.equal(storage.has('account.2'), false);
mismatch = false;
invalid = true;
await b.choose('1');
assert.equal(active, '');
assert.equal(storage.has('account.1'), false);
invalid = false;
const stale = b.accept('SESSDATA=a', b.epoch);
b.cancel();
await stale;
assert.equal(b.profiles.length, 0);
assert.equal(active, '');
console.log('PASS cookie filtering, callback URL, deduplication, failed write, offline recovery, UID mismatch, expired session, cancelled login');
