import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';

const source = readFileSync(new URL('../../entry/src/main/ets/personal/SettingsPage.ets', import.meta.url), 'utf8');
function method(name) {
  const start = source.indexOf('  ' + name + '(');
  assert.ok(start >= 0, name);
  return source.slice(start, source.indexOf('\n  }', start) + 4).trim();
}
const home = method('home');
for (const key of ["'外观模式'", 'QUALITY', 'MOBILE', 'RATE']) {
  const call = 'this.preference(' + key + ')';
  assert.ok(home.includes(call));
  assert.equal(source.split(call).length, 2);
}
assert.equal(source.split("'showDm'").length, 2);
assert.ok(home.includes("'showDm'"));
assert.equal(home.match(/this.category\(/g).length, 4);

let confirm;
let errorMessage;
const methods = ['clear', 'select', 'saveStyles', 'changed', 'ownsPanel'].map(name => method('private ' + name));
methods.push(method('private async adjustTransparency'), method('aboutToDisappear'));
const SliderChangeMode = { Begin: 0, Moving: 1, End: 2, Click: 3 };
const Settings = runInNewContext(stripTypeScriptTypes(
  source.slice(source.indexOf('const IMMERSIVE'), source.indexOf('export const SETTINGS')) +
  '\nclass Settings {\n' + methods.join('\n').replaceAll('private ', '') + '\n}\nSettings'
), {
  SliderChangeMode, QUALITIES: [0, 64, 80], clearTimeout, setTimeout,
  huiConfirmDialog: (...args) => { confirm = args.at(-1); },
  Toast: { showIn: (_, message) => { errorMessage = message; } }
});
const saved = new Map();
const page = Object.assign(new Settings(), {
  uid: 'a', quality: 64, mobileQuality: 64, dm: {}, look: {},
  recent: {
    saveOption: (uid, key, value) => saved.set(uid + key, value),
    saveDanmaku: uid => saved.set(uid + 'dm', true),
    saveCaptionStyle: uid => saved.set(uid + 'sub', true)
  }
});
page.select('Wi-Fi 默认画质', 2);
assert.equal(saved.get('amobileQuality'), 64);
assert.equal(saved.get('aquality'), 80);
page.select('移动网络默认画质', 0);
assert.equal(saved.get('aquality'), 80);
page.changed();
page.uid = 'b';
page.saveStyles();
assert.ok(saved.get('adm') && saved.get('asub') && !saved.has('bdm'));
for (const [panel, owner] of [['关于 Lili', ''], ['壁纸预览', '外观与个性化'], ['空降助手', '播放设置'],
  ['弹幕设置', '弹幕与字幕'], ['字幕样式', '弹幕与字幕'], ['播放设置', null]]) {
  page.panel = panel;
  for (page.section of ['', '外观与个性化', '播放设置', '弹幕与字幕', '历史记录与隐私']) {
    assert.equal(page.ownsPanel(), page.section === owner, panel + ' / ' + page.section);
  }
}
page.getUIContext = () => ({});
page.termsCount = 2;
page.watchCount = 1;
let clears = 0;
page.clearSearch = () => { clears++; };
page.clear(false);
assert.equal(clears, 0);
page.uid = 'c';
await confirm();
assert.equal(clears, 0);
assert.equal(page.termsCount, 2);
page.clear(false);
await confirm();
assert.equal(clears, 1);
assert.equal(page.termsCount, 0);
page.recent.removeHistory = async () => { throw new Error('offline failure'); };
page.clear(true);
await confirm();
assert.equal(page.watchCount, 1);
assert.equal(errorMessage, '清除失败，请重试');
console.log('PASS settings ownership, quality compatibility, pending style identity and guarded history clears');

assert.match(method('appearanceSettings'), /if \(this.wallpaper.uri\) \{\s*this.transparencySlider\(false\)/);
assert.match(method('wallpaperPreview'), /transparency: this.wallpaper.previewTransparency[\s\S]*this.transparencySlider\(true\)/);
assert.equal(source.match(/WallpaperBackground\(/g).length, 1);
const commits = [];
let cancelled = 0;
page.timer = -1;
page.wallpaper = {
  transparency: 82, previewTransparency: 82,
  setTransparency(value) { this.transparency = value; },
  async saveTransparency(recent) {
    assert.equal(recent, page.recent);
    commits.push(this.transparency);
  },
  cancelAdjustment() { cancelled++; },
  cancel() { this.previewTransparency = this.transparency; }
};
await page.adjustTransparency(true, 0, SliderChangeMode.End);
assert.equal(page.wallpaper.previewTransparency, 0);
assert.equal(page.wallpaper.transparency, 82);
await page.adjustTransparency(false, 82, SliderChangeMode.Begin);
await page.adjustTransparency(false, 35, SliderChangeMode.Moving);
assert.equal(page.wallpaper.transparency, 35);
assert.deepEqual(commits, []);
await page.adjustTransparency(false, 0, SliderChangeMode.End);
await page.adjustTransparency(false, 100, SliderChangeMode.Click);
await page.adjustTransparency(false, 99, SliderChangeMode.Moving);
assert.deepEqual(commits, [0, 100, 99]);
page.wallpaper.busy = true;
await page.adjustTransparency(false, 23, SliderChangeMode.Click);
assert.equal(page.wallpaper.transparency, 99);
page.wallpaper.busy = false;
page.wallpaper.saveTransparency = async () => { throw new Error('write failed'); };
await page.adjustTransparency(false, 40, SliderChangeMode.End);
assert.equal(errorMessage, '壁纸透明度未保存，请重试');
page.section = '';
page.aboutToDisappear();
assert.equal(cancelled, 0);
page.section = '外观与个性化';
page.aboutToDisappear();
assert.equal(cancelled, 1);
console.log('PASS wallpaper preview isolation, live dragging, discrete saves, error feedback and exit cleanup');
