import { connection } from '@kit.NetworkKit';
import { clearStartup, detail, warmStream, QUALITIES, Part, VideoInfo } from '../data/Bili';
import { mediaPrefix, prefixRoute } from '../data/MediaPrefix';
import { StartupBudget } from '../data/StartupCache';
import { Recent } from '../data/Recent';
import { EntryItem } from '../data/LibraryEntry';
import { VideoTarget } from './VideoRoute';

interface Candidate {
  id: string;
  cid: number;
  ep: number;
  home: boolean;
}

class Startup {
  private visible: Map<string, Candidate> = new Map<string, Candidate>();
  private timer: number = -1;
  private version: number = 0;
  private recent?: Recent;
  private uid: string = '';
  private active: boolean = true;
  private listener?: connection.NetConnection;
  private attempted: Map<string, number> = new Map<string, number>();
  private waiting: boolean = false;
  private busy: boolean = false;
  private working: boolean = false;
  private pressed: string = '';
  private pressedAt: number = 0;

  bind(recent: Recent, uid: string): void {
    this.reset();
    this.recent = recent;
    this.uid = uid;
    if (this.listener) { return; }
    try {
      const listener = connection.createNetConnection();
      let previous = prefixRoute();
      this.listener = listener;
      const change = (): void => {
        if (listener !== this.listener) { return; }
        previous = prefixRoute();
        this.stop();
        clearStartup();
        this.schedule();
      };
      listener.on('netLost', change);
      listener.on('netAvailable', change);
      listener.on('netCapabilitiesChange', () => {
        const next = prefixRoute();
        if (previous ? !previous.matches(next) : !!next) { change(); }
      });
      listener.register((err) => {
        if (err && this.listener === listener) { this.listener = undefined; this.stop(); this.schedule(); }
      });
    } catch (_) { this.listener = undefined; }
  }

  buffering(waiting: boolean): void {
    if (this.waiting === waiting) { return; }
    this.waiting = waiting;
    if (waiting) { this.stop(); } else { this.schedule(); }
  }

  scroll(): void {
    this.stop();
    this.schedule();
  }

  foreground(value: boolean): void {
    this.active = value;
    if (!value) { this.stop(); clearStartup(); }
    else { this.schedule(); }
  }

  dispose(): void {
    this.reset();
    try { this.listener?.unregister(() => {}); } catch (_) {}
    this.listener = undefined;
    this.recent = undefined;
  }

  private reset(): void {
    this.stop();
    this.visible.clear();
    this.attempted.clear();
    this.waiting = false;
    clearStartup();
  }

  private stop(): void {
    this.pressed = '';
    ++this.version;
    clearTimeout(this.timer);
    mediaPrefix.cancel();
  }

  show(id: string, visible: boolean, cid: number = 0, ep: number = 0, home: boolean = false): void {
    if (!id || (!ep && !/^(BV[0-9a-zA-Z]+|av\d+)$/.test(id))) { return; }
    const key = ep ? 'ep' + ep : id;
    if (visible) { this.visible.set(key, { id: id, cid: cid, ep: ep, home: home }); }
    else { this.visible.delete(key); }
    this.stop();
    this.schedule();
  }

  private schedule(): void {
    if (this.waiting || !this.active || !this.visible.size || !this.recent || this.working) { return; }
    const start = Date.now();
    clearTimeout(this.timer);
    this.timer = setTimeout(() => {
      this.busy = Date.now() - start > 440;
      this.run(this.version);
    }, 380);
  }

  private async run(version: number): Promise<void> {
    if (this.working || version !== this.version) { return; }
    this.working = true;
    try {
      const recent = this.recent;
      if (!recent) { return; }
      const route = this.listener ? prefixRoute() : undefined;
      const count = !route || route.limited ? 1 : mediaPrefix.budget.count(this.busy);
      const size = count === 1 ? StartupBudget.mobileBytes : (count === 6 ? 2048 : 1024) * 1024;
      const list = Array.from(this.visible.values()).slice(0, count);
      for (const item of list) {
        if (this.version !== version) { break; }
        try {
          const video = item.ep ? undefined : await detail(item.id, true);
          if (this.version !== version) { break; }
          const cid = item.ep ? item.cid : this.resolveCid(video!, item.cid || this.savedCid(video!.bvid));
          if (!cid) { continue; }
          const url = await this.source(video?.bvid || item.id, cid, item.ep);
          if (this.version !== version) { break; }
          const key = item.ep ? 'ep' + item.ep : item.id;
          if (!this.attempted.has(key)) { this.attempted.set(key, Date.now()); }
          if (this.attempted.size > 12) { this.attempted.delete(Array.from(this.attempted.keys())[0]); }
          if (route && (!route.mobile || item.home) && url && !this.resuming(item)) {
            await mediaPrefix.load(url, size, route, () => recent.reserveMobilePrefix(), () => version === this.version);
          }
        } catch (_) {} // Speculation must never show a playback error.
      }
    } finally {
      this.working = false;
      if (version !== this.version) { this.schedule(); }
    }
  }

  private resuming(item: Candidate): boolean {
    if (!this.recent?.setting(this.uid, 'resume', true)) { return false; }
    return this.recent.read(this.uid).some((v: EntryItem) =>
      (item.ep ? v.epId === item.ep : v.id === item.id) && v.progress > 0);
  }

  private savedCid(id: string): number {
    if (!this.recent?.setting(this.uid, 'resume', true)) { return 0; }
    return this.recent.read(this.uid).find((v: EntryItem) => v.id === id && v.progress > 0)?.cid || 0;
  }

  private resolveCid(video: VideoInfo, cid: number): number {
    return cid && video.parts.some((v: Part) => v.cid === cid) ? cid : video.cid;
  }

  private source(id: string, cid: number, ep: number): Promise<string> {
    return warmStream(id, cid, ep, this.recent?.playbackQuality(this.uid, !!prefixRoute()?.mobile, QUALITIES) || 0,
      this.recent?.option(this.uid, 'codec', [0, 1, 2, 3], 0) || 0);
  }

  private prepare(target: VideoTarget, touch: boolean): void {
    const token = this.version;
    const id = target.bvid;
    const request = detail(id, true);
    const preferred = target.cid || this.savedCid(id);
    const early = id.startsWith('BV') ? (preferred || target.hintCid || 0) : 0;
    if (early) { this.source(id, early, 0).catch(() => {}); }
    if (!touch) { console.info('Lili startup earlyCid=' + !!early); }
    request.then((video: VideoInfo) => {
      if (token !== this.version || (touch && this.pressed !== id)) { return; }
      if (touch && prefixRoute()?.limited !== false) { return; }
      const cid = this.resolveCid(video, preferred || (video.bvid !== id ? this.savedCid(video.bvid) : 0));
      if (cid && (cid !== early || video.bvid !== id)) { this.source(video.bvid, cid, 0).catch(() => {}); }
    }).catch(() => {});
  }

  press(video: VideoInfo): void {
    this.pressed = '';
    if (!this.active || this.waiting || !this.listener || !video.bvid ||
      !this.recent?.setting(this.uid, 'startPlay', true)) { return; }
    const route = prefixRoute();
    if (!route || route.limited || route.mobile) {
      console.info('Lili touch skipped=' + (!route ? 'unknown' : 'limited'));
      return;
    }
    console.info('Lili touch warm=true');
    this.pressed = video.bvid;
    this.pressedAt = Date.now();
    this.prepare({ bvid: video.bvid, hintCid: video.cid }, true);
  }

  cancelPress(): void {
    this.pressed = '';
  }

  open(target: VideoTarget, info?: VideoInfo, clicked: number = Date.now()): void {
    const lead = this.pressed === target.bvid ? clicked - this.pressedAt : 0;
    this.stop();
    this.visible.clear();
    const part = info?.parts.find((p: Part) => p.cid === target.cid);
    const time = this.attempted.get(part?.epId ? 'ep' + part.epId : target.bvid);
    const hit = time !== undefined && Date.now() - time < 20000;
    mediaPrefix.budget.record(hit);
    this.attempted.clear();
    console.info('Lili click prefetched=' + hit + ' touchLeadMs=' + lead + ' click=' + clicked);
    if (part?.epId) {
      this.source(part.bvid || target.bvid, part.cid, part.epId).catch(() => {});
    } else if (!target.seasonId && !info) {
      this.prepare(target, false);
    }
  }
}

export const startup = new Startup();
