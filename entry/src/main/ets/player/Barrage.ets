import core from 'liblili.so';
import { Line, segment } from '../data/Bili';
import { arrange, Cue, DanmakuStyle } from './Danmaku';

export class Barrage {
  canvas: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private loaded: number = -1;
  private version: number = 0;
  private height: number = 0;
  private lines: Line[] = [];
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
    const key = style.size + ':' + style.area + ':' + style.speed + ':' + JSON.stringify(style.blocked);
    this.style = style;
    if (key !== this.layoutKey) { this.layoutKey = key; this.layout(); }
    this.last = -1;
  }

  private layout(): void {
    const ctx = this.canvas;
    if (!this.lines.length) { this.cues = []; this.last = -1; return; }
    ctx.font = 'bold ' + this.style.size + 'vp sans-serif';
    this.cues = arrange(this.lines, ctx.height, this.style, (s: string) => ctx.measureText(s).width);
    this.last = -1;
  }

  reset(): void {
    this.lines = [];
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
    this.loaded = index;
    const token = ++this.version;
    this.lines = [];
    this.cues = [];
    try {
      const lines: Line[] = await segment(cid, index);
      if (token !== this.version) { return; }
      this.lines = lines;
      this.layout();
      console.info('Lili Rust decoded=' + lines.length + ' placed=' + this.cues.length + ' segment=' + index);
      this.status(lines.length ? '' : '本段暂无弹幕');
    } catch (_) {
      if (token === this.version) {
        this.failed = true;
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
    const index = Math.floor(ms / 360000) + 1;
    if (index !== this.loaded) { this.fetch(cid, index); }
    ctx.font = 'bold ' + this.style.size + 'vp sans-serif';
    ctx.globalAlpha = this.style.opacity / 100;
    ctx.strokeStyle = '#AA000000';
    ctx.lineWidth = 2;
    for (let i = 0; i < this.cues.length; i++) {
      const cue = this.cues[i];
      if (cue.at > t) { break; }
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
  }
}
