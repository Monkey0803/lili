import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';

const source = name => readFileSync(new URL('../../entry/src/main/ets/data/' + name + '.ets', import.meta.url), 'utf8')
  .replace(/^import .*$/gm, '').replace(/^export /gm, '').replace(/^@Observed$/gm, '');
let picked = [];
let serial = 0;
let fail = false;
let corrupt = false;
let flushes = 0;
let blocked;
const key = 'appearance.wallpaperTransparency';
let truncated = false;
const files = new Set();
const values = new Map();
const store = {
  getSync:(key, fallback) => values.get(key) ?? fallback,
  putSync:(key, value) => values.set(key, value),
  flush:async () => { flushes++; if (blocked) await blocked; if (fail) throw new Error('disk full'); }
};
const { UserPreferences, Wallpaper } = runInNewContext(stripTypeScriptTypes(
  [source('UserPreferences'), source('Wallpaper')].join('\n')) + '\n({ UserPreferences, Wallpaper })', {
  util: {generateRandomUUID:()=>String(++serial).padStart(36,'0')},
  fileUri: {getUriFromPath:path=>'file://'+path},
  fileIo: {
    open: async (path, mode) => {
      if (mode === 0 && !files.has(path)) throw new Error('missing');
      files.add(path);
      return {fd:1};
    }, close: async () => {},
    OpenMode:{READ_ONLY:0,WRITE_ONLY:1,CREATE:2}, write:async () => truncated ? 1 : 100,
    unlink:async path => files.delete(path)
  },
  image: {createImageSource:()=>({
    createPixelMap:async options => {
      assert.equal(options.desiredSize.height, 1);
      assert.equal(options.desiredSize.width, 1);
      if (corrupt) throw new Error('invalid JPEG');
      return {release:async () => {}};
    },
    release:async () => {}
  })},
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
assert.equal(paper.previewTransparency,82);
paper.previewTransparency = 0;
assert.equal(paper.transparency,82);
await Promise.all([apply(), apply()]);
assert.equal(flushes,1);
assert.equal(paper.visible,true);
assert.equal(paper.transparency,0);
assert.equal(paper.preview,'');
assert.equal(serial,1);
const initial = paper.uri;
assert.ok(initial.startsWith('file:///files/wallpaper-'));
const restart = new Wallpaper();
await restart.restore('/files',prefs);
assert.equal(restart.uri,initial);
assert.equal(restart.transparency,0);
for (const value of [undefined, -1, 101, NaN, Infinity, '80', false]) {
  values.set(key,value);
  await restart.restore('/files',prefs);
  assert.equal(restart.transparency,82);
}
values.set(key,0);
corrupt = true;
await restart.restore('/files',prefs);
assert.equal(restart.visible,false);
assert.equal(restart.transparency,82);
corrupt = false;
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
paper.setTransparency(100);
assert.equal(paper.visible,false);
assert.equal(values.get(key),0);
paper.cancelAdjustment();
assert.equal(paper.transparency,0);
assert.equal(flushes,1);
const save = value => {
  paper.setTransparency(value);
  return paper.saveTransparency(prefs);
};
let release;
blocked = new Promise(resolve => { release = resolve; });
const first = save(20);
const second = save(60);
paper.setTransparency(70);
paper.cancelAdjustment();
assert.equal(paper.transparency,60);
await Promise.resolve();
assert.equal(flushes,2);
assert.equal(values.get(key),20);
release();
await Promise.all([first,second]);
assert.equal(values.get(key),60);
assert.equal(serial,1);
fail = true;
const failing = save(44);
paper.setTransparency(30);
await assert.rejects(failing);
assert.equal(paper.transparency,30);
paper.cancelAdjustment();
assert.equal(paper.transparency,60);
await assert.rejects(save(0));
assert.equal(paper.transparency,60);
assert.equal(values.get(key),60);
fail = false;
await save(100);
assert.equal(paper.uri,initial);
assert.equal(paper.visible,false);
assert.equal(values.get(key),100);
await paper.choose();
assert.equal(paper.preview,picked[0]);
assert.equal(paper.uri,initial);
assert.deepEqual([...files],previousFiles);
assert.equal(paper.previewTransparency,100);
paper.previewTransparency = 22;
paper.cancel();
assert.equal(paper.transparency,100);
await apply();
assert.equal(paper.preview,'');
assert.equal(paper.uri,initial);
assert.deepEqual([...files],previousFiles);
const late = paper.choose();
paper.cancel();
await late;
assert.equal(paper.preview,'');
await paper.choose();
assert.equal(paper.previewTransparency,100);
paper.previewTransparency = 12;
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
  assert.equal(restart.transparency,100);
  assert.equal(paper.previewTransparency,12);
}
fail=false;
await apply();
assert.notEqual(paper.uri,initial);
assert.equal(files.size,1);
assert.equal(values.get(key),12);
assert.equal(paper.transparency,12);
blocked = new Promise(resolve => { release = resolve; });
const saving = save(33);
const resetting = apply(true);
await Promise.resolve();
assert.equal(paper.uri === '',false);
release();
await Promise.all([saving,resetting]);
assert.equal(values.get(key),82);
assert.equal(paper.transparency,82);
assert.equal(paper.visible,false);
assert.equal(files.size,0);
assert.equal(paper.uri,'');
assert.equal(prefs.wallpaper(),'');
console.log('PASS local wallpaper preview, cancellation, late picker, isolation, restart, rollback, replacement and reset');

// Exercise the same visibility transitions used by the navigation and card layers.
const view = name => readFileSync(new URL('../../entry/src/main/ets/' + name + '.ets', import.meta.url), 'utf8');
const navigation = view('pages/Index');
const appearance = view('ui/Appearance');
const sync = navigation.match(/  private wallpaperChanged\(\): void \{[\s\S]*?\n  \}/)[0];
const helpers = appearance.slice(appearance.indexOf('export function wallpaperSurface'),
  appearance.indexOf('@Component\nexport struct WallpaperBackground')).replaceAll('export ', '');
const { Root, wallpaperSurface, readingSurface } = runInNewContext(stripTypeScriptTypes(
  helpers + '\nclass Root {\n' + sync + '\n}\n({ Root, wallpaperSurface, readingSurface })'), {
  $r: name => name, Color: { Transparent: 'transparent' }
});
const root = Object.assign(new Root(), {wallpaper: paper, wallpaperVisible: false});
for (const [uri, transparency, active] of [
  ['', 0, false], [initial, 82, true], [initial, 0, true], [initial, 100, false],
  [initial, 99, true], ['', 82, false]
]) {
  paper.uri = uri;
  paper.transparency = transparency;
  root.wallpaperChanged();
  assert.equal(root.wallpaperVisible, active);
  assert.equal(wallpaperSurface(root.wallpaperVisible), active ? 'app.color.wallpaper_surface' : 'app.color.surface');
  assert.equal(readingSurface(root.wallpaperVisible), active ? 'app.color.wallpaper_reading' : 'transparent');
}
assert.match(navigation, /PageWallpaper\(\)\s+this\.tabsView\(\)/);
assert.match(navigation, /if \(name !== 'player'\) \{ PageWallpaper\(\) \}\s+this\.destinationContent\(name, page\)/);
// Window height belongs to page backgrounds only. The preview must size itself to the sheet.
assert.match(navigation, /this\.wallpaperHeight = windowHeight;/);
assert.match(appearance, /coverHeight: this\.wallpaperHeight/);
assert.match(appearance, /height\(this\.coverHeight \|\| '100%'\)/);
assert.match(appearance, /Stack\(\{ alignContent: Alignment.TopStart \}\)[\s\S]*?clip\(true\)/);
assert.doesNotMatch(view('personal/SettingsPage'), /coverHeight:/);
const watch = view('player/WatchPage');
assert.match(watch, /@Provide\(\{ allowOverride: 'wallpaperVisible' \}\).*: boolean = false/);
assert.match(watch, /this\.fullLayout\(\) \? Color\.Black : \$r\('app.color.start'\)/);
assert.doesNotMatch(watch, /wallpaperInset|@Consume wallpaperVisible/);
const creator = view('dynamic/CreatorHeader');
assert.doesNotMatch(creator, /height\(TITLE_HEIGHT\).*backgroundColor/);
assert.match(creator, /readingSurface\(this.wallpaperVisible\)/);
const space = view('dynamic/DynamicPage').split('  space() {')[1].split('  build() {')[0];
assert.match(space, /CreatorControls\(\{ model: this\.model/);
assert.doesNotMatch(creator, /readingSurface\(small/);
assert.doesNotMatch(space, /backgroundColor\(wallpaperSurface/);
assert.doesNotMatch(navigation, /showTitle: name === 'season'|name === 'season' && this\.wallpaperVisible/);
const details = view('series/SeriesPage').split('details(s: Season, v: VideoInfo)')[1];
assert.doesNotMatch(details, /scrollBar\(BarState.Off\).*backgroundColor/);
assert.match(details, /readingSurface\(this.wallpaperVisible\)/);
assert.match(view('series/EpisodePicker'), /readingSurface\(this.wallpaperVisible\)/);
assert.match(view('account/AccountPage'), /QRCode\(.*\.backgroundColor\(Color\.White\)/);
// The search suggestion panel follows the settings page over a wallpaper: shadowed headings and card surfaces.
const panel = view('search/SearchPanel');
assert.match(panel, /return wallpaperSurface\(this\.wallpaperVisible\)/);
assert.match(panel, /HuiCard\(\{ theme: this\.ui, surface: this\.cardSurface\(\) \}\)/);
assert.match(panel, /textShadow\(\[\{ radius: 2, color: \$r\('app\.color\.start'\) \}, \{ radius: 5, color: \$r\('app\.color\.start'\) \}\]\)/);
assert.doesNotMatch(panel, /readingSurface/);
console.log('PASS wallpaper visibility, card colors, navigation coverage, video and QR isolation');
