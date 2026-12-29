import core from 'liblili.so';
import { Line, segment } from '../data/Bili';
import { arrange, Cue, DanmakuStyle } from './Danmaku';
import { PortraitMask } from './PortraitMask';

const SEGMENT_MS: number = 360000;

@Observed
export class DanmakuPage {
  rows: Line[] = [];
  message: string = '';
  index: number = -1;
}

export class Barrage {
  page: DanmakuPage = new DanmakuPage();
  surface: () => string = () => '';
  private mask: PortraitMask = new PortraitMask();
  private posted: Line[] = [];
  private removed: Set<string> = new Set();
  private lifetime: number = 0;

  sent(line: Line): void {
    this.posted.push(line);
    this.refresh();
  }

  remove(id: string): void {
    this.removed.add(id);
    this.crossing = this.crossing.filter((v: Line) => v.id !== id);
    this.refresh();
  }

  private refresh(): void {
    const rows = this.lines.filter((line: Line) => !line.id || !this.removed.has(line.id));
    this.posted.forEach((line: Line) => {
      if (Math.floor(line.at / SEGMENT_MS) + 1 === this.loaded && !this.removed.has(line.id ?? '') &&
        !rows.some((v: Line) => !!v.id && v.id === line.id)) { rows.push(line); }
    });
    this.page.rows = rows.sort((a: Line, b: Line) => a.at - b.at);
    this.layout();
  }

  ensure(cid: number, ms: number): void {
    const index = Math.floor(ms / SEGMENT_MS) + 1;
    if (index !== this.loaded || this.failed) { this.fetch(cid, index); }
  }

  canvas: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private loaded: number = -1;
  private version: number = 0;
  private height: number = 0;
  private lines: Line[] = [];
  private crossing: Line[] = [];
  private style: DanmakuStyle = new DanmakuStyle();
  private cues: Cue[] = [];
  private last: number = -1;
  private top: number = 0;
  private bottom: number = 0;
  private width: number = 0;
  private logged: boolean = false;
  failed: boolean = false;
  status: (message: string) => void = () => {};

  private layoutKey: string = '';

  configure(style: DanmakuStyle): void {
    const key = style.size + ':' + style.area + ':' + style.speed + ':' + JSON.stringify(style.blocked) +
      ':' + JSON.stringify(style.patterns) + ':' + style.level + ':' + style.merge + ':' + style.advanced;
    if (!style.protect) { this.mask.clear(); }
    this.style = style;
    if (key !== this.layoutKey) { this.layoutKey = key; this.layout(); }
    this.last = -1;
  }

  private layout(): void {
    const ctx = this.canvas;
    const visible = this.crossing.length ? this.crossing.concat(this.page.rows) : this.page.rows;
    if (!visible.length) { this.cues = []; this.last = -1; return; }
    ctx.font = 'bold ' + this.style.size + 'vp sans-serif';
    this.cues = arrange(visible, ctx.height, this.style, (s: string) => ctx.measureText(s).width);
    this.lifetime = this.cues.reduce((max: number, cue: Cue) =>
      Math.max(max, cue.motion?.duration ?? (ctx.width + cue.width) * 1000 / this.style.speed), 0);
    this.last = -1;
  }

  reset(): void {
    this.mask.clear();
    this.page.rows = [];
    this.page.index = -1;
    this.page.message = '';
    this.posted = [];
    this.removed.clear();
    this.lines = [];
    this.crossing = [];
    this.loaded = -1;
    this.last = -1;
    this.cues = [];
    this.version++;
    this.logged = false;
    core.clock(-1, false, 1);
  }

  private async fetch(cid: number, index: number): Promise<void> {
    this.failed = false;
    this.status('');
    // Carry only active motion into the next layout, without duplicating it in the new list.
    if (index !== this.loaded) {
      const boundary = (index - 1) * SEGMENT_MS;
      this.crossing = index === this.loaded + 1 ? this.page.rows.filter((row: Line) =>
        !!row.motion && row.at < boundary && row.at + row.motion.duration > boundary) : [];
    }
    this.loaded = index;
    this.page.index = index;
    this.page.rows = [];
    this.page.message = '加载中…';
    const token = ++this.version;
    this.lines = [];
    this.layout();
    try {
      const lines: Line[] = await segment(cid, index);
      if (token !== this.version) { return; }
      this.lines = lines;
      this.page.message = '';
      this.refresh();
      console.info('Lili Rust decoded=' + lines.length + ' placed=' + this.cues.length + ' segment=' + index);
      this.status(lines.length ? '' : '本段暂无弹幕');
    } catch (_) {
      if (token === this.version) {
        this.failed = true;
        this.page.message = '弹幕加载失败';
        this.status('弹幕加载失败');
      }
    }
  }

  render(cid: number, ms: number, playing: boolean, enabled: boolean, rate: number,
    top: number = 0, bottom: number = 0): void {
    const ctx = this.canvas;
    const width = ctx.width;
    if (!width) { return; }
    const t = enabled ? core.clock(ms, playing, rate) : -2;
    if (width !== this.width || ctx.height !== this.height) {
      this.width = width;
      this.height = ctx.height;
      this.layout();
    }
    if (t === this.last && top === this.top && bottom === this.bottom) { return; }
    this.top = top;
    this.bottom = bottom;
    this.last = t;
    ctx.clearRect(0, 0, width, ctx.height);
    if (!enabled) { return; }
    const index = Math.floor(ms / SEGMENT_MS) + 1;
    if (index !== this.loaded) { this.fetch(cid, index); }
    ctx.font = 'bold ' + this.style.size + 'vp sans-serif';
    ctx.globalAlpha = this.style.opacity / 100;
    ctx.strokeStyle = '#AA000000';
    ctx.lineWidth = 2;
    let start = 0;
    let end = this.cues.length;
    while (start < end) {
      const mid = Math.floor((start + end) / 2);
      if (this.cues[mid].at < t - this.lifetime) { start = mid + 1; } else { end = mid; }
    }
    for (let i = start; i < this.cues.length; i++) {
      const cue = this.cues[i];
      if (cue.at > t) { break; }
      const motion = cue.motion;
      if (motion) {
        const elapsed = t - cue.at;
        if (elapsed >= motion.duration) { continue; }
        const fraction = Math.min(1, Math.max(0, (elapsed - motion.delay) / motion.movement));
        ctx.save();
        ctx.globalAlpha = this.style.opacity / 100 * (motion.from + (motion.to - motion.from) * elapsed / motion.duration);
        ctx.translate(width * (motion.x + (motion.endX - motion.x) * fraction),
          ctx.height * (motion.y + (motion.endY - motion.y) * fraction));
        ctx.rotate(-motion.rotation);
        ctx.fillStyle = this.style.white ? '#FFFFFF' : cue.color;
        ctx.strokeText(cue.text, 0, this.style.size);
        ctx.fillText(cue.text, 0, this.style.size);
        ctx.restore();
        continue;
      }
      const x = width - (t - cue.at) * this.style.speed / 1000;
      if (x < -cue.width) { continue; }
      const y = this.style.size + 3 + (this.style.size + 8) * cue.lane;
      // Keep lane positions stable while the transport controls fade in and out.
      if (y - this.style.size < top || y + 3 > ctx.height - bottom) { continue; }
      ctx.strokeText(cue.text, x, y);
      ctx.fillStyle = this.style.white ? '#FFFFFF' : cue.color;
      ctx.fillText(cue.text, x, y);
      if (!this.logged && x < width - 15) {
        this.logged = true;
        console.info('Lili danmaku visible at ' + Math.floor(t));
      }
    }
    if (this.style.protect && this.cues.length) {
      this.mask.draw(ctx, this.surface(), ms, () => { this.last = -1; });
    }
  }
}
