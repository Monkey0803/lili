import { Pagination } from '../ui/Pagination';
import { VideoInfo } from '../data/Bili';
import * as api from './Api';

@Observed
export class Community {
  readonly pagination: Pagination = new Pagination();
  showComments: boolean = false;
  liked: boolean = false;
  favorite: boolean = false;
  followed: boolean = false;
  likes: number = 0;
  favorites: number = 0;
  coins: number = 0;
  donated: number = 0;
  limit: number = 0;
  total: number = 0;
  ready: boolean = false;
  checking: boolean = false;
  writing: boolean = false;
  newest: boolean = false;
  items: api.CommentItem[] = [];
  root: string = '';
  children: api.CommentItem[] = [];
  loading: boolean = false;
  childLoading: boolean = false;
  error: string = '';
  childError: string = '';
  next: number = 0;
  childPage: number = 0;
  draft: string = '';
  attachments: string[] = [];
  gallery: string[] = [];
  photoIndex: number = 0;

  previewPictures(item: api.CommentItem, index: number): void {
    this.gallery = item.pictures;
    this.photoIndex = index;
    this.sheet('评论图片');
  }
  target: string = '';
  parent: string = '';
  replyRoot: string = '';
  folders: api.Folder[] = [];
  selected: number[] = [];
  folderLoading: boolean = false;
  folderError: string = '';
  amount: number = 1;
  uid: string = '';
  creator: number = 0;
  toast: (message: string) => void = () => {};
  sheet: (name: string) => void = () => {};
  private aid: number = 0;
  private bvid: string = '';
  private epoch: number = 0;
  private threadEpoch: number = 0;
  private folderEpoch: number = 0;
  private disposed: boolean = false;
  private fetched: boolean = false;

  init(video: VideoInfo, uid: string): void {
    this.uid = uid;
    this.aid = video.aid;
    this.bvid = video.bvid;
    this.creator = video.creator;
    this.limit = video.coinLimit;
    this.total = video.replies;
    this.likes = video.likes;
    this.favorites = video.favorites;
    this.coins = video.coins;
    if (uid) { this.check(); }
  }

  dispose(): void {
    this.disposed = true;
    this.epoch++;
    this.threadEpoch++;
    this.folderEpoch++;
    this.sheet = () => {};
    this.toast = () => {};
  }

  async check(): Promise<void> {
    if (!this.uid || this.checking || this.writing) { return; }
    this.checking = true;
    try {
      const data = await api.relation(this.aid, this.bvid);
      this.liked = !!data.like;
      this.favorite = !!data.favorite;
      this.donated = data.coin ?? 0;
      this.followed = data.attention === undefined ? await api.following(this.creator) : !!data.attention;
      this.ready = true;
    } catch (_) { this.ready = false; }
    finally { this.checking = false; }
  }

  private allowed(requireState: boolean = false): boolean {
    if (this.disposed || this.writing) { return false; }
    if (!this.uid) { this.sheet('登录'); return false; }
    if (requireState && !this.ready) { this.toast('请先刷新互动状态'); return false; }
    return true;
  }

  private async submit(task: () => Promise<void>): Promise<void> {
    if (!this.allowed()) { return; }
    this.writing = true;
    try { await task(); }
    catch (err) { this.toast((err as Error).message || '操作失败'); }
    finally { this.writing = false; }
  }

  toggleLike(): void {
    if (!this.allowed(true)) { return; }
    this.submit(async () => {
      await api.like(this.aid, !this.liked);
      this.liked = !this.liked;
      this.likes = Math.max(0, this.likes + (this.liked ? 1 : -1));
      this.toast(this.liked ? '已点赞' : '已取消点赞');
    });
  }

  follow(): void {
    if (!this.allowed(true) || this.uid === String(this.creator)) { return; }
    if (this.followed) { this.sheet('取消关注'); return; }
    this.setFollow(true);
  }

  setFollow(value: boolean): void {
    if (!this.allowed(true) || this.followed === value) { return; }
    this.submit(async () => {
      await api.follow(this.creator, value);
      this.followed = value;
      if (!value) { this.sheet(''); }
      this.toast(value ? '已关注' : '已取消关注');
    });
  }

  openCoin(): void {
    if (!this.allowed(true)) { return; }
    if (this.uid === String(this.creator)) { this.toast('不能给自己的视频投币'); return; }
    if (this.donated >= this.limit) { this.toast('已达到投币上限'); return; }
    this.amount = 1;
    this.sheet('投币');
  }

  confirmCoin(): void {
    const n = this.amount;
    if (!this.allowed(true) || ![1, 2].includes(n) || n + this.donated > this.limit) { return; }
    this.submit(async () => {
      try {
        await api.coin(this.aid, n);
        this.donated += n;
        this.coins += n;
        this.toast('已投 ' + n + ' 枚硬币');
        this.sheet('');
      } catch (e) {
        this.ready = false;
        this.toast((e as Error).message);
      }
    });
  }

  async openFolders(): Promise<void> {
    if (!this.allowed()) { return; }
    const token = ++this.folderEpoch;
    this.folderError = '';
    this.folders = [];
    this.selected = [];
    this.folderLoading = true;
    this.sheet('收藏到');
    try {
      const list = await api.folders(this.uid, this.aid);
      if (token !== this.folderEpoch) { return; }
      this.folders = list;
      this.selected = list.filter((v: api.Folder) => !!v.fav_state).map((v: api.Folder) => v.id);
      this.favorite = this.selected.length > 0;
    } catch (e) { if (token === this.folderEpoch) { this.folderError = (e as Error).message; } }
    finally { if (token === this.folderEpoch) { this.folderLoading = false; } }
  }

  selectFolder(id: number): void {
    if (this.writing) { return; }
    this.selected = this.selected.includes(id) ? this.selected.filter((v: number) => v !== id) : this.selected.concat([id]);
  }

  confirmFolders(): void {
    const add: number[] = [];
    const remove: number[] = [];
    this.folders.forEach((folder: api.Folder) => {
      if (this.selected.includes(folder.id) && !folder.fav_state) { add.push(folder.id); }
      if (!this.selected.includes(folder.id) && folder.fav_state) { remove.push(folder.id); }
    });
    if (!add.length && !remove.length) { this.sheet(''); return; }
    this.submit(async () => {
      await api.saveFolders(this.aid, add, remove);
      const now = this.selected.length > 0;
      if (this.favorite !== now) { this.favorites = Math.max(0, this.favorites + (now ? 1 : -1)); }
      this.favorite = now;
      this.sheet('');
      this.toast('已更新收藏夹');
    });
  }

  enterComments(): void {
    this.showComments = true;
    if (!this.fetched && !this.loading) { this.load(false); }
  }

  private merge(list: api.CommentItem[], rows: api.CommentItem[]): api.CommentItem[] {
    const seen = new Set<string>(list.map((item: api.CommentItem) => item.id));
    return list.concat(rows.filter((v: api.CommentItem) => {
      if (seen.has(v.id)) { return false; }
      seen.add(v.id);
      return true;
    }));
  }

  async load(more: boolean, latest: boolean = this.newest): Promise<void> {
    if (this.writing || (more && (!this.next || this.loading))) { return; }
    const token = ++this.epoch;
    this.loading = true;
    this.error = '';
    if (!more) {
      this.pagination.reset();
      this.newest = latest;
      this.items = [];
      this.next = 0;
      this.closeThread();
    }
    try {
      const page = await api.comments(this.aid, this.next, '', latest);
      if (token !== this.epoch) { return; }
      this.items = this.merge(this.items, page.rows);
      this.next = page.next;
      this.total = page.total;
      this.fetched = true;
      console.info('Lili comments count=' + this.items.length + ' newest=' + latest);
    } catch (e) { if (token === this.epoch) { this.error = (e as Error).message; } }
    finally { if (token === this.epoch) { this.loading = false; } }
  }

  closeThread(): void {
    this.threadEpoch++;
    this.root = '';
    this.children = [];
    this.childLoading = false;
    this.childError = '';
    this.childPage = 0;
  }

  prefetchReplies(id: string, child: string): void {
    if (!this.showComments || this.root !== id || !this.childPage || this.childError || this.childLoading) { return; }
    if (this.children.slice(-2).some((reply: api.CommentItem) => reply.id === child)) { this.expand(id); }
  }

  async expand(id: string): Promise<void> {
    if (this.disposed || this.writing) { return; }
    if (this.root !== id) {
      this.closeThread();
      this.root = id;
      this.childPage = 1;
    }
    if (this.childLoading || !this.childPage) { return; }
    const token = ++this.threadEpoch;
    this.childLoading = true;
    this.childError = '';
    try {
      const page = await api.comments(this.aid, this.childPage, id, false);
      if (token !== this.threadEpoch) { return; }
      const merged = this.merge(this.children, page.rows);
      this.childPage = merged.length > this.children.length ? page.next : 0;
      this.children = merged;
      console.info('Lili replies count=' + this.children.length);
    } catch (e) { if (token === this.threadEpoch) { this.childError = (e as Error).message; } }
    finally { if (token === this.threadEpoch) { this.childLoading = false; } }
  }

  vote(item: api.CommentItem): void {
    this.submit(async () => {
      await api.vote(this.aid, item.id, !item.liked);
      item.liked = !item.liked;
      item.likes = Math.max(0, item.likes + (item.liked ? 1 : -1));
      if (this.children.includes(item)) { this.children = this.children.slice(); }
      else { this.items = this.items.slice(); }
    });
  }

  compose(item?: api.CommentItem, rootId: string = ''): void {
    if (!this.allowed()) { return; }
    if (this.parent !== (item?.id ?? '')) { this.draft = ''; this.attachments = []; }
    this.parent = item?.id ?? '';
    this.replyRoot = rootId;
    this.target = item?.author ?? '';
    this.sheet('发表评论');
  }

  send(encode?: (uri: string) => Promise<ArrayBuffer>): void {
    const text = this.draft.trim();
    if (!text && !this.attachments.length) { return; }
    const root = this.replyRoot;
    this.submit(async () => {
      const pictures: api.Picture[] = [];
      for (const uri of this.attachments) {
        if (!encode) { throw new Error('无法读取图片'); }
        const bytes = await encode(uri);
        if (this.disposed) { return; }
        pictures.push(await api.uploadPicture(bytes));
        if (this.disposed) { return; }
      }
      const result = await api.publish(this.aid, text || '[图片]', root, this.parent, pictures);
      if (this.disposed) { return; }
      if (result && !result.pictures.length && pictures.length) {
        result.pictures = this.attachments.slice();
      }
      this.draft = '';
      this.attachments = [];
      this.sheet('');
      this.toast('已提交，展示以审核结果为准');
      if (!result) { return; }
      this.total++;
      if (!root) {
        this.items = this.merge([result], this.items);
      } else {
        const original = this.items.find((v: api.CommentItem) => v.id === root);
        if (original) {
          original.children++;
          original.preview = [result.author + '：' + (result.text || '[图片]')].concat(original.preview).slice(0, 2);
          this.items = this.items.slice();
        }
        if (this.root !== root) {
          this.closeThread();
          this.root = root;
          this.childPage = (original?.children ?? 0) > 1 ? 1 : 0;
        }
        this.children = this.merge([result], this.children);
      }
    });
  }
}
