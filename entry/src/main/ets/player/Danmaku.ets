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
  patterns: string[] = [];
  merge: boolean = false;
  advanced: boolean = true;
  protect: boolean = false;
  level: number = 0;
}

export function resetDisplay(style: DanmakuStyle): DanmakuStyle {
  const fresh = new DanmakuStyle();
  fresh.blocked = style.blocked;
  fresh.patterns = style.patterns;
  fresh.merge = style.merge;
  fresh.level = style.level;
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
    style.level = Math.floor(bounded(saved.level, 0, 10, 0));
    style.merge = saved.merge === true;
    style.advanced = saved.advanced !== false;
    style.protect = saved.protect === true;
    if (Array.isArray(saved.patterns)) {
      style.patterns = saved.patterns.filter((s: string) => typeof s === 'string' && !!pattern(s)).slice(0, 50);
    }
    if (COLORS.includes(saved.color)) { style.color = saved.color; }
    if (Array.isArray(saved.blocked)) {
      style.blocked = saved.blocked.filter((s: string) => typeof s === 'string' && !!s.trim()).slice(0, 50);
    }
  } catch (_) { return new DanmakuStyle(); }
  return style;
}

export interface Cue extends Line { lane: number; width: number; count: number }

// Limit variable repetitions on the UI thread. Avoid nested repetitions and backreferences.
export function pattern(source: string): RegExp | undefined {
  if (!source || source.length > 64 || /\\[1-9]|\(\?|[{}]|\)[*+?]/.test(source) ||
    (source.match(/[*+?]/g) ?? []).length > 2) { return undefined; }
  try { return new RegExp(source, 'i'); } catch (_) { return undefined; }
}

export function arrange(lines: Line[], height: number, style: DanmakuStyle, measure: (text: string) => number): Cue[] {
  const lanes = Math.max(1, Math.floor(height * style.area / 100 / (style.size + 8)));
  const ends = new Array<number>(lanes).fill(0);
  const blocked = style.blocked.map((s: string) => s.toLowerCase());
  const patterns: RegExp[] = [];
  style.patterns.forEach((s: string) => {
    const re = pattern(s);
    if (re) { patterns.push(re); }
  });
  const recent = new Map<string, Cue>();
  const filtered: Cue[] = [];
  lines.forEach((v: Line) => {
    if ((v.level ?? 0) < style.level || (v.motion && !style.advanced)) { return; }
    const text = v.text.trim().toLowerCase();
    if (blocked.some((word: string) => text.includes(word)) || patterns.some((re: RegExp) => re.test(v.text))) { return; }
    const prior = recent.get(text);
    if (!v.motion && prior && v.at - prior.at <= 5000) {
      prior.count++;
      return;
    }
    const cue: Cue = { at: v.at, text: v.text, color: v.color, lane: 0, width: 0, motion: v.motion, count: 1 };
    if (style.merge && !v.motion) { recent.set(text, cue); }
    filtered.push(cue);
  });
  const cues: Cue[] = [];
  filtered.forEach((cue: Cue) => {
    const lane = cue.motion ? 0 : ends.findIndex((end: number) => end <= cue.at);
    if (lane < 0) { return; }
    cue.lane = lane;
    if (cue.count > 1) { cue.text += ' ×' + cue.count; }
    cue.width = measure(cue.text);
    if (!cue.motion) { ends[lane] = cue.at + (cue.width + 22) * 1000 / style.speed; }
    cues.push(cue);
  });
  return cues;
}

function senderId(uid: string): string {
  // Bilibili encodes the sender's numeric uid as a CRC32 hex string.
  let value = -1;
  for (let i = 0; i < uid.length; i++) {
    value ^= uid.charCodeAt(i);
    for (let bit = 0; bit < 8; bit++) { value = (value >>> 1) ^ ((value & 1) ? 0xedb88320 : 0); }
  }
  return ((~value) >>> 0).toString(16);
}

export function ownsLine(uid: string, line: Line): boolean {
  if (!uid || !line.sender) { return false; }
  return senderId(uid) === line.sender.toLowerCase().replace(/^0+(?=.)/, '');
}

interface ReportResult { block?: number }

export async function interact(action: string, uid: string, cid: number, line: Line, reason: number): Promise<void> {
  if (!uid) { throw new Error('请先登录'); }
  if (!cid || !line.id || !/^[1-9]\d*$/.test(line.id)) { throw new Error('弹幕不可操作'); }
  if (action === '点赞') {
    await call<string>('v2/dm/thumbup/add', { 'oid': String(cid), 'dmid': line.id, 'op': '1', 'platform': 'web_player' });
  } else if (action === '撤回' && ownsLine(uid, line)) {
    await call<string>('dm/recall', { 'type': '1', 'cid': String(cid), 'dmid': line.id });
  } else if (action === '举报' && !ownsLine(uid, line) && reason >= 1 && reason <= 10) {
    const reply = await call<ReportResult>('dm/report/add', { 'cid': String(cid), 'dmid': line.id,
      'originCid': String(cid), 'block': 'false', 'reason': String(reason) });
    if (reply?.block) { throw new Error('举报未成功（' + reply.block + '）'); }
  } else { throw new Error('无权操作该弹幕'); }
}

interface Posted { dmid?: number; dmid_str?: string; id_str?: string }

@Observed
export class Composer {
  draft: string = '';
  busy: boolean = false;
  error: string = '';
  at: number = 0;
  posted: (line: Line) => void = () => {};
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
      const id = result.dmid_str || result.id_str || (Number.isSafeInteger(result.dmid) ? String(result.dmid) : '');
      this.posted({ at: this.at, text: text, color: style.color, id: id, sender: senderId(uid) });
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
