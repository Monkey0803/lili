import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';

function samples(path) {
  const log = readFileSync(path, 'utf8');
  const rounds = log.split(/Lili benchmark round=/).slice(1);
  assert.equal(rounds.length, 6);
  if (!log.includes('Lili benchmark complete')) {
    console.warn(path, 'missing end marker, requiring all six first frames and positions');
  }
  return rounds.map((round, i) => {
    const target = i % 2 ? 123000 : 135000;
    const cid = i % 2 ? 202978442 : 44523063872;
    assert.equal(parseInt(round, 10), i + 1);
    assert.ok(round.includes('Lili open cid=' + cid + ' target=0 resume=' + target + ' play=true'));
    assert.doesNotMatch(round, /Lili retry in=/, 'Retry resets the first-frame clock');
    const frames = [...round.matchAll(/Lili frame (\w+ \d+x\d+) firstMs=(\d+)(?: actualMs=(\d+))?/g)];
    assert.equal(frames.length, 1, 'Expected one frame per round, round ' + (i + 1));
    const [, format, elapsed, actual] = frames[0];
    const position = Number(actual ?? round.match(/Lili seekDone=(\d+)/)?.[1]);
    assert.ok(Math.abs(position - target) <= 250, 'Unexpected resume position ' + position);
    return { format, time: Number(elapsed) };
  });
}

const paths = process.argv.slice(2);
assert.ok(paths.length && paths.length % 2 === 0, 'Expected pairs of before.log after.log');
const before = paths.filter((_, i) => i % 2 === 0).flatMap(samples);
const after = paths.filter((_, i) => i % 2 === 1).flatMap(samples);
for (const parity of [0, 1]) {
  const group = rows => rows.filter((_, i) => i % 2 === parity);
  const formats = new Set([...group(before), ...group(after)].map(row => row.format));
  assert.equal(formats.size, 1, 'Playback formats differ');
  const times = rows => group(rows).map(row => row.time);
  const median = rows => {
    const sorted = times(rows).sort((a, b) => a - b);
    const mid = Math.floor(sorted.length / 2);
    return sorted.length % 2 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2;
  };
  const reduction = 100 * (1 - median(after) / median(before));
  console.log([...formats][0], times(before), times(after), median(before), median(after), reduction.toFixed(1) + '%');
}
