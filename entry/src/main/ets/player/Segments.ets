export const TYPES: string[] = ['sponsor', 'selfpromo', 'exclusive_access', 'interaction', 'poi_highlight',
  'intro', 'outro', 'preview', 'padding', 'filler', 'music_offtopic', 'jumpscare'];
export const LABELS: string[] = ['赞助广告', '自我推广', '品牌合作', '三连提醒', '精彩时刻',
  '开场动画', '片尾', '回顾概要', '填充内容', '离题闲聊', '音乐中的非音乐部分', '惊吓片段'];
export const POLICIES: string[] = ['总是处理', '处理一次', '手动处理', '仅显示', '禁用'];
export const MINIMUMS: number[] = [0, 1, 3, 5, 10, 15, 30];
export const ACTIONS: string[][] = [['skip','mute','full'], ['skip','mute','full'], ['full'], ['skip','mute'], ['poi'],
  ['skip','mute'], ['skip','mute'], ['skip','mute'], ['skip'], ['skip','mute'], ['skip'], ['mute']];

export class Rules {
  enabled: boolean = false;
  minimum: number = 0;
  modes: number[] = TYPES.map((name: string) => ['sponsor','selfpromo','interaction'].includes(name) ? 1 : 3);
}

interface WireClip {
  cid: string;
  UUID?: string;
  segment: number[];
  category: string;
  actionType: string;
}

export class Clip {
  kind: number;
  action: string;
  start: number;
  end: number;
  key: string;
  uuid: string;

  constructor(kind: number, action: string, start: number, end: number, key: string, uuid: string = '') {
    this.kind = kind;
    this.action = action;
    this.start = start;
    this.end = end;
    this.key = key;
    this.uuid = uuid;
  }
  contains(ms: number): boolean { return ms >= this.start && ms < this.end; }
}

export function parseClips(body: string, cid: number): Clip[] {
  const rows: WireClip[] = JSON.parse(body);
  if (!Array.isArray(rows)) { throw new Error('片段数据异常'); }
  const result: Clip[] = [];
  const seen = new Set<string>();
  for (const row of rows) {
    if (!row || row.cid !== String(cid) || !Array.isArray(row.segment) || row.segment.length !== 2) { continue; }
    const kind = TYPES.indexOf(row.category);
    if (kind < 0 || !ACTIONS[kind].includes(row.actionType) || !Number.isFinite(row.segment[0]) ||
      !Number.isFinite(row.segment[1]) || row.segment[0] < 0 || row.segment[1] < 0) { continue; }
    const start = Math.round(row.segment[0] * 1000);
    const end = Math.round(row.segment[1] * 1000);
    if (!Number.isSafeInteger(start) || !Number.isSafeInteger(end)) { continue; }
    if (row.actionType === 'poi' ? start !== end : row.actionType === 'full' ? start !== 0 : end <= start) { continue; }
    const key = typeof row.UUID === 'string' && row.UUID.trim() ? row.UUID : row.category + row.actionType + start + ':' + end;
    if (seen.has(key)) { continue; }
    seen.add(key);
    result.push(new Clip(kind, row.actionType, start, row.actionType === 'full' ? 0 : end, key, typeof row.UUID === 'string' ? row.UUID.trim() : ''));
  }
  return result.sort((a: Clip, b: Clip) => a.start - b.start);
}

export function draftError(clip: Clip, duration: number, rows: Clip[]): string {
  if (!Number.isSafeInteger(duration) || duration <= 0 || !Number.isSafeInteger(clip.start) ||
    !Number.isSafeInteger(clip.end) || clip.start < 0 || clip.end > duration || clip.start >= duration ||
    clip.end <= clip.start) { return '结束时间须晚于开始时间且不超过视频时长'; }
  if (!ACTIONS[clip.kind]?.includes(clip.action) || !['skip', 'mute'].includes(clip.action)) {
    return '请选择可跳过或静音的片段类别';
  }
  if (rows.some((row: Clip) => row.end > row.start && clip.start < row.end && row.start < clip.end)) {
    return '与已有片段重叠，请调整时间或投票纠错';
  }
  return '';
}

export class SegmentRun {
  visible: Clip[] = [];
  manual?: Clip;
  muted: boolean = false;
  private done: Set<string> = new Set();
  private silenced: Set<string> = new Set();
  private bypass: Set<string> = new Set();
  private pending: string[] = [];
  private rules: Rules = new Rules();

  configure(rows: Clip[], duration: number, rules: Rules): void {
    this.rules = rules;
    this.visible = !rules.enabled || duration <= 0 ? [] : rows.filter((c: Clip) =>
      rules.modes[c.kind] !== 4 && c.start < duration).map((c: Clip) =>
      new Clip(c.kind, c.action, c.start, Math.min(duration, c.end), c.key, c.uuid));
    this.silenced.clear();
    this.manual = undefined;
    this.muted = false;
  }

  // A user inspecting a marker should be able to play through the selected interval.
  inspect(ms: number): void {
    this.visible.forEach((c: Clip) => { if (c.contains(ms)) { this.bypass.add(c.key); } });
  }

  settle(success: boolean): void {
    this.pending.forEach((key: string) => {
      if (success) { this.done.add(key); }
      this.bypass.add(key);
    });
    this.pending = [];
  }

  silence(c: Clip): void { this.silenced.add(c.key); }

  tick(ms: number): number {
    if (this.pending.length) { return -1; }
    let target = -1;
    this.manual = undefined;
    this.muted = false;
    for (const c of this.visible) {
      if (!c.contains(ms)) {
        this.silenced.delete(c.key);
        this.bypass.delete(c.key);
        continue;
      }
      const mode = this.rules.modes[c.kind];
      if (mode >= 3 || this.bypass.has(c.key) || c.end - c.start < this.rules.minimum * 1000) { continue; }
      if (this.silenced.has(c.key)) { this.muted = true; continue; }
      if (mode === 1 && this.done.has(c.key)) { continue; }
      if (mode === 2) {
        if (!this.manual || c.end > this.manual.end) { this.manual = c; }
      } else if (c.action === 'mute') {
        this.silence(c);
        this.done.add(c.key);
        this.muted = true;
      } else if (c.action === 'skip') {
        this.pending.push(c.key);
        target = Math.max(target, c.end);
      }
    }
    return target;
  }
}

@Observed
export class SegmentPreview {
  cid: number;
  position: number;
  playing: boolean;
  end: number;
  restoring: boolean = false;

  constructor(cid: number, position: number, playing: boolean, end: number) {
    this.cid = cid;
    this.position = position;
    this.playing = playing;
    this.end = end;
  }
}
