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
const renewal = read('Renewal').replace(/async function correspondence[\s\S]*?\n}/,
  "async function correspondence() { return 'correspond/1/test'; }");
const source = renewal + '\n' + read('Passport') + '\n' + read('Accounts') + '\n;({ Accounts, loginCookie, poll, renew })';
const { Accounts, loginCookie, poll, renew } = runInNewContext(stripTypeScriptTypes(source, { mode: 'transform' }), api);
assert.equal(loginCookie('SESSDATA=a%2Cb; Path=/; HttpOnly, bili_jct=c; unwanted=no', ''), 'SESSDATA=a%2Cb; bili_jct=c');
assert.equal(loginCookie('', 'https://example.invalid/?DedeUserID=2&SESSDATA=b&Expires=12'), 'SESSDATA=b; DedeUserID=2');
assert.throws(() => loginCookie('other=x; bili_jct=c', ''));
assert.throws(() => loginCookie('SESSDATA=bad value', ''));
assert.equal(loginCookie('SESSDATA=a%2Cb*12; Path=/', ''), 'SESSDATA=a%2Cb*12');
assert.equal(loginCookie('', 'https://example.invalid/?SESSDATA=a*b&bili_jct=c'), 'SESSDATA=a*b; bili_jct=c');
api.requestQr = async () => ({result: JSON.stringify({code: 0, data: {code: 0}})});
const missing = new Accounts();
await missing.check('test', missing.epoch, 0);
assert.match(missing.message, /有效会话/);
assert.equal(missing.timer, -1);
api.requestQr = async () => ({
  result: JSON.stringify({code: 0, data: {code: 0, url: 'https://example.invalid/?bili_jct=csrf#fragment'}}),
  header: {'set-cookie': ['other=value; Path=/', 'SESSDATA=abc,123,x*!:; Secure']}
});
assert.equal((await poll('test')).cookie, 'SESSDATA=abc%2C123%2Cx*!:; bili_jct=csrf');
assert.throws(() => loginCookie('', 'https://example.invalid/?SESSDATA=bad\r\nInjected:value'));
assert.throws(() => loginCookie('SESSDATA="bad"', ''));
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

// SMS shares the QR account index, never persists WebView cookies unrelated to the session.
storage.clear();
const sms = new Accounts();
await sms.restore();
const raw = 'SESSDATA=b; bili_jct=csrf; unrelated=ignored';
await sms.finishSms(raw);
assert.equal(sms.current, '');
sms.startSms();
assert.equal(sms.sms, true);
assert.equal(sms.scanning, false);
await sms.finishSms('SESSDATA=b');
assert.equal(active, '');
const cancelled = sms.finishSms(raw);
sms.cancel();
await cancelled;
assert.equal(storage.size, 0);
assert.equal(sms.busy, false);
sms.startSms();
await Promise.all([sms.finishSms(raw), sms.finishSms(raw)]);
assert.equal(active, 'SESSDATA=b; bili_jct=csrf');
assert.equal(sms.current, '2');
assert.equal(sms.sms, false);
assert.equal(sms.message, '登录成功');
assert.equal(sms.profiles.length, 1);
assert.ok(!storage.get('account.2').includes('unrelated'));
const restart = new Accounts();
await restart.restore();
assert.equal(restart.current, '2');
restart.startSms();
await restart.finishSms(raw);
assert.equal(restart.profiles.length, 1);
await restart.accept('SESSDATA=a', restart.epoch);
assert.equal(restart.profiles.length, 2);
restart.startSms();
invalid = true;
await restart.finishSms(raw);
assert.equal(restart.current, '1');
assert.equal(restart.busy, false);
assert.equal(restart.sms, false);
invalid = false;
await restart.choose('2');
assert.equal(restart.current, '2');
console.log('PASS SMS session filtering, cancellation, duplicate completion, restart, QR coexistence and validation failure');

const calls = [];
let deferred = true;
let needRefresh = true;
api.passportRequest = async (path, cookie, fields) => {
  calls.push(path);
  const json = data => ({ result: JSON.stringify({ code: 0, data }) });
  if (path === 'cookie/info') return json({ refresh: needRefresh });
  if (path === 'correspond/1/test') return { result: '<div id="1-name">challenge</div>' };
  if (path === 'cookie/refresh') {
    assert.equal(fields.refresh_token, 'old');
    assert.equal(fields.refresh_csrf, 'challenge');
    return { ...json({ refresh_token: 'new' }), header: { 'Set-Cookie': ['SESSDATA=new', 'bili_jct=new'] } };
  }
  assert.equal(path, 'confirm/refresh');
  assert.equal(cookie, 'SESSDATA=new; bili_jct=new');
  assert.equal(fields.refresh_token, 'old');
  assert.equal(JSON.parse(storage.get('account.2')).pending, 'old');
  if (deferred) throw Error('offline');
  return json({});
};
await restart.accept('SESSDATA=b; bili_jct=old', restart.epoch, 'old');
assert.equal(active, 'SESSDATA=new; bili_jct=new');
assert.equal(JSON.parse(storage.get('account.2')).pending, 'old');
deferred = false;
const recovered = new Accounts();
await recovered.restore();
assert.equal(JSON.parse(storage.get('account.2')).pending, undefined);
assert.equal(JSON.parse(storage.get('account.2')).refreshToken, 'new');
await recovered.resume(true);
assert.deepEqual(calls, ['cookie/info', 'correspond/1/test', 'cookie/refresh', 'confirm/refresh', 'confirm/refresh']);
offline = true;
await recovered.resume(true);
assert.equal(recovered.current, '2');
offline = false;
invalid = true;
let removed = false;
recovered.removed = () => { removed = true; };
await recovered.resume(true);
assert.ok(recovered.expired);
assert.equal(removed, false);
assert.equal(active, '');
assert.ok(storage.has('account.1'));
assert.ok(!storage.has('account.2'));
invalid = false;
needRefresh = false;
await recovered.accept('SESSDATA=b; bili_jct=ok', recovered.epoch, 'fresh');
assert.equal(recovered.expired, false);
assert.equal(recovered.current, '2');
assert.equal(calls.length, 6);
assert.equal(calls.at(-1), 'cookie/info');
assert.ok(JSON.parse(storage.get('account.2')).checkedAt);
console.log('PASS renewal, interrupted confirmation, daily check, temporary outage, expiry and re-login');

// A rejected or unsaved replacement must never invalidate the working session.
const old = { cookie: 'SESSDATA=b; bili_jct=old', refreshToken: 'old', profile: { uid: '2' } };
needRefresh = true;
calls.length = 0;
mismatch = true;
let saves = 0;
await assert.rejects(renew(old, async () => { saves++; }), /身份不匹配/);
assert.equal(saves, 0);
mismatch = false;
await assert.rejects(renew(old, async () => { throw Error('vault unavailable'); }), /vault unavailable/);
assert.ok(!calls.includes('confirm/refresh'));
assert.equal(old.cookie, 'SESSDATA=b; bili_jct=old');
console.log('PASS foreign UID and storage failure before confirmation');

// A fresh SMS session must never inherit a previous login's refresh token.
storage.clear();
calls.length = 0;
needRefresh = false;
const smsRenewal = new Accounts();
await smsRenewal.restore();
smsRenewal.startSms();
await smsRenewal.finishSms(raw, 'sms-token');
assert.deepEqual(calls, ['cookie/info']);
assert.equal(smsRenewal.renewal, '已启用自动续期');
const smsRestart = new Accounts();
await smsRestart.restore();
assert.equal(smsRestart.renewal, '已启用自动续期');
assert.equal(JSON.parse(storage.get('account.2')).refreshToken, 'sms-token');
smsRestart.startSms();
await smsRestart.finishSms(raw);
assert.match(smsRestart.renewal, /无续期凭据/);
assert.ok(!JSON.parse(storage.get('account.2')).refreshToken);
assert.deepEqual(calls, ['cookie/info']);
console.log('PASS SMS renewal with and without a refresh token, persistence and token replacement');

// Exercise the ArkWeb completion path with a synthetic document and no real credentials.
const view = read('SmsLogin');
const methods = view.slice(view.indexOf('  private async refreshToken'), view.indexOf('  build()', view.indexOf('  private async refreshToken')));
let site = 'https://passport.bilibili.com';
let documentOrigin = site;
let field = 'synthetic_refresh_123456';
let reads = 0;
const completions = [];
const PassportView = runInNewContext(stripTypeScriptTypes(
  'class View {\n' + methods + '\n}\n;View', { mode: 'transform' }), {
    WEB: 'https://www.bilibili.com/', API: 'https://api.bilibili.com/',
    webview: { WebCookieManager: { fetchCookie: async () => raw } }
  });
const login = new PassportView();
login.active = true;
login.accounts = { finishSms: async (cookie, token = "") => completions.push(token) };
login.controller = {
  getUrl: () => site + '/',
  runJavaScript: async script => JSON.stringify(runInNewContext(script, {
    location: { origin: documentOrigin },
    localStorage: { getItem: key => { assert.equal(key, 'ac_time_value'); reads++; return field; } }
  }))
};
await login.check();
site = 'https://www.bilibili.com';
await login.check();
assert.equal(reads, 0);
assert.equal(completions.length, 0);
documentOrigin = site;
await Promise.all([login.check(), login.check()]);
assert.deepEqual(completions, [field]);
field = null;
await login.check();
login.mobile = true;
await login.check();
assert.deepEqual(completions.slice(1), ['', '']);
assert.equal(reads, 2);
console.log('PASS official SMS origin transition, concurrent checks, missing token and mobile fallback');

// The first submission can set both cookies without navigating away from passport.
login.mobile = false;
login.received = false;
site = documentOrigin = 'https://passport.bilibili.com';
let navigations = 0;
login.controller.loadUrl = url => {
  assert.equal(url, 'https://www.bilibili.com/');
  navigations++;
};
await login.check();
assert.equal(login.received, true);
assert.equal(completions.length, 3);
assert.equal(navigations, 0);
login.continueLogin();
assert.equal(navigations, 1);
assert.equal(completions.length, 3);
await login.check(true);
assert.deepEqual(completions.slice(3), ['']);
login.active = false;
await login.check(true);
assert.equal(completions.length, 4);
console.log('PASS pending web session, explicit navigation, cookie-only recovery and cancellation');

// The verification dialog lives outside .login_wp and must share the phone viewport.
const select = view.slice(view.indexOf('  private async selectSms'), view.indexOf('  private async refreshToken'));
const Layout = runInNewContext(stripTypeScriptTypes('class Layout {\n' + select + '\n}\n;Layout', {mode: 'transform'}));
const layout = new Layout();
const added = [];
const tab = { classList: { contains: () => false }, click: () => {} };
const page = { origin: 'https://passport.bilibili.com', pathname: '/login' };
layout.controller = { runJavaScript: async script => runInNewContext(script, {
  location: page,
  document: {
    querySelector: selector => selector.includes('.tabs_wp') ? tab : null,
    createElement: name => ({ tag: name }),
    head: { appendChild: node => added.push(node) }
  }
}) };
await layout.selectSms();
assert.equal(added[0].name, 'viewport');
assert.match(added[0].content, /width=device-width/);
assert.doesNotMatch(added[0].content, /user-scalable=no/);
assert.doesNotMatch(added[1].textContent, /zoom:/);
page.origin = 'https://www.bilibili.com';
await layout.selectSms();
assert.equal(added.length, 2);
console.log('PASS login document viewport, pinch zoom and origin guard');

// A blocked redirect after SMS approval resumes once at the fixed official origin.
login.active = true;
login.continuing = false;
login.received = false;
login.redirectBlocked = true;
await login.check();
await login.check();
assert.equal(navigations, 2);
assert.equal(completions.length, 4);
site = documentOrigin = 'https://www.bilibili.com';
field = 'synthetic_renewal_token';
await login.check();
assert.deepEqual(completions.slice(4), [field]);
console.log('PASS automatic recovery after a rejected navigation, no duplicate navigation');
