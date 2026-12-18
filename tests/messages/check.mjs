// Run actual ArkTS service and page state with scripted responses and no network.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';
import { setImmediate as settle } from 'node:timers/promises';

const read = name => readFileSync(new URL('../../entry/src/main/ets/' + name + '.ets', import.meta.url), 'utf8')
  .replace(/^import .*$/gm, '').replace(/^export /gm, '').replace(/^@Observed$/gm, '');
let response;
const requests = [];
const env = {
  json: { parse: JSON.parse, BigIntMode: { PARSE_AS_BIGINT: 1 } },
  util: { generateRandomUUID: () => 'test-id' },
  signedQuery: async params => new URLSearchParams(params).toString(),
  messageRequest: async (path, fields) => {
    requests.push({ path, fields });
    return JSON.stringify({ code: 0, data: await response });
  }
};
const { Inbox, Message, authenticatedForm } = runInNewContext(stripTypeScriptTypes(
  ['data/Form', 'messages/Service', 'messages/Inbox'].map(read).join('\n')) +
  '\n({ Inbox, Message, authenticatedForm })', env);
const inbox = new Inbox();
inbox.reset();
await inbox.load();
assert.equal(requests.length, 0);
inbox.uid = '11';
const id = '9999999999999999999';
const reply = { id, item: { source_content: 'test', uri: 'https://www.bilibili.com/video/av123' } };
response = { items: [reply], cursor: { id, time: 7, is_end: false } };
inbox.enter(0);
await settle();
assert.equal(inbox.rows[0].video, 'av123');
await inbox.load(true);
assert.match(requests.at(-1).path, /id=9999999999999999999&reply_time=7/);
assert.equal(inbox.rows.length, 1);
assert.equal(inbox.next, '');
response = { latest: { items: [reply] }, total: { items: [reply] } };
inbox.enter(2);
await settle();
assert.equal(inbox.rows.length, 1);
const peer = new Message();
peer.uid = '55';
peer.title = 'Example';
response = { messages: [{ msg_key: '33', sender_uid: 55, msg_type: 2, content: '{"url":"https://example.org/x"}' }] };
inbox.enter(4, peer);
await settle();
assert.equal(inbox.rows[0].image, '');
response = { msg_key: id };
inbox.draft = '你好 & +';
await Promise.all([inbox.send(), inbox.send()]);
const sends = () => requests.filter(v => v.fields);
assert.equal(sends().length, 1);
const { fields } = sends()[0];
assert.equal(fields['msg[receiver_id]'], '55');
assert.equal(JSON.parse(fields['msg[content]']).content, '你好 & +');
const form = new URLSearchParams(authenticatedForm('bili_jct=abc', fields, true));
assert.equal(form.get('csrf'), 'abc');
assert.equal(form.get('csrf_token'), 'abc');
assert.equal(inbox.draft, '');
response = {};
inbox.draft = 'unconfirmed';
await inbox.send();
await inbox.send();
assert.ok(inbox.sentError);
assert.equal(sends().length, 2);
assert.equal(inbox.draft, 'unconfirmed');
response = { messages: [] };
await inbox.load();
const pending = inbox.send();
inbox.reset();
await pending;
assert.equal(sends().length, 2);
assert.equal(inbox.rows.length, 0);
assert.equal(inbox.draft, '');
assert.equal(inbox.peer, '');
console.log('PASS guest, pagination, deduplication, media filtering, send lock, CSRF, uncertain result, account switch');
