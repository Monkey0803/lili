import { Pagination } from '../ui/Pagination';
import { detail, Post, posts, Space, space, uploads } from './Activity';
import { follow } from '../social/Api';

let sequence: number = 0;

@Observed
export class TimelineList {
  entrance: number = 0;
  readonly pagination: Pagination = new Pagination();
  rows: Post[] = [];
  keyword: string = '';
  partial: boolean = false;
  next: string = '';
  error: string = '';
  loading: boolean = false;
  started: boolean = false;
  epoch: number = 0;
}

@Observed
export class Timeline {
  key: string = String(++sequence);
  uid: string;
  name: string;
  user: string;
  profile?: Space;
  current?: Post;
  videos: boolean;
  compactHeader: boolean = false;
  uploadDraft: string = '';
  profileError: boolean = false;
  following: boolean = false;
  writing: boolean = false;
  readonly submissions: TimelineList = new TimelineList();
  readonly activities: TimelineList = new TimelineList();
  get list(): TimelineList { return this.videos ? this.submissions : this.activities; }
  private pendingProfile?: Promise<Space>;
  private profileEpoch: number = 0;
  private disposed: boolean = false;

  constructor(user: string, uid: string = '', name: string = '', item?: Post) {
    this.uid = uid;
    this.name = name;
    this.user = user;
    this.current = item;
    this.videos = !!uid;
  }

  dispose(): void { this.disposed = true; this.submissions.epoch++; this.activities.epoch++; }

  async author(): Promise<void> {
    if (!this.uid || this.disposed) { return; }
    const id = ++this.profileEpoch;
    this.profileError = false;
    try {
      this.pendingProfile = space(this.uid);
      const info = await this.pendingProfile;
      if (this.disposed || id !== this.profileEpoch) { return; }
      this.name = info.card.name;
      this.profile = info;
      this.following = !!info.following;
      console.info('Lili space profile loaded');
    } catch (_) { if (!this.disposed && id === this.profileEpoch) { this.profileError = true; } }
    finally { if (id === this.profileEpoch) { this.pendingProfile = undefined; } }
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
    if (this.disposed || this.videos === videos) { return; }
    this.videos = videos;
    if (!this.list.started) { this.load(); }
  }

  searchUploads(value: string): void {
    const keyword = value.trim();
    if (this.disposed || !this.uid || !this.videos || keyword === this.submissions.keyword) { return; }
    this.submissions.keyword = keyword;
    this.submissions.loading = false;
    this.load();
  }

  async load(more: boolean = false): Promise<void> {
    const videos = this.videos;
    const list = this.list;
    if (this.disposed || list.loading || (more && !list.next)) { return; }
    list.started = true;
    const token = ++list.epoch;
    list.error = '';
    list.loading = true;
    if (!more) { list.pagination.reset(); list.next = ''; list.rows = []; list.partial = false; }
    try {
      if (this.current) {
        const item = await detail(this.current.id);
        if (list.epoch === token) { this.current = item; console.info('Lili dynamic detail loaded'); }
        return;
      }
      if (!this.uid && !this.user) { return; }
      // A UID-only route has no author name for the search fallback until the profile arrives.
      if (videos && !this.name && this.pendingProfile) {
        try { await this.pendingProfile; } catch (_) { /* The uploads API can still work by UID. */ }
        if (list.epoch !== token) { return; }
      }
      const page = videos ? await uploads(this.uid, this.name, list.next, list.partial, list.keyword) :
        await posts(this.uid, list.next);
      if (list.epoch !== token) { return; }
      const seen = new Set<string>(list.rows.map((p: Post) => p.id));
      list.rows = list.rows.concat(page.rows.filter((p: Post) => {
        if (seen.has(p.id)) { return false; }
        seen.add(p.id);
        return true;
      }));
      list.next = page.next;
      if (!more && list.rows.length) { list.entrance++; }
      list.partial = page.partial;
      console.info('Lili dynamic ' + (videos ? 'videos' : this.uid ? 'space' : 'feed') +
        ' count=' + list.rows.length + ' partial=' + list.partial);
    } catch (_) {
      if (list.epoch === token) {
        list.error = this.current ? '详情未更新，当前显示列表内容' :
          videos ? '投稿加载失败' : '动态暂不可用';
      }
    } finally { if (list.epoch === token) { list.loading = false; } }
  }
}
