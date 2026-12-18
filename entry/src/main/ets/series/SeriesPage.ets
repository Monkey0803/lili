import { HuiTheme } from '@yostar/harmony-ui';
import { IconAction } from '../ui/Appearance';
import { Updates } from './Updates';
import { Recent } from '../personal/Recent';
import { EntryItem } from '../personal/Library';
import { pgc } from '../data/Transport';
import { timeLabel, count, Part, VideoInfo } from '../data/Bili';
import { CATEGORIES, ORDERS, Poster, Season, posters, follow, toVideo } from './Series';

@Component
export struct SeriesPage {
  @Consume ui: HuiTheme;
  @Prop collapsed: boolean = false;
  @Prop clearance: number = 0;
  scroll: (delta: number, offset: number) => void = () => {};
  choose: (id: number) => void = () => {};
  invalidate: () => void = () => {};
  @Prop @Watch('reloadLibrary') revision: number = 0;
  reloadLibrary(): void { if (!this.seasonId && this.kind >= 6) { this.reset(this.kind, this.order); } }
  @ObjectLink updates: Updates;
  recent: Recent = new Recent();
  @Prop @Watch('returned') watching: boolean = false;
  @State history: EntryItem[] = [];

  returned(): void {
    // Wait for WatchPage.aboutToDisappear to persist the final position.
    if (!this.watching) { setTimeout(() => this.readHistory(), 0); }
  }

  private readHistory(): void {
    this.history = this.seasonId ? this.recent.episodes(this.uid, this.seasonId) : [];
  }

  private progress(part: Part): string {
    const row = this.history.find((e: EntryItem) => e.epId === part.epId);
    return !row ? '' : row.progress < 0 ? '已看完' : timeLabel(row.progress);
  }

  @Prop seasonId: number = 0;
  @Prop @Watch('accountChanged') uid: string;
  back: () => void = () => {};
  login: () => void = () => {};
  play: (video: VideoInfo, cid: number) => void = () => {};
  @State kind: number = 0;
  @State order: number = 0;
  @State items: Poster[] = [];
  @State video?: VideoInfo = undefined;
  @State season?: Season = undefined;
  @State busy: boolean = false;
  @State writing: boolean = false;
  @State followed: boolean = false;
  @State more: boolean = true;
  @State error: string = '';
  @State notice: string = '';
  private page: number = 0;
  private version: number = 0;
  private grid: Scroller = new Scroller();

  aboutToAppear(): void { this.changed(); }
  aboutToDisappear(): void { this.version++; }

  accountChanged(): void {
    this.items = [];
    this.page = 0;
    this.changed();
  }

  changed(): void {
    this.version++;
    this.readHistory();
    this.busy = false;
    this.writing = false;
    this.error = '';
    this.notice = '';
    this.season = undefined;
    this.video = undefined;
    if (this.seasonId) { this.loadDetail(); }
    else if (!this.page) { this.reset(this.kind, this.order); }
  }

  private reset(kind: number, order: number): void {
    this.version++;
    this.kind = kind;
    this.order = order;
    this.items = [];
    this.page = 0;
    this.more = true;
    this.busy = false;
    this.error = '';
    this.grid.scrollEdge(Edge.Top);
    this.next();
  }

  private async next(): Promise<void> {
    if (this.busy || !this.more || this.seasonId || (!this.uid && this.kind >= 6)) { return; }
    const token = ++this.version;
    this.busy = true;
    this.error = '';
    try {
      const data = await posters(this.kind, this.order, this.page + 1, this.uid);
      if (token !== this.version) { return; }
      const ids = new Set<number>(this.items.map((p: Poster) => p.season_id));
      const rows = (data.list ?? []).filter((p: Poster) => {
        if (!p.season_id || ids.has(p.season_id)) { return false; }
        ids.add(p.season_id);
        return true;
      });
      this.items = this.items.concat(rows);
      this.page++;
      this.more = rows.length > 0 && (data.has_next !== undefined ? !!data.has_next : this.page * 18 < (data.total ?? 0));
    } catch (e) {
      if (token === this.version) { this.error = (e as Error).message; }
    } finally {
      if (token === this.version) { this.busy = false; }
    }
  }

  private async loadDetail(): Promise<void> {
    const token = ++this.version;
    this.busy = true;
    this.error = '';
    try {
      const season = await pgc<Season>('view/web/season?season_id=' + this.seasonId);
      if (token !== this.version) { return; }
      this.video = toVideo(season);
      this.season = season;
      this.followed = !!season.user_status?.follow;
      const update = this.updates.pending.find((p: Poster) => p.season_id === season.season_id);
      const latest = update?.new_ep?.id || (this.followed ? season.new_ep?.id : 0);
      if (latest) { this.updates.seen(season.season_id, latest); }
    } catch (e) {
      if (token === this.version) { this.error = (e as Error).message; }
    } finally {
      if (token === this.version) { this.busy = false; }
    }
  }

  private async toggle(): Promise<void> {
    if (!this.uid) { this.login(); return; }
    if (this.writing) { return; }
    const token = this.version;
    this.writing = true;
    this.notice = '';
    try {
      await follow(this.seasonId, !this.followed);
      if (token !== this.version) { return; }
      this.followed = !this.followed;
      this.updates.seen(this.seasonId, this.followed ? this.season?.new_ep?.id : 0);
      this.updates.check(true);
      this.invalidate();
    } catch (e) {
      if (token === this.version) { this.notice = (e as Error).message; }
    } finally {
      if (token === this.version) { this.writing = false; }
    }
  }

  @Builder
  filters(labels: string[], categories: boolean) {
    Scroll() {
      Row({ space: 14 }) {
        ForEach(labels, (label: string, i: number) => {
          Text(label).fontSize(categories ? 16 : 14).height(38)
            .fontWeight((categories ? this.kind : this.order) === i ? FontWeight.Bold : FontWeight.Regular)
            .fontColor((categories ? this.kind : this.order) === i ? this.ui.accent : $r('app.color.secondary'))
            .onClick(() => this.reset(categories ? i : this.kind, categories ? this.order : i))
        })
      }
    }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%').align(Alignment.Start)
  }

  @Builder
  indexGrid() {
    if (this.updates.pending.length) {
      Scroll() {
        Row({ space: 12 }) {
          ForEach(this.updates.pending, (p: Poster) => {
            Text('追番更新  ·  ' + p.title + '  ' + (p.new_ep?.index_show || p.new_ep?.title || ''))
              .fontSize(14).fontColor(this.ui.accent).backgroundColor(this.ui.tint).padding(10).borderRadius(10)
              .onClick(() => { this.choose(p.season_id); })
          }, (p: Poster) => p.season_id + ':' + p.new_ep?.id)
        }
      }.width('100%').align(Alignment.Start).scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off)
    }
    if (this.updates.error) {
      Text(this.updates.error).fontColor(this.ui.accent).fontSize(13).height(34).onClick(() => this.updates.check(true))
    }
    this.filters(CATEGORIES, true)
    if (this.kind < 6) { this.filters(ORDERS, false) }
    if (this.kind >= 6 && !this.uid) {
      Button('登录查看' + CATEGORIES[this.kind]).backgroundColor(this.ui.fill).margin(30).onClick(this.login)
    } else {
      Grid(this.grid) {
        ForEach(this.items, (p: Poster) => {
          GridItem() {
            Column({ space: 5 }) {
              Stack({ alignContent: Alignment.TopEnd }) {
                Image(p.cover.replace('http:', 'https:') + '@320w_426h_1c.webp')
                  .width('100%').aspectRatio(0.75).borderRadius(10).backgroundColor($r('app.color.subtle'))
                if (p.badge) {
                  Text(p.badge).fontSize(11).fontColor(Color.White).backgroundColor(this.ui.fill)
                    .padding(4).borderRadius(6).margin(4)
                }
              }
              Text(p.title).fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(p.index_show || p.new_ep?.index_show || p.order || '').fontSize(12).fontColor($r('app.color.secondary')).maxLines(1)
            }.alignItems(HorizontalAlign.Start).onClick(() => { this.choose(p.season_id); })
          }
        }, (p: Poster) => String(p.season_id))
      }.columnsTemplate('1fr 1fr 1fr').columnsGap(10).rowsGap(18).layoutWeight(1).margin({ top: 8 })
        .contentEndOffset(this.clearance)
        .onDidScroll((delta: number, state: ScrollState) => {
          if (state !== ScrollState.Idle) { this.scroll(delta, this.grid.currentOffset()?.yOffset ?? 0); }
        })
        .onReachEnd(() => { if (!this.error) { this.next(); } })
      if (!this.busy && !this.error && !this.items.length) { Text('暂无内容').fontColor($r('app.color.secondary')).margin(18) }
    }
  }

  @Builder
  details(s: Season, v: VideoInfo) {
    List({ space: 10 }) {
      ListItem() {
        Column({ space: 12 }) {
          Row({ space: 14 }) {
            Image(v.pic).width(102).height(138).borderRadius(10).backgroundColor($r('app.color.subtle'))
            Column({ space: 9 }) {
              Text(v.title).fontSize(19).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
              Text((s.styles ?? []).join(' · ')).fontSize(13).fontColor($r('app.color.secondary')).maxLines(2)
              Text(count(v.views) + ' 播放').fontSize(13).fontColor($r('app.color.secondary'))
              Button(this.writing ? '处理中…' : (this.followed ? '已' : '') +
                (s.type === 1 || s.type === 4 ? '追番' : '追剧'))
                .height(34).fontSize(14).backgroundColor(this.followed ? $r('app.color.subtle') : this.ui.fill)
                .fontColor(this.followed ? $r('app.color.secondary') : Color.White).enabled(!this.writing).onClick(() => this.toggle())
            }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          }.width('100%')
          if (this.notice) { Text(this.notice + ' · 刷新').fontColor(this.ui.accent).onClick(() => this.changed()) }
          if (this.recent.setting(this.uid, 'resume', true) && this.history.length && this.history[0].progress > 0 &&
            v.parts.some((part: Part) => part.cid === this.history[0].cid)) {
            Text('继续播放  ·  ' + timeLabel(this.history[0].progress) + '  ' + this.history[0].note)
              .fontSize(14).fontColor(this.ui.accent).height(38).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              .onClick(() => this.play(v, this.history[0].cid))
          }
          Text(v.description).fontColor($r('app.color.secondary')).fontSize(14).lineHeight(21)
          Text(v.parts.length ? '选集 · ' + v.parts.length : '暂无可播放剧集').fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
        }.alignItems(HorizontalAlign.Start).padding({ top: 8, bottom: 4 })
      }
      ForEach(v.parts, (part: Part) => {
        ListItem() {
          Row({ space: 10 }) {
            SymbolGlyph($r('sys.symbol.play_fill')).fontSize(16).fontColor([this.ui.accent])
            Text(part.part).fontSize(15).fontColor($r('app.color.ink')).layoutWeight(1)
            Text(this.progress(part)).fontColor(this.ui.accent).fontSize(12)
          }.width('100%').padding(14).borderRadius(10).backgroundColor($r('app.color.subtle'))
            .onClick(() => this.play(v, part.cid))
        }
      }, (p: Part) => String(p.epId) + this.progress(p))
    }.layoutWeight(1).width('100%')
  }

  build() {
    Column() {
      Row() {
        if (this.seasonId) { IconAction({ label: '返回', symbol: $r('sys.symbol.chevron_left'), run: this.back }) } else { Blank().width(48) }
        Blank()
        Text(this.seasonId ? '剧集详情' : '番剧').fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
        Blank()
        IconAction({ label: '刷新', symbol: $r('sys.symbol.arrow_clockwise'), run: () => { if (this.seasonId) { this.changed(); } else { this.updates.check(true); this.reset(this.kind, this.order); } } })
      }.width('100%').height(this.collapsed ? 0 : 48).clip(true)
        .animation({ duration: 180, curve: Curve.EaseOut })
      if (!this.seasonId) {
        Column() { this.indexGrid() }.width('100%').layoutWeight(1)
      }
      if (this.seasonId && this.season && this.video) { this.details(this.season, this.video) }
      if (this.busy) { LoadingProgress().width(34).height(34).color(this.ui.accent) }
      if (this.error) {
        Text(this.error + ' · 点击重试').fontColor(this.ui.accent).padding(12)
          .margin({ bottom: this.collapsed ? 0 : this.clearance })
          .onClick(() => { if (this.seasonId) { this.loadDetail(); } else { this.next(); } })
      }
    }.width('100%').height('100%').padding({ left: 16, right: 16 }).backgroundColor($r('app.color.start'))
  }
}
