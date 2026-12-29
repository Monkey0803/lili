// Usage: node tests/navigation/benchmark/compare-motion.mjs <baseline-dir> <candidate-dir>
// Each directory contains pid and hitrace text dumps (ace, graphic), one tap per file.
// CommitLayers covers the whole screen. These event counts are not animation FPS.
import { readFileSync, readdirSync } from 'node:fs';
import { join, basename } from 'node:path';
import assert from 'node:assert/strict';

const dirs = process.argv.slice(2);
assert.equal(dirs.length, 2, 'pass baseline and candidate trace directories');
const windowMs = 500;
function summarize(path, pid) {
  const text = readFileSync(path, 'utf8');
  const up = new RegExp('([0-9.]+): tracing_mark_write: B[|]' + pid + '[|]H:DispatchTouchEvent [^\\n]*?type=1[|]');
  const start = Number(text.match(up)?.[1]);
  if (!Number.isFinite(start)) return null;
  const stack = [], layouts = [], commits = [];
  let measures = 0, depth = 0, since = 0, wall = 0;
  const events = /-(\d+)\s+[^\n]*?\s(\d+\.\d+): tracing_mark_write: ([BE])\|(\d+)\|([^\n]*)/g;
  for (const [, tid, time, phase, owner, label] of text.matchAll(events)) {
    const t = (Number(time) - start) * 1000;
    if (t > windowMs) continue;
    if (t >= 0 && phase === 'B' && label.startsWith('H:CommitLayers screenId:0')) commits.push(t);
    if (tid !== pid || owner !== pid) continue;
    if (phase === 'B') {
      if (t >= 0 && label.startsWith('H:CreateTaskMeasure[')) measures++;
      const layout = label.startsWith('H:FlushLayoutTask|');
      if (layout && depth++ === 0) since = Math.max(0, t);
      stack.push(layout);
    } else if (stack.pop() && --depth === 0 && t >= 0) {
      layouts.push(t - since);
    }
  }
  // Clip an unfinished layout at the sample boundary. Nested tasks count once.
  if (depth > 0) layouts.push(windowMs - since);
  wall = layouts.reduce((a, b) => a + b, 0);
  assert.ok(wall >= 0 && wall <= windowMs, path);
  return [commits.length, commits[0]?.toFixed(1) ?? '', measures, layouts.length,
    wall.toFixed(2)];
}
console.log('run,action,screen_commits,first_commit_ms,measure_tasks,layout_intervals,layout_wall_ms');
for (const dir of dirs) {
  const pid = readFileSync(join(dir,'pid'),'utf8').trim();
  assert.match(pid,/^\d+$/);
  for (const file of readdirSync(dir).filter(x => x.endsWith('.trace')).sort()) {
    const result = summarize(join(dir,file),pid);
    if (!result) { console.error('No touch-up in',file); continue; }
    console.log([basename(dir),basename(file,'.trace'),...result].join(','));
  }
}
