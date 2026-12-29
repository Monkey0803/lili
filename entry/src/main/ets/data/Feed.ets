import { Pagination } from '../ui/Pagination';
import { Query } from '../search/Query';
import { Hit, lookup } from '../search/Lookup';
import { browse, decodeRank, encodeRank, FeedTab, RANK_RESTRICTED, VideoInfo } from './Bili';

export interface Channel { id: number; name: string }
export const CHANNELS: Channel[] = [
  { id: 1008, name: '游戏' }, { id: 1003, name: '音乐' }, { id: 1005, name: '动画' },
  { id: 1010, name: '知识' }, { id: 1012, name: '科技' }, { id: 1020, name: '美食' },
  { id: 1001, name: '影视' }, { id: 1004, name: '舞蹈' }, { id: 1018, name: '运动' },
  { id: 1024, name: '动物' }, { id: 1013, name: '汽车' }, { id: 1014, name: '时尚' },
  { id: 1002, name: '娱乐' }, { id: 1007, name: '鬼畜' }
];

export class VideoSource implements IDataSource {
  private listeners: DataChangeListener[] = [];
  private items: VideoInfo[] = [];
  private revision: number = 0;

  get version(): number { return this.revision; }
  totalCount(): number { return this.items.length; }
  getData(index: number): VideoInfo { return this.items[index]; }
  key(item: VideoInfo): string { return this.revision + ':' + item.bvid; }
  registerDataChangeListener(listener: DataChangeListener): void {
    if (!this.listeners.includes(listener)) { this.listeners.push(listener); }
  }
  unregisterDataChangeListener(listener: DataChangeListener): void {
    this.listeners = this.listeners.filter((l: DataChangeListener) => l !== listener);
  }
  replace(items: VideoInfo[]): void {
    this.revision++;
    this.items = items;
    this.listeners.forEach((l: DataChangeListener) => l.onDatasetChange([{ type: DataOperationType.RELOAD }]));
  }
  append(batch: VideoInfo[]): void {
    if (!batch.length) { return; }
    const index = this.items.length;
    this.items.push(...batch);
    this.listeners.forEach((listener: DataChangeListener) => {
      listener.onDatasetChange([{ type: DataOperationType.ADD, index: index, count: batch.length }]);
    });
  }
}

export interface RankStore {
  readRank(rid: number): string;
  saveRank(rid: number, data: string): void;
}

class Timeline {
  items: VideoInfo[] = [];
  seen: Set<string> = new Set<string>();
  page: number = 0;
  fresh: number = 0;
  offset: number = 0;
  more: boolean = true;
  fallback: boolean = false;
}

export enum Load { Initial, Refresh, More }

@Observed
export class Feed {
  entrance: number = 0;
  readonly pagination: Pagination = new Pagination();
  rankStore?: RankStore;
  cachedRank: boolean = false;
  filters: Query = new Query();
  hits: Hit[] = [];
  source: VideoSource = new VideoSource();
  section: FeedTab = FeedTab.Recommend;
  channel: number = 0;
  query: string = '';
  size: number = 0;
  busy: boolean = false;
  refreshing: boolean = false;
  error: string = '';
  more: boolean = true;
  fallback: boolean = false;
  private dismissed: Set<string> = new Set<string>();

  dismiss(bvid: string): void {
    if (this.section !== FeedTab.Recommend && this.section !== FeedTab.Desktop) { return; }
    this.dismissed.add(bvid);
    this.history.forEach((list: Timeline, key: number) => {
      if (key === FeedTab.Recommend || key === FeedTab.Desktop) {
        list.items = list.items.filter((v: VideoInfo) => v.bvid !== bvid);
      }
    });
    this.source.replace(this.current.items);
    this.sync();
    if (!this.size && this.more) { this.load(Load.More); }
  }

  private retryMode: Load = Load.Initial;
  private generation: number = 0;
  private current: Timeline = new Timeline();
  private history: Map<number, Timeline> = new Map<number, Timeline>();

  clearAccount(): void {
    this.generation++;
    this.pagination.reset();
    this.busy = false;
    this.refreshing = false;
    this.hits = [];
    this.error = '';
    this.retryMode = Load.Initial;
    this.history.clear();
    this.dismissed.clear();
    this.current = new Timeline();
    this.source.replace([]);
    this.sync();
  }

  select(section: FeedTab, channel: number, query: string, offset: number, filters: Query = new Query()): number {
    this.generation++;
    this.pagination.reset();
    this.current.offset = offset;
    this.section = section;
    this.channel = channel;
    this.query = query;
    this.filters = filters;
    this.hits = [];
    this.error = '';
    this.refreshing = false;
    this.busy = false;
    const key = section === FeedTab.Channel ? CHANNELS[channel].id : section;
    const previous = this.history.get(key);
    this.current = previous ?? new Timeline();
    if (section !== FeedTab.Search) { this.history.set(key, this.current); }
    this.source.replace(this.current.items);
    this.sync();
    if (!this.current.page) { this.load(Load.Initial); }
    return this.current.offset;
  }

  private sync(): void {
    this.cachedRank = this.current.page === 0 && this.current.items.length > 0;
    this.size = this.current.items.length;
    this.more = this.current.more;
    this.fallback = this.current.fallback;
  }

  retry(): void { this.load(this.retryMode); }

  async load(mode: Load): Promise<void> {
    const append = mode === Load.More;
    if ((append && !this.more) || (this.busy && mode !== Load.Refresh) || this.refreshing) { return; }
    if (!append) { this.pagination.reset(); }
    const token = ++this.generation;
    const timeline = this.current;
    this.busy = true;
    this.refreshing = mode === Load.Refresh;
    this.error = '';
    this.retryMode = mode;
    const rid = this.section === FeedTab.Ranking ? 0 : CHANNELS[this.channel].id;
    const ranking = this.section === FeedTab.Ranking || this.section === FeedTab.Channel;
    let page = append ? timeline.page + 1 : 1;
    let fresh = timeline.fresh + 1;
    try {
      if (this.section === FeedTab.Search && this.filters.kind !== 0) {
        const result = await lookup(this.query, page, this.filters);
        if (token !== this.generation) { return; }
        const old: Hit[] = append ? this.hits : [];
        const seen = new Set<string>(old.map((v: Hit) => v.id));
        this.hits = old.concat(result.rows.filter((v: Hit) => {
          if (seen.has(v.id)) { return false; }
          seen.add(v.id);
          return true;
        }));
        timeline.page = page;
        this.more = result.more && result.rows.length > 0;
        this.size = this.hits.length;
        if (!append && this.size) { this.entrance++; }
        console.info('Lili category kind=' + this.filters.kind + ' page=' + page + ' total=' + this.size);
        return;
      }
      // A recommendation page may consist entirely of previously seen BVs.
      for (let attempt = 0; attempt < 3; attempt++) {
        const result = await browse(this.section, this.query, rid, page, fresh, append && timeline.fallback, this.filters,
          () => token === this.generation);
        if (token !== this.generation) { return; }
        const ids = new Set<string>();
        const batch = result.videos.filter((v: VideoInfo) => {
          if ((this.section === FeedTab.Recommend || this.section === FeedTab.Desktop) &&
            this.dismissed.has(v.bvid)) { return false; }
          if ((append && timeline.seen.has(v.bvid)) || ids.has(v.bvid)) { return false; }
          ids.add(v.bvid);
          return true;
        });
        if (append && !batch.length && result.hasMore && attempt < 2 && this.pagination.skipDuplicate()) {
          page++;
          fresh++;
          continue;
        }
        timeline.page = page;
        timeline.fresh = fresh;
        timeline.more = result.hasMore && (batch.length > 0 || (append && attempt < 2));
        timeline.fallback = result.fallback;
        if (append) {
          batch.forEach((v: VideoInfo) => { timeline.seen.add(v.bvid); });
          this.source.append(batch);
        } else {
          timeline.offset = 0;
          timeline.seen = ids;
          timeline.items = batch;
          this.source.replace(timeline.items);
          if (batch.length) { this.entrance++; }
        }
        this.sync();
        if (ranking && this.rankStore && batch.length) {
          this.rankStore.saveRank(rid, encodeRank(rid, batch));
        }
        console.info('Lili feed section=' + this.section + ' rid=' + (this.section === FeedTab.Channel ? rid : 0) +
          ' mode=' + mode + ' page=' + page + ' fresh=' + fresh + ' added=' + batch.length +
          ' total=' + this.size + ' more=' + this.more + ' fallback=' + this.fallback);
        return;
      }
    } catch (err) {
      if (token === this.generation) {
        if (ranking && !timeline.items.length && this.rankStore) {
          const cached = decodeRank(rid, this.rankStore.readRank(rid));
          if (cached.length) {
            timeline.items = cached;
            timeline.more = false;
            this.source.replace(cached);
            this.sync();
          }
        }
        if (this.cachedRank) {
          this.error = '暂时无法更新，点击重试';
        } else if ((err as Error).message === RANK_RESTRICTED) {
          this.error = this.size ? '榜单请求受限，已保留原列表' : RANK_RESTRICTED;
        } else {
          this.error = this.refreshing ? '刷新失败，已保留原列表' : '加载失败，请稍后重试';
        }
        console.warn('Lili feed request failed section=' + this.section);
      }
    } finally {
      if (token === this.generation) {
        this.refreshing = false;
        this.busy = false;
      }
    }
  }
}
