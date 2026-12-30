// API 26 uitest dumps from the offline fixture, or a signed-in device with --rotation or --headers.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';

const dir = process.argv[2];
assert.ok(dir, 'usage: node tests/visual/verify.mjs <layout-directory>');

const layout = page => layoutFrom(dir, page);
function layoutFrom(directory, page) {
  const nodes = [];
  function visit({ attributes, children }) {
    const [left, top, right, bottom] = attributes.bounds.match(/-?\d+/g).map(Number);
    if (right > left && bottom > top) {
      nodes.push({ ...attributes, left, top, right, bottom, width: right - left, height: bottom - top });
    }
    children?.forEach(visit);
  }
  visit(JSON.parse(readFileSync(join(directory, page + '.json'), 'utf8')));
  return nodes;
}

// Fullscreen after saving a screenshot, after tapping lock, then after Back.
if (process.argv[3] === '--motion-controls') {
  const preview = layout('previewControls');
  const locked = layout('locked');
  const unlocked = layout('unlocked');
  const surface = nodes => {
    const players = nodes.filter(n => n.type === 'XComponent');
    assert.equal(players.length, 1);
    return players[0].bounds;
  };
  const bounds = surface(preview);
  const button = preview.find(n => n.text === '锁定');
  assert.ok(button);
  const images = preview.filter(n => n.type === 'Image' && n.top < button.bottom && n.bottom > button.top);
  assert.ok(images.length, 'capture while the screenshot preview is visible');
  assert.ok(images.every(n => n.left > button.right), 'preview overlaps lock');
  assert.equal(surface(locked), bounds);
  assert.equal(locked.find(n => n.text === '解锁')?.bounds, button.bounds);
  assert.equal(surface(unlocked), bounds);
  assert.equal(unlocked.find(n => n.text === '锁定')?.bounds, button.bounds);
  console.log('PASS screenshot preview clears lock, Back unlocks in place');
  process.exit(0);
}

if (process.argv[3] === '--motion') {
  const tiles = page => layout(page).filter(n => n.key?.startsWith('lili-tile-') && n.type === 'Stack');
  // --motion [bvid] checks the tapped tile even when it was not the first item.
  const bvid = process.argv[4];
  const source = bvid ? tiles('before').find(n => n.key.endsWith(':' + bvid)) : tiles('before')[0];
  assert.ok(source, 'missing source tile ' + (bvid || ''));
  const restored = tiles('after').find(n => n.key === source.key);
  assert.ok(restored && restored.bounds === source.bounds, 'home anchor must return to its original bounds');
  const player = page => {
    const nodes = layout(page).filter(n => n.type === 'XComponent');
    assert.equal(nodes.length, 1, page);
    return nodes[0];
  };
  const regular = player('regular');
  const full = player('full');
  assert.ok(full.width > regular.width && full.height > regular.height);
  assert.equal(player('restored').bounds, regular.bounds);
  console.log('PASS motion, same card bounds and one surface in each captured layout');
  process.exit(0);
}

// Capture the same player before and after folding, plus the tablet split-window sweep.
if (process.argv[3] === '--responsive') {
  function player(page, wide) {
    const nodes = layout(page);
    const surfaces = nodes.filter(n => n.type === 'XComponent');
    assert.equal(surfaces.length, 1, page);
    const video = surfaces[0];
    const comments = nodes.find(n => n.type === 'Text' && /^评论\s/.test(n.text));
    assert.ok(comments, page);
    if (wide) {
      assert.ok(comments.left > video.right && comments.top < video.bottom, page);
    } else {
      assert.ok(comments.top >= video.bottom, page);
    }
    return nodes;
  }
  for (const [page, wide] of [['foldNarrow', false], ['foldOpen', true], ['foldBack', false]]) {
    assert.ok(player(page, wide).some(n => n.text === '模拟评论'), page);
  }
  for (const [page, wide] of [['splitHalf', true], ['splitSmall', false], ['splitLarge', true]]) {
    player(page, wide);
  }
  const progress = ['paused', 'pausedOpen', 'full', 'fullClose', 'fullExit'].map(page =>
    Number(layout(page).find(n => n.type === 'Slider').text));
  assert.ok(progress[0] > 0 && progress.every(value => value === progress[0]), progress.join(','));
  const wide = player('crossWide', true);
  const surface = wide.find(n => n.type === 'XComponent');
  const title = wide.find(n => n.type === 'Row' && n.text && n.right <= surface.right &&
    n.top >= surface.bottom && n.width > surface.width / 2);
  assert.ok(title && layout('crossStable').some(n => n.type === 'Text' && n.text === title.text),
    'Source card should remain visible after returning at a different width');
  console.log('PASS fold, split, paused progress and return across widths');
  process.exit(0);
}

// Scroll hot searches to the end, dismiss the keyboard, refocus and scroll to the end again.
if (process.argv[3] === '--search-keyboard') {
  const closed = layout('searchClosed');
  const scroll = closed.find(n => n.type === 'Scroll');
  assert.ok(scroll && !closed.some(n => n.id?.startsWith('keyboardPanel')), 'Expected keyboard dismissed');
  const last = closed.filter(n => n.type === 'Text' && /^\d+$/.test(n.text) &&
    n.left === scroll.left && n.top >= scroll.top && n.bottom <= scroll.bottom).at(-1);
  assert.ok(last, 'Expected the final hot search rank');
  for (const page of ['searchOpen', 'searchReopen']) {
    const nodes = layout(page);
    const panel = nodes.find(n => n.id?.startsWith('keyboardPanel'));
    assert.ok(panel && panel.bottom < scroll.bottom && nodes.some(n => n.type === 'Search' &&
      n.focused === 'true'), page + ': expected keyboard and search focus after scrolling');
    const rank = nodes.find(n => n.type === 'Text' && n.left === scroll.left &&
      n.top >= scroll.top && n.text === last.text);
    assert.ok(rank, page + ': cannot reach rank ' + last.text);
    const row = nodes.find(n => n.type === 'Row' && n.clickable === 'true' && n.enabled === 'true' &&
      n.top <= rank.top && n.bottom >= rank.bottom && n.left === rank.left);
    assert.ok(row && row.bottom <= panel.bottom && row.bounds === row.origBounds,
      page + ': final hot search must be fully visible and tappable');
  }
  console.log('PASS search keyboard, last hot search and refocus');
  process.exit(0);
}

// Focus each new-name field and scroll its sheet to the end without dismissing the keyboard.
if (process.argv[3] === '--editor-keyboard') {
  for (const page of ['folderEnd', 'groupEnd']) {
    const nodes = layout(page);
    const panel = nodes.find(n => n.id?.startsWith('keyboardPanel'));
    const save = label(nodes, '保存');
    const button = nodes.find(n => n.type === 'Button' && n.top <= save.top && n.bottom >= save.bottom &&
      n.left <= save.left && n.right >= save.right);
    assert.ok(panel && button && button.bounds === button.origBounds && button.bottom <= panel.bottom,
      page + ': save button obscured');
  }
  console.log('PASS folder and group editor keyboard avoidance');
  process.exit(0);
}

// Signed-in portrait device. Capture series with sorting enabled and history with its menu closed.
if (process.argv[3] === '--headers') {
  const pages = ['home', 'series', 'dynamic', 'history', 'folders', 'inbox', 'player', 'queryText', 'lightHome', 'lightSeries'];
  let compactWidth;
  for (const page of pages) {
    const nodes = layout(page);
    const bar = nodes.find(n => n.type === 'HdsTitleBar');
    assert.ok(bar, page + ': missing title bar');
    const inside = nodes.filter(n => n.top >= bar.top && n.bottom <= bar.bottom);
    const search = inside.find(n => n.type === 'Search');
    if (page === 'queryText') { assert.ok(search, 'Expected a populated search field'); }
    const actions = inside.filter(n => n.type === 'Button' && n.left > bar.left + bar.width / 2 &&
      (!search || n.left >= search.right))
      .sort((a, b) => a.left - b.left);
    const series = page === 'series' || page === 'lightSeries';
    assert.equal(actions.length, series ? 2 : 1, page + ': unexpected action count');
    const last = actions.at(-1);
    // The compact action is 40 vp wide. Allow for independent pixel rounding of both edges.
    compactWidth ??= last.width;
    const gap = compactWidth / 5;
    const checkGap = (distance, where) => assert.ok(Math.abs(distance - gap) <= 2,
      page + ': ' + where + ' expected ' + gap + ' px, got ' + distance);
    checkGap(bar.right - last.right, 'trailing inset');
    for (const button of actions) {
      assert.ok(Math.abs(button.width - compactWidth) <= 1, page + ': size differs from home search');
      assert.ok(Math.abs(button.width - button.height) <= 1, page + ': non-square button');
      assert.ok(inside.some(n => n.type === 'SymbolGlyph' && n.left >= button.left && n.right <= button.right &&
        Math.abs(n.width - button.width / 2) <= 2), page + ': expected a compact icon');
    }
    if (series) { checkGap(last.left - actions[0].right, 'between buttons'); }
    if (series || search || ['home', 'lightHome', 'history', 'folders'].includes(page)) {
      const end = Math.max(...inside.filter(n => n.right <= actions[0].left).map(n => n.right));
      checkGap(actions[0].left - end, 'before actions');
    }
  }
  console.log('PASS navigation button sizes and 8 vp spacing');
  process.exit(0);
}

// Capture each root at the start of its list, before and after fullscreen from history.
if (process.argv[3] === '--rotation') {
  function firstRow(page, type) {
    const nodes = layout(page);
    const bar = nodes.find(n => n.type === 'HdsTitleBar');
    const row = nodes.find(n => n.type === type && n.bottom > bar?.bottom);
    assert.ok(bar && row, page + ': expected a title bar and populated list');
    assert.ok(row.top >= bar.bottom, page + ': first row overlaps title by ' + (bar.bottom - row.top) + ' px');
    return row.top;
  }
  for (const tab of ['Home', 'Series', 'Dynamic']) {
    const type = tab === 'Dynamic' ? 'ListItem' : 'GridItem';
    const before = firstRow('pre' + tab, type);
    const after = firstRow('post' + tab, type);
    assert.ok(Math.abs(before - after) <= 1, tab + ': first row moved after rotation');
  }
  console.log('PASS first rows after fullscreen from history');
  process.exit(0);
}

function label(nodes, text) {
  const result = nodes.find(node => node.text === text);
  assert.ok(result, 'Missing visible label: ' + text);
  return result;
}

function creatorBar(nodes) {
  const bar = nodes.find(n => n.key === 'creator-sections');
  const search = nodes.find(n => n.key === 'creator-search');
  assert.ok(bar && search, 'Missing creator controls');
  const tab = label(nodes, '投稿');
  const adjacent = label(nodes, '动态');
  assert.ok(tab.right <= adjacent.left && adjacent.right <= bar.right);
  assert.ok(bar.right < search.left && search.width > 0);
  assert.ok(Math.abs(bar.top + bar.bottom - search.top - search.bottom) <= 2, 'Controls must align vertically');
  return bar;
}

if (process.argv[3] === '--creator') {
  const bar = creatorBar(layout('uploads'));
  const posts = layout('activities');
  assert.equal(posts.find(n => n.key === 'creator-sections')?.bounds, bar.bounds);
  assert.ok(!posts.some(n => n.key === 'creator-search'));
  console.log('PASS creator segments keep their bounds when upload search is hidden');
  process.exit(0);
}

// Record the pinned creator space after scrolling part of a card behind each title row.
if (process.argv[3] === '--creator-scroll') {
  let controls;
  for (const [page, viewport, item] of [['uploads', 'Grid', 'GridItem'], ['activities', 'List', 'ListItem']]) {
    const nodes = layout(page);
    const bar = nodes.find(n => n.type === 'HdsTitleBar');
    const section = nodes.filter(n => n.key === 'creator-sections');
    assert.equal(section.length, 1, page + ': expected a single segment row');
    const row = section[0];
    controls ??= row.bounds;
    assert.equal(row.bounds, controls);
    assert.ok(bar && row.top > bar.top && row.bottom <= bar.bottom + 1, page + ': segment outside HDS');
    if (page === 'uploads') { creatorBar(nodes); }
    else { assert.ok(!nodes.some(n => n.key === 'creator-search')); }
    assert.ok(nodes.some(n => n.type === viewport && n.top <= bar.top + 1 && n.bottom > bar.bottom),
      page + ': viewport clipped below title');
    assert.ok(nodes.some(n => n.type === item && n.top < row.bottom && n.bottom > row.top),
      page + ': no card behind pinned controls');
  }
  console.log('PASS both inner viewports and cards extend beneath the pinned HDS rows');
  process.exit(0);
}

function tile(page, title) {
  const nodes = layout(page);
  const heading = label(nodes, title);
  const badge = label(nodes, '01:40');
  const cover = nodes.find(n => n.type === 'Image' && n.left <= badge.left && n.right >= badge.right &&
    n.top <= badge.top && n.bottom >= badge.bottom);
  assert.ok(cover, page + ': duration must be inside the image');
  assert.ok(Math.abs(cover.height - cover.width * 9 / 16) <= 1, page + ': expected 16:9');
  assert.equal(heading.left, cover.left);
  assert.equal(heading.width, cover.width);
  assert.ok(heading.top > cover.bottom);
  return [heading.height, heading.top - cover.bottom, cover.right - badge.right,
    cover.bottom - badge.bottom, badge.width, badge.height];
}

const home = tile('home', '互动测试 · 离线模拟视频');
const uploads = tile('uploads', '模拟 UP 主的视频投稿');
assert.ok(home.every((value, i) => Math.abs(value - uploads[i]) <= 1), 'Tile geometry diverged');
for (const [page, title] of Object.entries({
  history: '观看历史', later: '稍后再看', folders: '我的收藏', folder: '默认收藏夹'
})) {
  const nodes = layout(page);
  const header = nodes.find(n => n.type === 'HdsTitleBar');
  const text = label(nodes, title);
  assert.ok(header && text.top >= header.top && text.bottom <= header.bottom, page + ': missing toolbar title');
}

function sliders(page, count) {
  const nodes = layout(page);
  const heading = label(nodes, page === 'captions' ? '字幕样式' : '弹幕显示');
  const rows = nodes.filter(n => n.type === 'Slider' && n.top > heading.bottom);
  assert.equal(rows.length, count, page);
  for (const [i, row] of rows.entries()) {
    assert.ok(row.width > 0 && row.left === rows[0].left);
    if (i) assert.ok(row.top > rows[i - 1].bottom, page + ': overlapping sliders');
  }
  return rows[0].left;
}
assert.equal(sliders('captions', 3), sliders('danmaku', 4));
console.log('PASS media tiles, library headers and player slider rows');

function keyboard(directory) {
  const nodes = layoutFrom(directory, 'keyboard');
  const viewport = nodes.find(n => n.id?.startsWith('keyboardPanel'));
  const editor = nodes.find(n => n.type === 'TextArea' && n.focused === 'true');
  const counter = label(nodes, '0/1000');
  assert.ok(viewport && editor, 'Expected focused editor and visible keyboard');
  assert.ok(editor.bottom <= counter.top && counter.bottom <= viewport.bottom, 'Comment toolbar obscured');
}
keyboard(dir);
const failed = layout('failed');
assert.equal(label(failed, 'SheetQA').type, 'TextArea');
label(failed, '模拟发送失败，请重试');
const sent = layout('sent');
assert.equal(label(sent, 'SheetQA').type, 'Text');
assert.ok(!sent.some(n => n.type === 'TextArea'));
console.log('PASS keyboard avoidance, retained draft and offline retry');

if (process.argv[3]) {
  const large = process.argv[3];
  keyboard(large);
  const grid = layoutFrom(large, 'uploads');
  const title = label(grid, '互动测试 · 离线模拟视频很长的标题需要正确显示两行并在末尾省略');
  const first = label(layoutFrom(large, 'home'), title.text);
  assert.ok(first.height > home[0] && first.height === title.height && first.width === title.width);
  assert.ok(!grid.some(n => n.text === '01:40'), 'Missing duration must not reuse another tile’s badge');
  creatorBar(grid);
  console.log('PASS large type, no-duration upload and creator tab layout');
}
