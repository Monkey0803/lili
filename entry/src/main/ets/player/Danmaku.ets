import { call } from '../social/Api';
import { Line } from '../data/Bili';

export const COLORS: string[] = ['#FFFFFF', '#FF5656', '#FFAC35', '#FFEE56', '#62ED97', '#56D8FF', '#BA90FF', '#FF83B9'];

@Observed
export class DanmakuStyle {
  size: number = 16;
  opacity: number = 100;
  area: number = 60;
  speed: number = 100;
  white: boolean = false;
  color: string = COLORS[0];
  small: boolean = false;
  blocked: string[] = [];
}

export function resetDisplay(style: DanmakuStyle): DanmakuStyle {
  const fresh = new DanmakuStyle();
  fresh.blocked = style.blocked;
  fresh.color = style.color;
  fresh.small = style.small;
  return fresh;
}

function bounded(value: number, min: number, max: number, fallback: number): number {
  return Number.isFinite(value) && value >= min && value <= max ? value : fallback;
}

export function styleFrom(text: string): DanmakuStyle {
  const style = new DanmakuStyle();
  if (!text) { return style; }
  try {
    const saved = JSON.parse(text) as DanmakuStyle;
    style.size = bounded(saved.size, 12, 28, 16);
    style.opacity = bounded(saved.opacity, 10, 100, 100);
    style.area = bounded(saved.area, 20, 100, 60);
    style.speed = bounded(saved.speed, 50, 200, 100);
    style.white = saved.white === true;
    style.small = saved.small === true;
    if (COLORS.includes(saved.color)) { style.color = saved.color; }
    if (Array.isArray(saved.blocked)) {
      style.blocked = saved.blocked.filter((s: string) => typeof s === 'string' && !!s.trim()).slice(0, 50);
    }
  } catch (_) { return new DanmakuStyle(); }
  return style;
}

export interface Cue extends Line { lane: number; width: number }

export function arrange(lines: Line[], height: number, style: DanmakuStyle, measure: (text: string) => number): Cue[] {
  const lanes = Math.max(1, Math.floor(height * style.area / 100 / (style.size + 8)));
  const ends = new Array<number>(lanes).fill(0);
  const blocked = style.blocked.map((s: string) => s.toLowerCase());
  const cues: Cue[] = [];
  lines.forEach((v: Line) => {
    const text = v.text.toLowerCase();
    if (blocked.some((word: string) => text.includes(word))) { return; }
    const lane = ends.findIndex((end: number) => end <= v.at);
    if (lane < 0) { return; }
    const width = measure(v.text);
    ends[lane] = v.at + (width + 22) * 1000 / style.speed;
    cues.push({ at: v.at, text: v.text, color: v.color, lane: lane, width: width });
  });
  return cues;
}

interface Posted { dmid?: number; dmid_str?: string; id_str?: string }

@Observed
export class Composer {
  draft: string = '';
  busy: boolean = false;
  error: string = '';
  at: number = 0;
  private cid: number = 0;
  private aid: number = 0;
  private version: number = 0;

  reset(): void {
    this.version++;
    this.draft = '';
    this.busy = false;
    this.error = '';
    this.cid = 0;
  }

  target(aid: number, cid: number, ms: number): void {
    if (this.busy) { return; }
    if (this.cid !== cid) { this.reset(); }
    this.cid = cid;
    this.aid = aid;
    if (!this.draft) { this.at = Math.max(0, Math.floor(ms)); }
  }

  async send(uid: string, style: DanmakuStyle): Promise<boolean> {
    const text = this.draft.trim();
    if (this.busy || !text) { return false; }
    if (!uid) { this.error = '请先登录'; return false; }
    if (!this.aid || !this.cid) { this.error = '当前视频不可发送弹幕'; return false; }
    const token = this.version;
    this.busy = true;
    this.error = '';
    try {
      const fields: Record<string, string> = {
        'type': '1', 'oid': String(this.cid), 'aid': String(this.aid), 'msg': text,
        'progress': String(this.at), 'color': String(parseInt(style.color.slice(1), 16)),
        'fontsize': style.small ? '18' : '25', 'pool': '0', 'mode': '1', 'plat': '1',
        'rnd': String(Date.now() * 1000 + Math.floor(Math.random() * 1000))
      };
      const result = await call<Posted>('v2/dm/post', fields);
      if (token !== this.version) { return false; }
      if (!result?.dmid && !result?.dmid_str && !result?.id_str) { throw new Error('发送结果未确认，请核对后再试'); }
      this.draft = '';
      return true;
    } catch (e) {
      if (token === this.version) { this.error = (e as Error).message || '发送失败'; }
      return false;
    } finally {
      if (token === this.version) { this.busy = false; }
    }
  }
}
