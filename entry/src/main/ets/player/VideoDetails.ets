import { Part, VideoInfo, related } from '../data/Bili';

export interface Point { type: number; from: number; to: number; content: string }

export function chapters(points: Point[]): Point[] {
  const times = new Set<number>();
  return points.filter((p: Point) => {
    if (p.type !== 2 || !Number.isFinite(p.from) || p.from < 0 || !Number.isFinite(p.to) ||
      p.to <= p.from || !p.content?.trim() || times.has(p.from)) { return false; }
    times.add(p.from);
    return true;
  }).sort((a: Point, b: Point) => a.from - b.from);
}

export function publicLink(video: VideoInfo, part?: Part): string {
  if (part?.epId) { return 'https://www.bilibili.com/bangumi/play/ep' + part.epId; }
  const page = part?.page ?? 1;
  return 'https://www.bilibili.com/video/' + video.bvid + (page > 1 ? '?p=' + page : '');
}

@Observed
export class Suggestions {
  rows: VideoInfo[] = [];
  busy: boolean = false;
  error: string = '';
  loaded: boolean = false;
  private version: number = 0;

  dispose(): void { this.version++; }

  async load(id: string): Promise<void> {
    if (this.busy || this.loaded) { return; }
    const token = ++this.version;
    this.busy = true;
    this.error = '';
    try {
      const items = await related(id);
      if (token !== this.version) { return; }
      this.rows = items;
      this.loaded = true;
    } catch (_) {
      if (token === this.version) { this.error = '推荐暂不可用，点击重试'; }
    } finally {
      if (token === this.version) { this.busy = false; }
    }
  }
}
