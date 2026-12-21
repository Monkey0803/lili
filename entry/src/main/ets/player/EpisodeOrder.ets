import { CollectionItem, Part, VideoInfo } from '../data/Bili';

// A collection can list several CIDs of the same video. Its detail owns P order.
export function collectionOrder(video: VideoInfo): string[] {
  if (video.seasonId) { return [video.bvid]; }
  const ids = new Set<string>();
  video.collection.forEach((row: CollectionItem) => ids.add(row.bvid));
  return ids.has(video.bvid) ? Array.from(ids) : [video.bvid];
}

export function hasNeighbor(ids: string[], video: VideoInfo, part: number, delta: number, loop: boolean): boolean {
  if (ids.length <= 1 && video.parts.length <= 1) { return false; }
  if (loop) { return true; }
  const index = ids.indexOf(video.bvid);
  return delta < 0 ? part > 0 || index > 0 : part + 1 < video.parts.length || index + 1 < ids.length;
}

export interface EpisodeTarget {
  video: VideoInfo;
  part: number;
}

// Keep the cursor across detail and stream failures. Each video is fetched at most once per advance.
export class EpisodeWalk {
  private ids: string[];
  private origin: VideoInfo;
  private index: number;
  private direction: number;
  private loop: boolean;
  private remaining: number;
  private local: number;
  private selected?: CollectionItem;
  private load: (id: string) => Promise<VideoInfo>;

  constructor(ids: string[], video: VideoInfo, part: number, delta: number, loop: boolean,
    load: (id: string) => Promise<VideoInfo>) {
    this.ids = ids;
    this.origin = video;
    this.index = ids.indexOf(video.bvid);
    this.direction = delta;
    this.loop = loop;
    this.remaining = ids.length;
    this.local = part + delta;
    this.load = load;
  }

  static selection(video: VideoInfo, item: CollectionItem, load: (id: string) => Promise<VideoInfo>): EpisodeWalk {
    const walk = new EpisodeWalk([video.bvid, item.bvid], video, 0, 1, false, load);
    walk.local = -1;
    walk.selected = item;
    return walk;
  }

  async next(): Promise<EpisodeTarget | undefined> {
    const part = this.local;
    this.local = -1;
    if (part >= 0 && part < this.origin.parts.length) {
      return { video: this.origin, part: part };
    }
    if (this.remaining-- <= 0) { return undefined; }
    this.index += this.direction;
    if (!this.loop && (this.index < 0 || this.index >= this.ids.length)) { return undefined; }
    this.index = (this.index + this.ids.length) % this.ids.length;
    const id = this.ids[this.index];
    const video = id === this.origin.bvid ? this.origin : await this.load(id);
    if (video.bvid !== id || !video.cid) { throw new Error('视频信息不完整'); }
    const selected = this.selected;
    if (selected) {
      const index = video.parts.findIndex((row: Part) => row.cid === selected.cid);
      return { video: video, part: Math.max(0, index) };
    }
    return { video: video, part: this.direction < 0 ? Math.max(0, video.parts.length - 1) : 0 };
  }
}
