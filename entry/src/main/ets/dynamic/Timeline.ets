import { Pagination } from '../ui/Pagination';
import { detail, Post, posts, Space, space, uploads } from './Activity';
import { follow } from '../social/Api';

let sequence: number = 0;

@Observed
export class Timeline {
  readonly pagination: Pagination = new Pagination();
  key: string = String(++sequence);
  uid: string;
  name: string;
  user: string;
  profile?: Space;
  current?: Post;
  rows: Post[] = [];
  videos: boolean;
  partial: boolean = false;
  next: string = '';
  error: string = '';
  profileError: boolean = false;
  loading: boolean = false;
  following: boolean = false;
  writing: boolean = false;
  private cachedVideos: Post[] = [];
  private videoNext: string = '';
  private videoPartial: boolean = false;
  private profileEpoch: number = 0;
  private epoch: number = 0;
  private disposed: boolean = false;

  constructor(user: string, uid: string = '', name: string = '', item?: Post) {
    this.uid = uid;
    this.name = name;
    this.user = user;
    this.current = item;
    this.videos = !!uid;
  }

  dispose(): void { this.disposed = true; this.epoch++; }

  async author(): Promise<void> {
    if (!this.uid || this.disposed) { return; }
    const id = ++this.profileEpoch;
    this.profileError = false;
    try {
      const info = await space(this.uid);
      if (this.disposed || id !== this.profileEpoch) { return; }
      this.name = info.card.name;
      this.profile = info;
      this.following = !!info.following;
      console.info('Lili space profile loaded');
    } catch (_) { if (!this.disposed && id === this.profileEpoch) { this.profileError = true; } }
  }

  async toggle(): Promise<void> {
    if (this.writing || !this.user || this.user === this.uid || this.disposed || !this.profile) { return; }
    this.profileEpoch++;
    this.writing = true;
    try {
      await follow(Number(this.uid), !this.following);
      this.following = !this.following;
    } finally { this.writing = false; }
  }

  switchTab(videos: boolean): void {
    if (this.videos === videos) { return; }
    if (this.videos) {
      this.cachedVideos = this.rows;
      this.videoNext = this.next;
      this.videoPartial = this.partial;
    }
    this.videos = videos;
    if (videos && this.cachedVideos.length) {
      this.epoch++;
      this.loading = false;
      this.error = '';
      this.rows = this.cachedVideos;
      this.partial = this.videoPartial;
      this.pagination.reset();
      this.next = this.videoNext;
    } else { this.load(); }
  }

  async load(more: boolean = false): Promise<void> {
    if (this.disposed || (more && (!this.next || this.loading))) { return; }
    const token = ++this.epoch;
    this.error = '';
    this.loading = true;
    if (!more) { this.pagination.reset(); this.next = ''; this.rows = []; this.partial = false; }
    try {
      if (this.current) {
        const item = await detail(this.current.id);
        if (this.epoch === token) { this.current = item; console.info('Lili dynamic detail loaded'); }
        return;
      }
      if (!this.uid && !this.user) { return; }
      const page = this.videos ? await uploads(this.uid, this.name, this.next, this.partial) :
        await posts(this.uid, this.next);
      if (this.epoch !== token) { return; }
      const seen = new Set<string>(this.rows.map((p: Post) => p.id));
      this.rows = this.rows.concat(page.rows.filter((p: Post) => {
        if (seen.has(p.id)) { return false; }
        seen.add(p.id);
        return true;
      }));
      this.next = page.next;
      this.partial = page.partial;
      console.info('Lili dynamic ' + (this.videos ? 'videos' : this.uid ? 'space' : 'feed') +
        ' count=' + this.rows.length + ' partial=' + this.partial);
    } catch (_) {
      if (this.epoch === token) {
        this.error = this.current ? '详情未更新，当前显示列表内容' :
          this.videos ? '投稿加载失败' : '动态暂不可用';
      }
    } finally { if (this.epoch === token) { this.loading = false; } }
  }
}
