import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';
const source = readFileSync(new URL('../../entry/src/main/ets/player/Timeline.ets', import.meta.url), 'utf8')
  .replace(/^import .*$/gm, '').replace(/^export /gm, '').replace(/^@Observed$/gm, '');
const { parsePosition, PlayedRanges, Storyboard, heatSamples } = runInNewContext(stripTypeScriptTypes(source) +
  '\n({parsePosition, PlayedRanges, Storyboard, heatSamples})');
for (const [input, ms] of [['0',0],['1：05',65000],['25:01:01',90061000],['1:60',-1],['-2',-1],['',-1],['1::1',-1]]) {
  assert.equal(parsePosition(input, 90061000), ms);
}
assert.equal(parsePosition('1:00',59999),-1);
const seen = new PlayedRanges();
[0,1,2,8,9,2,3].forEach((s,i) => seen.sample(s*1000,true,1,i*1000));
assert.equal(JSON.stringify(seen.rows),'[{"start":0,"end":3000},{"start":8000,"end":9000}]');
const board = new Storyboard();
board.cols = 2;
board.urls = ['1','2'];
board.times = [0,10,20,30];
assert.equal(board.sheet(19999),'1');
assert.equal(board.sheet(20000),'2');
assert.equal(board.frame(999999),3);
const data = {step_sec:1,events:{default:[1,2]}};
assert.equal(heatSamples(JSON.stringify(data),2000)[0],0.5);
assert.equal(heatSamples(JSON.stringify({modules:[{name:'pbp',params:{data}}]}),2000)[95],1);
console.log('PASS timeline seeking, watched ranges, sprites and heatmap');
