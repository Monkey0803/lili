import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';
const source = readFileSync(new URL('../../entry/src/main/ets/player/WatchGesture.ets', import.meta.url), 'utf8');
const { HoldPath, Swipe, ratioKey, verticalZone } = runInNewContext(stripTypeScriptTypes(
  source.replace(/^export /gm, '') + '\n({HoldPath, Swipe, ratioKey, verticalZone})'));
for (const sign of [-1, 1]) {
  const hold = new HoldPath();
  hold.begin(100, 120, 6, 200);
  hold.move(100 + sign * 5, 80, 10);
  assert.equal(hold.index, 8);
  assert.equal(hold.confirm, false);
  hold.move(100 + sign * 60, 80, 10);
  assert.equal(hold.confirm, true);
  hold.move(100, 80, 10);
  assert.equal(hold.confirm, false);
  assert.equal(hold.index, 8);
  hold.move(100, 500, 10);
  assert.equal(hold.index, 0);
  hold.move(100, -500, 10);
  assert.equal(hold.index, 10);
}
assert.deepEqual([39,40,41,59,60,61].map(x=>verticalZone(x,100)), ['亮度','','','','','音量']);
const slow = new Swipe(), fast = new Swipe();
assert.ok(slow.delta(30,50) < fast.delta(30,900));
assert.equal(fast.delta(30,0),0);
assert.ok(fast.delta(28,-10)<0);
assert.equal(fast.fine,true);
assert.equal(ratioKey('A',0,12),ratioKey('B',0,12));
assert.notEqual(ratioKey('A',0,0),ratioKey('B',0,0));
assert.notEqual(ratioKey('A',12,0),ratioKey('A',0,12));
console.log('PASS hold, reversal, zones, speed and ratio scopes');

// Exercise actual page callbacks, including release vs cancellation and second-finger takeover.
const page = readFileSync(new URL('../../entry/src/main/ets/player/WatchPage.ets', import.meta.url), 'utf8');
const methods = ['available','surfaceTouch','beginHold','moveHold','pinch','applyAspect','restoreAspect',
  'hideForGesture','restoreAfterGesture','cancelGesture','updatePan','finishPan','unlockSpeed']
  .map(name => page.match(new RegExp('^  private ' + name + '\\([\\s\\S]*?^  }', 'm'))[0]);
const RATES = [0.5,0.75,1,1.25,1.5,1.75,2,2.5,3,3.5,4];
const TouchType = {Down:1,Move:2,Up:3,Cancel:4};
const { Watch, AspectChoice } = runInNewContext(stripTypeScriptTypes(
  source.replace(/^export /gm, '') + '\nclass Watch {\n' + methods.join('\n') + '\n}\n({Watch, AspectChoice})'),
  {RATES, TouchType, RATIOS:['原始','裁切填满'], clearTimeout, pulse(){}, LEVEL_TRAVEL:360, timeLabel:String});
const prefs = new Map(), seeks = [];
const watch = Object.assign(new Watch(), {
  path: new HoldPath(), aspect: new AspectChoice(), active:true, widthVp:400, heightVp:200,
  uid:'A', video:{bvid:'video1',seasonId:0,collectionId:19}, controls:true, panKind:'', drag:-1,
  recent:{option:(uid,key,allowed,fallback)=>prefs.get(uid+key)??fallback,
    saveOption:(uid,key,value)=>prefs.set(uid+key,value)},
  player:{ready:true,playing:true,rate:1.5,position:50000,duration:600000,
    boost(active){this.boosting=active;this.rate=active?2:1.5},
    scrubRate(rate){this.rate=rate;return true},finishBoost(lock){this.boosting=false;this.rateLocked=lock;if(!lock)this.rate=1.5},
    unlockRate(){this.rateLocked=false;this.rate=1.5;return true},
    setRatio(mode){return mode!==5},seek(value){seeks.push(value)}},
  mediaVolume:{reset(){}},hideTimer:{cancel(){}},reveal(){this.controls=true},feedback(text){this.hint=text}
});
const touch=(type,x,y,other)=>watch.surfaceTouch({type,touches:[{x,windowX:x,windowY:y},...(other?[{windowX:other,windowY:y}]:[])]});
for (const visible of [true,false]) {
  for (const cancel of [true,false]) {
    watch.controls=visible;
    touch(1,100,120);
    watch.beginHold();
    assert.equal(watch.controls,false);
    touch(2,100,80);
    assert.equal(watch.player.rate,3);
    touch(2,170,80);
    assert.equal(watch.confirming,true);
    touch(cancel?4:3,170,80);
    assert.equal(watch.controls,visible);
    assert.equal(!!watch.player.rateLocked,!cancel);
    if (!cancel) {touch(1,130,120);watch.beginHold();touch(3,130,120)}
    assert.equal(watch.player.rate,1.5);
  }
}
watch.restoreAspect();
assert.ok(watch.applyAspect(4,false));
touch(1,90,120);
watch.beginHold();
touch(1,90,120,185);
touch(2,90,120,255);
assert.equal(watch.player.boosting,false);
assert.equal(watch.ratio,1);
watch.video.bvid='video2';
watch.aspect=new AspectChoice();
watch.restoreAspect();
assert.equal(watch.ratio,1);
touch(1,70,100);
touch(1,70,100,255);
touch(2,70,100,185);
assert.equal(watch.ratio,4);
assert.equal(watch.applyAspect(5,false),false);
watch.restoreAspect();
assert.equal(watch.ratio,4);
watch.uid='B';watch.restoreAspect();assert.equal(watch.ratio,0);
watch.uid='A';watch.video.collectionId=0;watch.restoreAspect();assert.equal(watch.ratio,0);
for (const mirrored of [true,false]) {
  watch.player.mirrored=mirrored;
  touch(1,200,100);touch(2,240,100);
  watch.updatePan({offsetX:mirrored?-40:40,offsetY:0,velocityX:200});
  assert.ok(watch.drag>50000);
  watch.finishPan();
  touch(1,200,100);touch(2,160,100);
  watch.updatePan({offsetX:40,offsetY:0,velocityX:200});
  touch(4,160,100);
  watch.finishPan();
}
assert.equal(seeks.length,2);
assert.equal(seeks[0],seeks[1]);
console.log('PASS controls, hold release, cancellation, pinch takeover, independent persisted ratios and mirrored seek');

const read = name => readFileSync(new URL('../../entry/src/main/ets/' + name + '.ets', import.meta.url),'utf8')
  .replace(/^import .*$/gm,'').replace(/^export /gm,'');
const data = new Map();
const storage = {
  getSync: (k,d)=>data.get(k)??d, putSync: (k,v)=>data.set(k,v),
  getAllSync: ()=>Object.fromEntries(data), deleteSync: k=>data.delete(k), flush: async()=>{}
};
const Recent = runInNewContext(stripTypeScriptTypes(['PreferenceStore','UserPreferences','WatchHistory','Recent']
  .map(name=>read('data/'+name)).join('\n')+'\nRecent'),{preferences:{getPreferencesSync:()=>storage}});
const recent = new Recent();
recent.init({});
const settings = read('personal/SettingsPage');
const Settings = runInNewContext(stripTypeScriptTypes(
  settings.slice(settings.indexOf('const IMMERSIVE'),settings.indexOf('const SETTINGS')) +
  'class Settings {\n' + ['aboutToAppear','private select'].map(name=>
    settings.match(new RegExp('^  '+name+'\\([\\s\\S]*?^  }','m'))[0]).join('\n') + '\n}\nSettings'),
  {
    HOLD_RATES: RATES.filter(v => v > 1), RATES, QUALITIES: [0],
    styleFrom: value => value, readStyle: value => value
  });
const enter = uid => {
  const view = Object.assign(new Settings(), {
    section: '播放设置', uid, recent, holdRate: 2,
    getUIContext: () => ({ getHostContext: () => undefined })
  });
  view.aboutToAppear();
  return view;
};
enter('12').select('长按倍速',5);
assert.equal(enter('12').holdRate,3);
assert.equal(enter('112').holdRate,2);
const key = ratioKey('abc',0,0);
recent.saveOption('12',key,10);
recent.saveOption('112',key,6);
recent.clear('12');
assert.equal(enter('12').holdRate,2);
assert.equal(recent.option('12',key,AspectChoice.values,0),0);
assert.equal(recent.option('112',key,AspectChoice.values,0),6);
console.log('PASS playback settings reopen and account-specific gesture cleanup');
