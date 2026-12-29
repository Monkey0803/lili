import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';

const source = name => readFileSync(new URL('../../entry/src/main/ets/player/' + name + '.ets', import.meta.url),'utf8')
  .replace(/^import .*$/gm,'').replace(/^export /gm,'').replace(/^@Observed$/gm,'');
const { Rules, SegmentRun, parseClips } = runInNewContext(stripTypeScriptTypes(source('Segments'), {mode:'transform'}) +
  '\n({Rules, SegmentRun, parseClips})');
const rules = new Rules();
const run = new SegmentRun();
const clip = (segment, category='sponsor', actionType='skip', cid='42') => ({segment, category, actionType, cid});
const parse = (...rows) => parseClips(JSON.stringify(rows),42);
const rows = parse(clip([312.583,386.528]),clip([320,400]),clip([0,500],'sponsor','full'),
  clip([5,5],'poi_highlight','poi'),clip([0,1],'exclusive_access'),clip([1,2],'sponsor','skip','43'),
  clip([-1,0]),clip([1,1]),null,clip([500,510]));
assert.equal(rows.length,5);
run.configure(rows,450000,rules);
assert.equal(run.visible.length,0);
rules.enabled=true;
run.configure(rows,450000,rules);
assert.equal(run.visible.length,4);
assert.equal(run.tick(1000),-1);
assert.equal(run.tick(312582),-1);
assert.equal(run.tick(312583),386528);
run.settle(false);
assert.equal(run.tick(312584),-1);
run.tick(0);
assert.equal(run.tick(330000),400000);
run.settle(true);
run.tick(400000);
assert.equal(run.tick(330000),-1);
rules.modes[0]=0;
assert.equal(run.tick(330000),400000);
run.settle(true);
assert.equal(run.tick(330000),-1);
run.tick(0);
run.inspect(330000);
assert.equal(run.tick(330000),-1);
rules.modes[0]=2;
run.configure(parse(clip([1,3]),clip([3,4],'selfpromo','mute')),4000,rules);
run.tick(1000);
assert.equal(run.manual.end,3000);
run.tick(3000);
assert.ok(run.muted);
run.tick(4000);
assert.ok(!run.muted);
run.tick(3100);
assert.ok(!run.muted);
rules.minimum=5;
run.tick(1000);
assert.equal(run.manual,undefined);
console.log('PASS segment parsing, overlap, retries, manual, mute and replay');

const pending = [];
const http = {
  RequestMethod: {GET:'GET', POST:'POST'}, HttpDataType: {STRING:'string'},
  createHttp: () => ({
    request: (url,options) => new Promise((resolve,reject) => pending.push({url,options,resolve,reject})),
    destroy() {}
  })
};
const api = runInNewContext(stripTypeScriptTypes([source('Segments'),source('../data/Transport'),
  source('SegmentService')].join('\n'))+'\n({SegmentService,useSession,Clip,draftError})',{http,encodeURIComponent,util:{generateRandomUUID:()=> 'a'.repeat(32)}});
api.useSession('private',()=>assert.fail('must not log out'));
const service = new api.SegmentService();
const reply = (request, result='[]', responseCode=200) => request.resolve({result,responseCode,header:{'content-type':'text/plain'}});
const first = service.load('BV123',42);
const old = pending.shift();
assert.equal(old.options.header.Cookie,undefined);
assert.equal(old.options.header.Referer,undefined);
assert.equal(old.options.maxRedirects,0);
assert.equal(new URL(old.url).searchParams.get('cid'),'42');
assert.equal(JSON.parse(new URL(old.url).searchParams.get('categories')).length,12);
const next = service.load('BV123',43);
reply(pending.shift(),JSON.stringify([clip([2,3],'sponsor','skip','43')]));
await next;
reply(old);
await first;
assert.equal(service.rows[0].start,2000);
const disabled = service.load('BV123',42);
service.clear();
reply(pending.shift(),JSON.stringify([clip([1,2])]));
await disabled;
assert.equal(service.rows.length,0);
for (let i=0;i<3;i++) {
  const task = service.load('BV123',42);
  reply(pending.shift(),'unauthorized',401);
  await task;
  assert.equal(service.status,'查询失败');
}
await service.load('BV123',42);
assert.equal(pending.length,0);
const retry = service.load('BV123',42,true);
reply(pending.shift(),'Not Found',404);
await retry;
assert.equal(service.status,'');
console.log('PASS anonymous lookup, late response, disable, cooldown and manual recovery');

const repeated = clip([0,3]);
assert.equal(parse(repeated,repeated).length,1);
const once = new SegmentRun();
const enhanced = new Rules();
enhanced.enabled = true;
assert.deepEqual([...enhanced.modes],[1,1,3,1,3,3,3,3,3,3,3,3]);
once.configure(parse(repeated),2000,enhanced);
assert.equal(once.tick(0),2000);
assert.equal(once.tick(100),-1);
once.settle(true);
once.tick(2000);
once.configure(parse(repeated),2000,enhanced);
assert.equal(once.tick(0),-1);
enhanced.modes[0] = 4;
once.configure(parse(repeated),2000,enhanced);
assert.equal(once.visible.length,0);
console.log('PASS duplicate markers, policy defaults, pending seek, quality switch and disabled category');

// Exercise the page's real lifecycle handlers with deterministic player and HTTP doubles.
const page = source('WatchPage');
const handlers = page.slice(page.indexOf('  @State private segments:'),page.indexOf('  @State points:'))
  .replace(/@State /g,'');
const lookups = [];
const Watch = runInNewContext(stripTypeScriptTypes(source('Segments') + '\n' + source('SegmentService') +
  '\nclass Watch {\n' + handlers + '\n}') + '\nWatch', {
  requestSegments: (bv,cid) => new Promise(resolve => lookups.push({bv,cid,resolve}))
});
const watch = new Watch();
const seek = [];
let mute = false;
let enabled = false;
Object.assign(watch,{
  video: {bvid:'BV123',parts:[{cid:42},{cid:43}]},part:0,drag:-1,
  currentCid(){return this.video.parts[this.part].cid},
  player:{ready:true,playing:true,duration:60000,segmentMute(value){mute=value},
    seek(ms,done){seek.push(ms);done(true)}},
  recent:{setting:()=>enabled,option:()=>0,segmentModes:(_,modes)=>modes}
});
watch.loadClips();
assert.equal(lookups.length,0);
enabled=true;
watch.refreshRules();
watch.checkClips(1100);
assert.deepEqual(seek,[]);
watch.part=1;
watch.loadClips();
const [a,b]=lookups.splice(0);
b.resolve(JSON.stringify([clip([1,2],'sponsor','skip','43'),clip([3,4],'sponsor','mute','43')]));
await new Promise(resolve=>setImmediate(resolve));
a.resolve(JSON.stringify([clip([1,5])]));
await new Promise(resolve=>setImmediate(resolve));
watch.drag=1200;
watch.checkClips(1200);
watch.drag=-1;
watch.player.preview=true;
watch.checkClips(1200);
assert.deepEqual(seek,[]);
watch.player.preview=false;
watch.checkClips(1200);
assert.deepEqual(seek,[2000]);
watch.player.duration=61000;
watch.checkClips(2000);
watch.checkClips(1200);
assert.deepEqual(seek,[2000]);
watch.checkClips(3200);
assert.equal(mute,true);
enabled=false;
watch.refreshRules();
assert.equal(mute,false);
assert.equal(watch.markers.length,0);
watch.video.seasonId=2;
enabled=true;
watch.refreshRules();
assert.equal(lookups.length,0);
console.log('PASS disabled, slow and stale query, drag, preview, quality, unmute and series isolation');

const offline = service.load('BV123',42);
pending.shift().reject(new Error('offline'));
await offline;
assert.equal(service.status,'查询失败');
assert.equal(service.rows.length,0);
console.log('PASS offline response is isolated from playback');

const storage = new Map();
const prefs = { getSync:(k,v)=>storage.get(k) ?? v, putSync:(k,v)=>storage.set(k,v),
  deleteSync:k=>storage.delete(k), flush:async()=>{} };
const load = service.load('BVtest',42,true);
reply(pending.shift(), JSON.stringify([{...clip([1,2]), UUID:'real-id'}]));
await load;
const draft = (a,b) => new api.Clip(0,'skip',a,b,'');
for (const c of [draft(-1,1),draft(0,0),draft(1,1001),draft(2000,3001),draft(2500,2499)]) {
  assert.ok(api.draftError(c,3000,service.rows));
}
assert.equal(api.draftError(draft(0,1000),3000,service.rows),'');
assert.equal(api.draftError(draft(2000,3000),3000,service.rows),'');
const submission = service.contribute(prefs,'private',draft(0,1000),3000);
assert.match(await service.contribute(prefs,'private',draft(0,1000),3000),/正在提交/);
const post = pending.shift();
assert.equal(post.options.method,'POST');
assert.equal(post.options.header['Content-Type'],'application/json');
assert.ok(!JSON.stringify(post).includes('private'));
assert.equal(post.options.maxRedirects,0);
assert.deepEqual(JSON.parse(post.options.extraData).segments,[{category:'sponsor',actionType:'skip',segment:[0,1]}]);
post.reject(new Error('timeout'));
assert.match(await submission,/未确认/);
assert.match(await service.contribute(prefs,'private',draft(0,1000),3000),/未确认/);
assert.equal(pending.length,0);
const vote = service.contribute(prefs,'private',service.rows[0],3000,0);
await new Promise(resolve=>setImmediate(resolve));
const ballot = pending.shift();
assert.ok(ballot.url.endsWith('/voteOnSponsorTime'));
assert.deepEqual(JSON.parse(ballot.options.extraData),{userID:'a'.repeat(64),UUID:'real-id',type:0});
reply(ballot);
assert.equal(await vote,'投票成功');
assert.match(await service.contribute(prefs,'private',service.rows[0],3000,-1,2),/匹配/);
const correction = service.contribute(prefs,'private',service.rows[0],3000,-1,5);
await new Promise(resolve=>setImmediate(resolve));
const changed = pending.shift();
assert.deepEqual(JSON.parse(changed.options.extraData),{userID:'a'.repeat(64),UUID:'real-id',category:'intro'});
reply(changed,'forbidden',403);
assert.match(await correction,/拒绝/);
const conflict = service.contribute(prefs,'another',draft(2000,3000),3000);
await new Promise(resolve=>setImmediate(resolve));
reply(pending.shift(),'exists',409);
assert.match(await conflict,/已存在/);
assert.match(await service.contribute(prefs,'another',draft(2000,3000),3000),/已存在/);
assert.equal(pending.length,0);
const stale = service.contribute(prefs,'private',draft(2000,3000),3000);
service.clear();
await stale;
assert.equal(pending.length,0);
watch.video.seasonId=0;
watch.player.position=100;
watch.active=true;
watch.player.setPlaying = value=>watch.player.playing=value;
watch.previewClip(draft(2000,3000));
assert.equal(seek.at(-1),2000);
watch.checkClips(2200);
assert.equal(seek.at(-1),2000);
watch.restoreClip();
assert.equal(seek.at(-1),100);
assert.equal(watch.player.playing,true);
assert.equal(watch.clipPreview,undefined);
watch.player.playing=false;
watch.previewClip(draft(2000,3000));
watch.checkClips(3000);
assert.equal(watch.player.playing,false);
assert.equal(seek.at(-1),100);
console.log('PASS segment boundaries, voting, ambiguous writes, stale reservation and preview cancellation');
