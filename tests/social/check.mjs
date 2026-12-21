// Exercise the same ArkTS logic as the app without sending requests.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';
import { setImmediate as settle } from 'node:timers/promises';

function compile(path, names, context = {}) {
  const source = readFileSync(new URL('../../entry/src/main/ets/' + path + '.ets', import.meta.url), 'utf8')
    .replace(/^import .*$/gm, '').replace(/^export /gm, '').replace(/^@Observed$/gm, '');
  return runInNewContext(stripTypeScriptTypes(source) + '\n({' + names + '})', context);
}
const { authenticatedForm } = compile('data/Form', 'authenticatedForm');
const message = '你好 &=+%\n🎬';
assert.throws(() => authenticatedForm('SESSDATA=x', {}), /登录/);
const params = new URLSearchParams(authenticatedForm('SESSDATA=x; bili_jct=test', { message }));
assert.equal(params.get('message'), message);
assert.equal(params.get('csrf'), 'test');
assert.equal(params.has('SESSDATA'), false);

const requests = [];
let fail = false;
const api = compile('social/Api', 'coin,publish,relation,saveFolders', {
  requestApi: async () => ({ result: '{"code":0,"data":{"coin":0,"attention":false}}' }),
  postApi: async (path, fields) => {
    requests.push([path, new URLSearchParams(authenticatedForm('bili_jct=test', fields))]);
    if (fail) throw new Error('timeout');
    return { result: '{"code":0}' };
  }
});
const { Pagination } = compile('ui/Pagination', 'Pagination');
const { Community } = compile('social/Community', 'Community', { api, Pagination });
const model = new Community();
const video = { aid: 700, creator: 88, bvid: 'BVTEST', coinLimit: 2, coins: 10 };
model.init(video, '');
let panel;
model.sheet = name => { panel = name; };
model.openCoin();
assert.equal(panel, '登录');
assert.equal(requests.length, 0);
model.init(video, '10001');
await settle();
model.openCoin();
model.confirmCoin();
model.confirmCoin();
await settle();
assert.equal(requests.length, 1);
assert.equal(model.coins, 11);
model.amount = 2;
model.confirmCoin();
assert.equal(requests.length, 1);
fail = true;
model.openCoin();
model.confirmCoin();
await settle();
assert.equal(model.ready, false);
assert.equal(model.writing, false);
assert.equal(panel, '投币');
assert.equal(model.coins, 11);
model.confirmCoin();
assert.equal(requests.length, 2);
fail = false;
model.compose({ id: '52', author: 'A' }, '51');
model.draft = '   ';
model.send();
assert.equal(requests.length, 2);
model.draft = message;
model.send();
await settle();
const [, reply] = requests.at(-1);
assert.equal(reply.get('root'), '51');
assert.equal(reply.get('parent'), '52');
assert.equal(reply.get('message'), message);
model.folders = [{ id: 11, fav_state: 1 }, { id: 22, fav_state: 0 }];
model.selected = [22];
model.confirmFolders();
await settle();
const [, folders] = requests.at(-1);
assert.equal(folders.get('add_media_ids'), '22');
assert.equal(folders.get('del_media_ids'), '11');
console.log('PASS CSRF, form encoding, guest, coin limits, duplicate prevention, timeout, replies, folders');

const icon = 'https://i0.hdslb.com/bfs/emote/a.png';
const row = { member: { uname: 'A' }, rpid_str: '9007199254740997', like: 4, rcount: 2,
  content: { message: 'a[doge][doge][unknown]', emote: { '[doge]': { url: icon } },
    pictures: [{ img_src: '//i0.hdslb.com/bfs/1.jpg' }, { img_src: 'file:///etc/test' }] },
  replies: [{ member: { uname: 'B' }, content: { message: 'reply' } }] };
const writes = [];
const reads = [];
const rich = compile('social/Api', 'comments,uploadPicture,publish,vote,relation', {
  requestApi: async path => {
    reads.push(path);
    return { result: JSON.stringify({ code: 0, data: { replies: [row], cursor: { next: 1, all_count: 2 } } }) };
  },
  uploadComment: async () => ({ result: JSON.stringify({ code: 0, data: {
    image_url: 'https://i1.hdslb.com/bfs/1.jpg', image_width: 100, image_height: 90, img_size: 12 } }) }),
  postApi: async (path, fields) => {
    writes.push({ path, fields });
    return { result: '{"code":0}' };
  }
});
const test = new (compile('social/Community', 'Community', { api: rich, Pagination }).Community)();
test.init(video, '123');
await test.load(false, false);
assert.match(reads.at(-1), /mode=3/);
const item = test.items[0];
assert.deepEqual(Array.from(item.spans, s => s.url || s.text), ['a', icon, icon, '[unknown]']);
assert.deepEqual(Array.from(item.pictures), ['https://i0.hdslb.com/bfs/1.jpg']);
assert.equal(item.preview[0], 'B：reply');
test.vote(item);
test.vote(item);
await settle();
assert.equal(writes.length, 1);
assert.equal(writes[0].fields.rpid, '9007199254740997');
assert.equal(item.likes, 5);
test.vote(item);
await settle();
assert.equal(item.likes, 4);
await test.load(false, true);
assert.match(reads.at(-1), /mode=2/);
test.compose(item, '51');
test.attachments = ['a.jpg', 'b.png'];
test.draft = '[doge]';
test.send(async () => { throw new Error('read failed'); });
await settle();
assert.equal(writes.length, 2);
assert.equal(test.attachments.length, 2);
test.send(async () => new ArrayBuffer(5));
await settle();
assert.equal(writes[2].fields.parent, item.id);
assert.equal(writes[2].fields.root, '51');
assert.equal(JSON.parse(writes[2].fields.pictures).length, 2);
assert.equal(writes[2].fields.message, '[doge]');
assert.equal(test.attachments.length, 0);
test.attachments = ['c.jpg'];
test.send(async () => new ArrayBuffer(5));
test.dispose();
await settle();
assert.equal(writes.length, 3);
console.log('PASS image and emoji comments, ordering, vote toggles, upload failure and cancellation');

const threadCalls = [];
let threadPage;
const Thread = compile('social/Community', 'Community', {
  Pagination, api: { comments: async (_, cursor, root) => {
    threadCalls.push([root, cursor]);
    return threadPage;
  } }
}).Community;
const thread = new Thread();
thread.showComments = true;
thread.prefetchReplies('a', '3');
assert.equal(threadCalls.length, 0);
threadPage = { rows: [{ id: '1' }, { id: '2' }, { id: '3' }], next: 2 };
await thread.expand('a');
thread.prefetchReplies('b', '3');
thread.prefetchReplies('a', '1');
assert.equal(threadCalls.length, 1);
threadPage = { rows: [{ id: '3' }, { id: '4' }], next: 3 };
thread.prefetchReplies('a', '2');
thread.prefetchReplies('a', '3');
await settle();
assert.deepEqual(threadCalls, [['a', 1], ['a', 2]]);
assert.equal(thread.children.length, 4);
threadPage = Promise.reject(new Error('offline'));
thread.prefetchReplies('a', '4');
await settle();
thread.prefetchReplies('a', '4');
assert.equal(threadCalls.length, 3);
assert.equal(thread.childError, 'offline');
threadPage = { rows: [{ id: '5' }], next: 4 };
const retry = thread.expand('a');
thread.closeThread();
await retry;
assert.equal(thread.children.length, 0);
assert.equal(thread.root, '');
