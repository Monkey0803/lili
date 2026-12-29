import { Point } from './VideoDetails';
import { call } from '../social/Api';
import { subtitleText } from '../data/Transport';

export const RATIOS: string[] = ['原始', '裁切填满', '拉伸', '16:9', '4:3', '1:1'];
export const TINTS: string[] = ['#FFFFFF', '#FFE56B', '#80F0FF', '#ADFFB4'];

export interface Caption { from: number; to: number; content: string }
interface Body { body?: Caption[] }
interface Language { lan: string; lan_doc: string; subtitle_url: string }
interface Languages { subtitles?: Language[] }
interface Info { view_points?: Point[]; subtitle?: Languages; need_login_subtitle?: boolean }
export interface Track { id: string; label: string; url: string; local?: Caption[] }

@Observed
export class CaptionStyle {
  size: number = 17;
  color: string = TINTS[0];
  shade: number = 60;
  bottom: number = 8;
  bold: boolean = false;
}

export function readStyle(text: string): CaptionStyle {
  const style = new CaptionStyle();
  if (!text) { return style; }
  try {
    const raw = JSON.parse(text) as CaptionStyle;
    if (raw.size >= 12 && raw.size <= 30) { style.size = raw.size; }
    if (raw.shade >= 0 && raw.shade <= 100) { style.shade = raw.shade; }
    if (raw.bottom >= 0 && raw.bottom <= 50) { style.bottom = raw.bottom; }
    if (TINTS.includes(raw.color)) { style.color = raw.color; }
    style.bold = raw.bold === true;
  } catch (_) { return new CaptionStyle(); }
  return style;
}

function seconds(text: string): number {
  const units = text.replace(',', '.').split(':');
  return units.reduce((sum: number, value: string) => sum * 60 + Number(value), 0);
}

export function normalize(rows: Caption[]): Caption[] {
  const result = rows.filter((c: Caption) => !!c && Number.isFinite(c.from) && Number.isFinite(c.to) &&
    c.from >= 0 && c.to > c.from && typeof c.content === 'string' && !!c.content.trim())
    .sort((a: Caption, b: Caption) => a.from - b.from);
  if (!result.length) { throw new Error('没有可显示的字幕'); }
  return result;
}

export function parseLocal(text: string): Caption[] {
  const rows: Caption[] = [];
  const blocks = text.replace(/^\uFEFF/, '').replace(/\r\n?/g, '\n').split(/\n[ \t]*\n+/);
  blocks.forEach((block: string) => {
    const lines = block.trim().split('\n');
    const i = lines[0].includes('-->') ? 0 : 1;
    const match = (lines[i] || '').match(/^((?:\d+:)?\d{2}:\d{2}[.,]\d+)\s+-->\s+((?:\d+:)?\d{2}:\d{2}[.,]\d+)/);
    if (!match) { return; }
    const content = lines.slice(i + 1).join('\n').replace(/<[^>]+>/g, '').replace(/&lt;/g, '<')
      .replace(/&gt;/g, '>').replace(/&amp;/g, '&').trim();
    rows.push({ from: seconds(match[1]), to: seconds(match[2]), content: content });
  });
  return normalize(rows);
}

export interface CaptionHit {
  start: number;
  text: string;
  secondary: boolean;
}

function cueTime(seconds: number, offset: number): number {
  return Math.round(seconds * 1000) + offset;
}

export function captionAt(rows: Caption[], ms: number, offset: number = 0): string {
  let l = 0;
  let r = rows.length;
  while (l < r) {
    const mid = Math.floor((l + r) / 2);
    if (cueTime(rows[mid].from, offset) <= ms) { l = mid + 1; } else { r = mid; }
  }
  if (!l) { return ''; }
  const start = cueTime(rows[l - 1].from, offset);
  let text = '';
  while (l && cueTime(rows[l - 1].from, offset) === start) {
    const row = rows[--l];
    if (cueTime(row.to, offset) > ms) { text = row.content + (text ? '\n' + text : ''); }
  }
  return text;
}

export class Channel {
  id: string = '';
  rows: Caption[] = [];
  loading: boolean = false;
  error: string = '';
}

@Observed
export class Captions {
  onChapters: (points: Point[], failed: boolean) => void = () => {};
  tracks: Track[] = [];
  discovering: boolean = false;
  message: string = '';
  primary: Channel = new Channel();
  secondary: Channel = new Channel();
  first: string = '';
  second: string = '';
  offset: number = 0;
  secondaryOffset: number = 0;
  generation: number = 0;
  private cid: number = 0;
  private aid: number = 0;
  private bvid: string = '';
  autoSelect: boolean = false;
  private preferred: string = '';
  private alternate: string = '';
  private requested: boolean = false;

  reset(aid: number = 0, cid: number = 0, bvid: string = ''): void {
    this.generation++;
    this.requested = false;
    this.discovering = false;
    this.tracks = [];
    this.message = '';
    this.primary = new Channel();
    this.secondary = new Channel();
    this.first = '';
    this.second = '';
    this.offset = 0;
    this.secondaryOffset = 0;
    this.aid = aid;
    this.cid = cid;
    this.bvid = bvid;
    if (cid && (this.preferred || this.alternate)) { this.discover(); }
  }

  async discover(retry: boolean = false): Promise<void> {
    if (!this.cid || this.discovering || (this.requested && !retry)) { return; }
    this.requested = true;
    this.discovering = true;
    const version = ++this.generation;
    this.message = '正在获取字幕…';
    try {
      const query = (this.aid ? 'aid=' + this.aid : 'bvid=' + encodeURIComponent(this.bvid)) + '&cid=' + this.cid;
      const data = await call<Info>('player/v2?' + query);
      if (version !== this.generation) { return; }
      this.onChapters(data?.view_points ?? [], false);
      const remote: Track[] = [];
      (data?.subtitle?.subtitles ?? []).forEach((v: Language) => {
        if (!v.lan || !v.subtitle_url || remote.some((t: Track) => t.id === v.lan)) { return; }
        remote.push({ id: v.lan, label: v.lan_doc || v.lan, url: v.subtitle_url });
      });
      this.tracks = remote.concat(this.tracks.filter((t: Track) => !!t.local));
      if (this.autoSelect && !this.primary.id && !this.preferred && remote.length) {
        this.select(remote.find((t: Track) => t.id.startsWith('zh')) ?? remote[0], false);
      } else if (this.preferred && !this.primary.id) {
        const selected = remote.find((t: Track) => t.id === this.preferred);
        if (selected) { this.select(selected, false); }
      }
      if (this.alternate && !this.secondary.id) {
        const selected = remote.find((t: Track) => t.id === this.alternate);
        if (selected) { this.select(selected, true); }
      }
      this.message = remote.length ? '' : data?.need_login_subtitle ? '平台字幕需要登录' : '当前视频暂无在线字幕';
    } catch (_) {
      if (version === this.generation) {
        this.message = '在线字幕获取失败';
        this.onChapters([], true);
      }
    } finally {
      if (version === this.generation) { this.discovering = false; }
    }
  }

  availableTracks(second: boolean): Track[] {
    const other = second ? this.primary.id : this.secondary.id;
    return this.tracks.filter((track: Track) => track.id !== other);
  }

  async select(track: Track | undefined, second: boolean): Promise<void> {
    if (track && track.id === (second ? this.primary.id : this.secondary.id)) { return; }
    if ((second ? this.secondary.id : this.primary.id) !== track?.id) { this.shift(second, 0); }
    const language = track && !track.local ? track.id : '';
    if (second) { this.alternate = language; }
    else { this.preferred = language; this.autoSelect = false; }
    const pending = new Channel();
    pending.id = track?.id || '';
    pending.loading = !!track && !track.local;
    if (second) { this.secondary = pending; this.second = ''; }
    else { this.primary = pending; this.first = ''; }
    if (!track) { return; }
    const result = new Channel();
    result.id = track.id;
    try {
      result.rows = track.local ?? normalize((JSON.parse(await subtitleText(track.url)) as Body).body ?? []);
    } catch (_) { result.error = '加载失败，点击轨道重试'; }
    if ((second ? this.secondary : this.primary) !== pending) { return; }
    if (second) { this.secondary = result; } else { this.primary = result; }
  }

  shift(second: boolean, ms: number): void {
    const offset = Math.max(-10000, Math.min(10000, Math.round(ms / 100) * 100));
    if (second) { this.secondaryOffset = offset; } else { this.offset = offset; }
  }

  search(query: string, duration: number): CaptionHit[] {
    const needle = query.trim().toLowerCase();
    const hits: CaptionHit[] = [];
    [this.primary, this.secondary].forEach((track: Channel, index: number) => {
      const offset = index === 1 ? this.secondaryOffset : this.offset;
      track.rows.forEach((row: Caption) => {
        const start = Math.max(0, cueTime(row.from, offset));
        if (cueTime(row.to, offset) <= start || (duration > 0 && start >= duration) ||
          !row.content.toLowerCase().includes(needle)) { return; }
        if (start === 0 && !captionAt(track.rows, start, offset).includes(row.content)) { return; }
        hits.push({ start: start, text: row.content, secondary: index === 1 });
      });
    });
    return hits.sort((a: CaptionHit, b: CaptionHit) => a.start - b.start);
  }

  tick(ms: number): void {
    const a = captionAt(this.primary.rows, ms, this.offset);
    const b = captionAt(this.secondary.rows, ms, this.secondaryOffset);
    if (a !== this.first) { this.first = a; }
    if (b !== this.second) { this.second = b; }
  }
}

function fixedAspect(mode: number): number {
  return mode === 3 ? 16 / 9 : mode === 4 ? 4 / 3 : 1;
}

// Native scaling modes need the current container, not its previous measured size.
export function frameWidth(mode: number, w: number, h: number): Length {
  return mode < 3 ? '100%' : Math.min(w, h * fixedAspect(mode));
}
export function frameHeight(mode: number, w: number, h: number): Length {
  return mode < 3 ? '100%' : Math.min(h, w / fixedAspect(mode));
}
