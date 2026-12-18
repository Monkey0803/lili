import { Recent } from '../personal/Recent';
import { VideoInfo } from '../data/Bili';
import { Poster, posters, follow } from './Series';

@Observed
export class Updates {
  pending: Poster[] = [];
  busy: boolean = false;
  error: string = '';
  private uid: string = '';
  private version: number = 0;
  private recent: Recent = new Recent();
  private last: number = 0;

  writing: number[] = [];
  private accountVersion: number = 0;
  private overrides: Map<number, boolean> = new Map<number, boolean>();

  following(video: VideoInfo): boolean {
    return this.overrides.get(video.seasonId) ?? video.followed;
  }

  async toggleFollow(uid: string, video: VideoInfo): Promise<boolean> {
    const id = video.seasonId;
    if (!id || !uid || uid !== this.uid || this.writing.includes(id)) { return false; }
    const epoch = this.accountVersion;
    const add = !this.following(video);
    this.writing = this.writing.concat(id);
    try {
      await follow(id, add);
      if (epoch !== this.accountVersion) { return false; }
      this.overrides = new Map(this.overrides).set(id, add);
      this.seen(id, add ? video.latestEpisode : 0);
      this.check(true);
      return true;
    } catch (error) {
      if (epoch !== this.accountVersion) { return false; }
      throw new Error((error as Error).message);
    } finally {
      if (epoch === this.accountVersion) { this.writing = this.writing.filter((v: number) => v !== id); }
    }
  }

  bind(uid: string, recent: Recent): void {
    this.accountVersion++;
    this.writing = [];
    this.overrides = new Map<number, boolean>();
    this.version++;
    this.recent = recent;
    this.uid = uid;
    this.pending = [];
    this.busy = false;
    this.error = '';
    this.last = 0;
    this.check();
  }

  async check(force: boolean = false): Promise<void> {
    if (!this.uid || (!force && (this.busy || Date.now() - this.last < 60000))) { return; }
    const token = ++this.version;
    this.busy = true;
    this.error = '';
    const current = new Map<number, Poster>();
    try {
      for (let kind = 6; kind <= 7; kind++) {
        let page = 1;
        while (true) {
          const data = await posters(kind, 0, page, this.uid);
          if (this.version !== token) { return; }
          const rows = data.list ?? [];
          rows.forEach((p: Poster) => current.set(p.season_id, p));
          if (page * 18 >= (data.total ?? 0)) { break; }
          if (!rows.length) { throw new Error('列表不完整'); }
          page++;
        }
      }
      const seen = this.recent.markers(this.uid);
      const pending: Poster[] = [];
      const next = new Map<number, number>();
      current.forEach((p: Poster, id: number) => {
        const latest = p.new_ep?.id;
        const previous = seen.get(id);
        if (previous && latest && previous !== latest) { pending.push(p); }
        if (previous || latest) { next.set(id, previous || latest || 0); }
      });
      this.recent.saveMarkers(this.uid, next);
      this.pending = pending;
      this.last = Date.now();
    } catch (_) {
      if (this.version === token) { this.error = '检查更新失败'; }
    } finally {
      if (this.version === token) { this.busy = false; }
    }
  }

  seen(id: number, latest: number = 0): void {
    if (!this.uid) { return; }
    const markers = this.recent.markers(this.uid);
    if (latest) { markers.set(id, latest); }
    else { markers.delete(id); }
    this.recent.saveMarkers(this.uid, markers);
    this.pending = this.pending.filter((p: Poster) => p.season_id !== id);
  }
}
