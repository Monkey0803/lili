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
  ['ui/Pagination', 'data/Form', 'messages/Service', 'messages/Inbox'].map(read).join('\n')) +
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

const chat = new Inbox();
chat.uid = '11';
const scrolls = [];
chat.scroll = bottom => scrolls.push(bottom);
const message = seq => ({ msg_key: String(seq), msg_seqno: String(seq), sender_uid: 55, msg_type: 1 });
response = { messages: [message(5), message(4)], has_more: 1 };
chat.enter(4, peer);
await settle();
const anchor = chat.rows[0];
const before = requests.length;
response = { messages: [message(4), message(3), message(2)], has_more: 1 };
await Promise.all([chat.load(true), chat.load(true)]);
assert.equal(requests.length, before + 1);
assert.match(requests.at(-1).path, /end_seqno=4/);
assert.equal(chat.rows[2], anchor);
assert.equal(chat.rows.map(row => row.id).join(','), '2,3,4,5');
assert.deepEqual(scrolls, [true]);
response = Promise.reject(new Error('offline'));
await chat.load(true);
assert.ok(chat.error && chat.failedMore);
assert.equal(chat.next, '2');
assert.equal(chat.rows.length, 4);
response = { messages: [message(1)] };
await chat.load(chat.failedMore);
assert.equal(chat.rows.length, 5);
assert.equal(chat.error, '');
assert.equal(chat.next, '');
