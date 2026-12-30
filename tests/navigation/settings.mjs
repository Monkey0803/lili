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
let errorMessage;
const SliderChangeMode = { Begin: 0, Moving: 1, End: 2, Click: 3 };
const methods = [method('private async adjustTransparency'), method('aboutToDisappear')];
const Settings = runInNewContext(stripTypeScriptTypes(
  '\nclass Settings {\n' + methods.join('\n').replaceAll('private ', '') + '\n}\nSettings'
), {
  SliderChangeMode,
  Toast: { showIn: (_, message) => { errorMessage = message; } }
});
const page = Object.assign(new Settings(), { recent: {}, getUIContext: () => ({}) });
assert.match(source, /if \(this.wallpaper.uri\) \{\s*this.transparencySlider\(false\)/);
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
page.aboutToDisappear();
assert.equal(cancelled, 1);
console.log('PASS wallpaper preview isolation, live dragging, discrete saves, error feedback and exit cleanup');
