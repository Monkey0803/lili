import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';

const source = name => readFileSync(new URL('../../entry/src/main/ets/data/' + name + '.ets', import.meta.url), 'utf8')
  .replace(/^import .*$/gm, '').replace(/^export /gm, '').replace(/^@Observed$/gm, '');
let picked = [];
let serial = 0;
let fail = false;
let truncated = false;
const files = new Set();
const values = new Map();
const store = {
  getSync:(key, fallback) => values.get(key) ?? fallback,
  putSync:(key, value) => values.set(key, value),
  flush:async () => { if (fail) throw new Error('disk full'); }
};
const { UserPreferences, Wallpaper } = runInNewContext(stripTypeScriptTypes(
  [source('UserPreferences'), source('Wallpaper')].join('\n')) + '\n({ UserPreferences, Wallpaper })', {
  util: {generateRandomUUID:()=>String(++serial).padStart(36,'0')},
  fileUri: {getUriFromPath:path=>'file://'+path},
  fileIo: {
    access:async path => files.has(path),
    open: async path => { files.add(path); return {fd:1}; }, close: async () => {},
    OpenMode:{WRITE_ONLY:1,CREATE:2}, write:async () => truncated ? 1 : 100,
    unlink:async path => files.delete(path)
  },
  photoAccessHelper: {
    PhotoSelectOptions: class {}, PhotoViewMIMETypes:{IMAGE_TYPE:1},
    PhotoViewPicker: class {async select() {return {photoUris:picked};}}
  },
  encodePhoto:async () => new ArrayBuffer(100)
});
const prefs = new UserPreferences({store});
const paper = new Wallpaper();
const apply = (reset=false)=>paper.apply('/files', prefs, reset);
values.set('appearance.wallpaper','../other-data');
await paper.restore('/files',prefs);
assert.equal(paper.uri,'');
await paper.choose();
assert.equal(files.size,0);
picked = ['photo://chosen'];
await Promise.all([paper.choose(), paper.choose()]);
assert.equal(paper.preview,picked[0]);
assert.equal(paper.uri,'');
assert.equal(files.size,0);
await Promise.all([apply(), apply()]);
assert.equal(paper.preview,'');
assert.equal(serial,1);
const initial = paper.uri;
assert.ok(initial.startsWith('file:///files/wallpaper-'));
const restart = new Wallpaper();
await restart.restore('/files',prefs);
assert.equal(restart.uri,initial);
const validName = prefs.wallpaper();
values.set('appearance.wallpaper', 'wallpaper-' + 'a'.repeat(36) + '.jpg');
await restart.restore('/files',prefs);
assert.equal(restart.uri,'');
values.set('appearance.wallpaper', validName);
const restoring = restart.restore('/files',prefs);
values.set('appearance.wallpaper','');
await restoring;
assert.equal(restart.uri,'');
values.set('appearance.wallpaper',validName);
const previousFiles = [...files];
await paper.choose();
assert.equal(paper.preview,picked[0]);
assert.equal(paper.uri,initial);
assert.deepEqual([...files],previousFiles);
paper.cancel();
await apply();
assert.equal(paper.preview,'');
assert.equal(paper.uri,initial);
assert.deepEqual([...files],previousFiles);
const late = paper.choose();
paper.cancel();
await late;
assert.equal(paper.preview,'');
await paper.choose();
for (const failure of ['truncated', 'flush']) {
  truncated = failure === 'truncated';
  fail = failure === 'flush';
  await assert.rejects(apply());
  assert.equal(paper.preview,picked[0]);
  assert.deepEqual([...files],previousFiles);
  assert.equal(files.size,1);
  assert.equal(paper.uri,initial);
  await restart.restore('/files',prefs);
  assert.equal(restart.uri,initial);
  assert.equal(paper.busy,false);
}
fail=false;
await apply();
assert.notEqual(paper.uri,initial);
assert.equal(files.size,1);
await apply(true);
assert.equal(files.size,0);
assert.equal(paper.uri,'');
assert.equal(prefs.wallpaper(),'');
console.log('PASS local wallpaper preview, cancellation, late picker, isolation, restart, rollback, replacement and reset');
