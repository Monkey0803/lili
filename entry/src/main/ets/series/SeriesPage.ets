import { Pagination } from '../ui/Pagination';
import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { huiExtent } from 'harmony_ui';
import { FollowButton } from './FollowButton';
import { RetryAction } from '../ui/Appearance';
import { NavigationPage } from '../ui/NavigationPage';
import { HuiTheme, HuiButton, HuiEmptyState } from 'harmony_ui';
import { Updates } from './Updates';
import { Recent } from '../personal/Recent';
import { EntryItem } from '../personal/Library';
import { pgc } from '../data/Transport';
import { timeLabel, count, Part, VideoInfo } from '../data/Bili';
import { CATEGORIES, isFollowList, Poster, Season, posters, toVideo } from './Series';

@Component
export struct SeriesPage {
  readonly pagination: Pagination = new Pagination();
  @Consume ui: HuiTheme;
  @Prop topInset: number = 0;
  @Prop clearance: number = 0;
  scroll: (delta: number, offset: number) => void = () => {};
  choose: (id: number) => void = () => {};
  invalidate: () => void = () => {};
  @Prop @Watch('reloadLibrary') revision: number = 0;
  reloadLibrary(): void { if (!this.seasonId && isFollowList(this.kind)) { this.reset(); } }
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
  navigation: NavigationPage = new NavigationPage();
  login: () => void = () => {};
  play: (video: VideoInfo, cid: number) => void = () => {};
  @Prop @Watch('filtersChanged') kind: number = 0;
  @Prop @Watch('filtersChanged') order: number = 0;
  @State items: Poster[] = [];
  @State video?: VideoInfo = undefined;
  @State season?: Season = undefined;
  @State busy: boolean = false;
  @State more: boolean = true;
  @State error: string = '';
  @State notice: string = '';
  private page: number = 0;
  private version: number = 0;

  aboutToAppear(): void {
    this.navigation.refresh = () => {
      if (this.seasonId) { this.changed(); }
      else { this.updates.check(true); this.reset(); }
    };
    this.changed();
  }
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
    this.error = '';
    this.notice = '';
    this.season = undefined;
    this.video = undefined;
    if (this.seasonId) { this.loadDetail(); }
    else if (!this.page) { this.reset(); }
  }

  filtersChanged(): void {
    if (!this.seasonId) { this.reset(); }
  }

  private reset(): void {
    this.pagination.reset();
    this.version++;
    this.items = [];
    this.page = 0;
    this.more = true;
    this.busy = false;
    this.error = '';
    this.navigation.scroller.scrollEdge(Edge.Top);
    this.next();
  }

  private prefetch(): void {
    if (!this.error && !this.busy && this.more && this.items.length &&
      this.pagination.take(this.items.length + (this.updates.pending.length || this.updates.error ? 1 : 0), 5)) {
      this.next();
    }
  }

  private async next(): Promise<void> {
    if (this.busy || !this.more || this.seasonId || (!this.uid && isFollowList(this.kind))) { return; }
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
      const update = this.updates.pending.find((p: Poster) => p.season_id === season.season_id);
      const latest = update?.new_ep?.id || (this.updates.following(this.video) ? season.new_ep?.id : 0);
      if (latest) { this.updates.seen(season.season_id, latest); }
    } catch (e) {
      if (token === this.version) { this.error = (e as Error).message; }
    } finally {
      if (token === this.version) { this.busy = false; }
    }
  }

  @Builder
  indexGrid() {
    Grid(this.navigation.scroller) {
      if (this.updates.pending.length || this.updates.error) {
        GridItem() {
          Column({ space: $r('app.float.hui_space_s') }) {
            if (this.updates.pending.length) {
              Scroll() {
                Row({ space: $r('app.float.hui_space_m') }) {
                  ForEach(this.updates.pending, (p: Poster) => {
                    Text('追番更新  ·  ' + p.title + '  ' + (p.new_ep?.index_show || p.new_ep?.title || ''))
                      .fontSize($r('app.float.hui_font_size_section')).fontColor(this.ui.accent).backgroundColor(this.ui.tint).padding($r('app.float.hui_space_dense')).borderRadius($r('app.float.hui_radius_media'))
                      .onClick(() => { this.choose(p.season_id); })
                  }, (p: Poster) => p.season_id + ':' + p.new_ep?.id)
                }
              }.width('100%').align(Alignment.Start).scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off)
                .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
            }
            if (this.updates.error) {
              RetryAction({ message: this.updates.error, label: '重新检查更新', run: () => this.updates.check(true) })
            }
          }.width('100%')
        }.columnStart(0).columnEnd(2)
      }
      if (isFollowList(this.kind) && !this.uid) {
        GridItem() {
          HuiButton({ theme: this.ui, label: '登录查看' + CATEGORIES[this.kind],
            immersive: this.ui.immersive, onTap: this.login }).margin($r('app.float.hui_space_section'))
        }.columnStart(0).columnEnd(2)
      } else {
        ForEach(this.items, (p: Poster) => {
          GridItem() {
            Column({ space: $r('app.float.hui_space_xs') }) {
              Stack({ alignContent: Alignment.TopEnd }) {
                Image(p.cover.replace('http:', 'https:') + '@320w_426h_1c.webp')
                  .width('100%').aspectRatio(0.75).borderRadius($r('app.float.hui_radius_media')).backgroundColor($r('app.color.subtle'))
                if (p.badge) {
                  Text(p.badge).fontSize($r('app.float.hui_font_size_metadata')).fontColor(Color.White).backgroundColor(this.ui.fill)
                    .padding($r('app.float.hui_space_xs')).borderRadius($r('app.float.hui_radius_thumbnail')).margin($r('app.float.hui_space_xs'))
                }
              }
              Text(p.title).fontSize($r('app.float.hui_font_size_section')).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(p.index_show || p.new_ep?.index_show || p.order || '').fontSize($r('app.float.hui_font_size_label')).fontColor($r('app.color.secondary')).maxLines(1)
            }.alignItems(HorizontalAlign.Start).onClick(() => { this.choose(p.season_id); })
          }
        }, (p: Poster) => String(p.season_id))
      }
    }.columnsTemplate('1fr 1fr 1fr').columnsGap($r('app.float.hui_space_dense')).rowsGap($r('app.float.hui_space_l')).layoutWeight(1)
      .width('100%').scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
      .contentStartOffset(this.topInset)
      .contentEndOffset(this.clearance)
      .onDidScroll((delta: number, state: ScrollState) => {
        if (state === ScrollState.Scroll) { this.pagination.drag(delta); this.prefetch(); }
        if (state !== ScrollState.Idle) { this.scroll(delta, this.navigation.scroller.currentOffset()?.yOffset ?? 0); }
      })
      .onReachStart(() => this.scroll(0, 0))
      .onScrollIndex((first: number, last: number) => {
        this.pagination.range(first, last);
        this.prefetch();
      })
      .onScrollStop(() => this.pagination.stop())
      .onReachEnd(() => this.prefetch())
    if (!this.busy && !this.error && !this.items.length && (!isFollowList(this.kind) || this.uid)) {
      HuiEmptyState({ message: '暂无内容' }).margin($r('app.float.hui_space_l'))
    }
  }

  @Builder
  details(s: Season, v: VideoInfo) {
    List({ scroller: this.navigation.scroller, space: huiExtent(this.getUIContext(), $r('app.float.hui_space_dense')) }) {
      ListItem() {
        Column({ space: $r('app.float.hui_space_m') }) {
          Row({ space: $r('app.float.hui_space_m') }) {
            Image(v.pic).width($r('app.float.series_cover_width')).height($r('app.float.series_cover_height')).borderRadius($r('app.float.hui_radius_media')).backgroundColor($r('app.color.subtle'))
            Column({ space: $r('app.float.hui_space_s') }) {
              Text(v.title).fontSize($r('app.float.hui_font_size_dialog')).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
              Text((s.styles ?? []).join(' · ')).fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary')).maxLines(2)
              Text(count(v.views) + ' 播放').fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary'))
              FollowButton({ video: v, updates: this.updates, uid: this.uid, login: this.login,
                invalidate: this.invalidate, failed: (message: string) => { this.notice = message; } })
            }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          }.width('100%')
          if (this.notice) {
            RetryAction({ message: this.notice, label: '刷新详情', run: () => this.changed() })
          }
          if (this.recent.setting(this.uid, 'resume', true) && this.history.length && this.history[0].progress > 0 &&
            v.parts.some((part: Part) => part.cid === this.history[0].cid)) {
            Row({ space: $r('app.float.hui_space_compact') }) {
              SymbolGlyph($r('sys.symbol.play_fill')).fontSize($r('app.float.hui_icon_16')).fontColor([this.ui.accent])
              Text('继续播放  ·  ' + timeLabel(this.history[0].progress) + '  ' + this.history[0].note)
                .fontSize($r('app.float.hui_font_size_section')).fontColor(this.ui.accent).height($r('app.float.hui_control_compact')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
            }.height($r('app.float.hui_control_small')).width('100%').accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
              .onClick(() => this.play(v, this.history[0].cid))
          }
          Text(v.description).fontColor($r('app.color.secondary')).fontSize($r('app.float.hui_font_size_section')).lineHeight($r('app.float.hui_line_height_section'))
          Text(v.parts.length ? '选集 · ' + v.parts.length : '暂无可播放剧集').fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
        }.alignItems(HorizontalAlign.Start).padding({ top: $r('app.float.hui_space_s'), bottom: $r('app.float.hui_space_xs') })
      }
      ForEach(v.parts, (part: Part) => {
        ListItem() {
          Row({ space: $r('app.float.hui_space_dense') }) {
            SymbolGlyph($r('sys.symbol.play_fill')).fontSize($r('app.float.hui_icon_16')).fontColor([this.ui.accent])
            Text(part.part).fontSize($r('app.float.hui_font_size_compact')).fontColor($r('app.color.ink')).layoutWeight(1)
            Text(this.progress(part)).fontColor(this.ui.accent).fontSize($r('app.float.hui_font_size_label'))
          }.width('100%').padding($r('app.float.hui_space_m')).borderRadius($r('app.float.hui_radius_media')).backgroundColor($r('app.color.subtle'))
            .onClick(() => this.play(v, part.cid))
        }
      }, (p: Part) => String(p.epId) + this.progress(p))
    }.layoutWeight(1).width('100%').contentStartOffset(this.topInset)
      .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
      .contentEndOffset(this.clearance)
  }

  build() {
    Column() {
      if (this.seasonId && !this.video) { Row().height(this.topInset) }
      if (!this.seasonId) {
        this.indexGrid()
      }
      if (this.seasonId && this.season && this.video) { this.details(this.season, this.video) }
      if (this.busy) { LoadingProgress().width($r('app.float.hui_size_34')).height($r('app.float.hui_size_34')).color(this.ui.accent) }
      if (this.error) {
        RetryAction({ message: this.error, run: () => { if (this.seasonId) { this.loadDetail(); } else { this.next(); } } })
          .margin({ bottom: this.clearance })
      }
    }.width('100%').height('100%').padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') }).backgroundColor($r('app.color.start'))
  }
}
