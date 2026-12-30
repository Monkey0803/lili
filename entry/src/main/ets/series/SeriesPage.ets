import { FirstBatch } from '../motion/FirstBatch';
import { tileId } from '../motion/HomeTransition';
import { posterCount } from '../ui/Responsive';
import { Toast } from 'toast_kit';
import { episodeMarks, episodeTarget, lastEpisode } from './EpisodeLayout';
import { EpisodePreview, EpisodePanel } from './EpisodePicker';
import { ListPositions } from '../ui/ListPositions';
import { SeriesIndex } from './SeriesIndex';
import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { huiConfirmDialog, huiExtent, huiReportScroll, huiIsUserScroll } from 'harmony_ui';
import { FollowButton } from './FollowButton';
import { wallpaperPadding, readingSurface, RetryAction } from '../ui/Appearance';
import { ScrollPage } from '../ui/ScrollPage';
import { AppButtonVariant, HuiTextDialog, HuiSheet, HuiTheme, HuiButton, HuiEmptyState, HuiMediaBadge } from 'harmony_ui';
import { Updates } from './Updates';
import { Recent } from '../data/Recent';
import { pgc } from '../data/Transport';
import { timeLabel, count, Part, VideoInfo } from '../data/Bili';
import { CATEGORIES, isFollowList, Poster, Season, ORDERS, toVideo } from './Series';

@Component
export struct SeriesPage {
  @Consume wallpaperVisible: boolean;
  @State columns: number = 3;
  private manualScroll: boolean = false;
  private positions: ListPositions = new ListPositions();
  private indexes: Map<number, SeriesIndex> = new Map<number, SeriesIndex>();
  @State entrance: FirstBatch = new FirstBatch();
  private batchChanged(): void {
    this.entrance.show(this.getUIContext(), this.listing.pagination, this.listing.entrance);
  }

  @State @Watch('batchChanged') listing: SeriesIndex = new SeriesIndex();
  @Consume ui: HuiTheme;
  @Prop topInset: number = 0;
  @Prop clearance: number = 0;
  scroll: (delta: number, offset: number) => void = () => {};
  posterId: string = '';
  posterReady: () => void = () => {};
  choose: (id: number, key: string, pic: string) => void = () => {};
  invalidate: () => void = () => {};
  @Prop @Watch('reloadLibrary') revision: number = 0;
  reloadLibrary(): void {
    if (this.seasonId) { return; }
    CATEGORIES.forEach((_: string, kind: number) => {
      if (isFollowList(kind)) { this.indexes.delete(kind * ORDERS.length); }
    });
    if (isFollowList(this.kind)) { this.reset(); }
  }
  @ObjectLink updates: Updates;
  recent: Recent = new Recent();
  @Prop @Watch('returned') watching: boolean = false;
  @State marks: number[] = [];
  @State anchor: number = 0;
  @State resumeIndex: number = -1;
  @State clearing: boolean = false;

  returned(): void {
    // Wait for WatchPage.aboutToDisappear to persist the final position.
    if (!this.watching) { setTimeout(() => this.readHistory(), 0); }
  }

  private readHistory(locate: boolean = true): void {
    if (!this.seasonId || !this.video) { return; }
    const parts = this.video.parts;
    const history = this.recent.episodes(this.uid, this.seasonId);
    this.marks = episodeMarks(parts, history);
    const last = history[lastEpisode(parts, history)];
    this.resumeIndex = last && last.progress > 0 ? parts.findIndex((part: Part) => part.epId === last.epId) : -1;
    if (locate) { this.anchor = Math.max(0, episodeTarget(parts, history)); }
  }

  private clearProgress(part?: Part): void {
    if (!this.video || this.clearing) { return; }
    const uid = this.uid;
    const season = this.seasonId;
    const version = this.version;
    const epId = part?.epId;
    if (part && !epId) { return; }
    const index = part ? this.video.parts.findIndex((v: Part) => v.epId === epId) : -1;
    if (part ? !this.marks[index] : !this.marks.some((v: number) => v !== 0)) {
      Toast.showIn(this.getUIContext(), '暂无可清除的观看进度');
      return;
    }
    const scope = '《' + this.video.title + '》' + (part ? ' ' + part.part : '全部剧集（含当前分组以外的集数）');
    const valid = (): boolean => this.version === version && this.uid === uid && this.seasonId === season;
    huiConfirmDialog(this.getUIContext(), this.ui, part ? '清除本集观看进度？' : '清除本剧全部观看进度？',
      scope + '。仅清除本机进度和对应最近记录，不影响云端历史和追番状态。此操作无法撤销。',
      '取消', '清除', async () => {
        if (!valid() || this.clearing) { return; }
        this.clearing = true;
        try {
          await this.recent.clearEpisodes(uid, season, epId);
          if (valid()) { Toast.showIn(this.getUIContext(), '已清除观看进度'); }
        } catch (_) {
          if (valid()) { Toast.showIn(this.getUIContext(), '清除失败，请重试'); }
        } finally {
          this.clearing = false;
          if (valid()) { this.readHistory(false); }
        }
      });
  }

  @State detailOverlay: string = '';
  private panelStart: number = 0;

  @Prop seasonId: number = 0;
  @Prop @Watch('accountChanged') uid: string;
  navigation: ScrollPage = new ScrollPage();
  login: () => void = () => {};
  play: (video: VideoInfo, cid: number) => void = () => {};
  @Prop @Watch('filtersChanged') kind: number = 0;
  @Prop @Watch('filtersChanged') order: number = 0;
  @State video?: VideoInfo = undefined;
  @State season?: Season = undefined;
  @State busy: boolean = false;
  @State error: string = '';
  @State notice: string = '';
  private version: number = 0;

  aboutToAppear(): void {
    this.navigation.refresh = () => {
      if (this.seasonId) { this.changed(); }
      else if (this.listing.busy && !this.listing.items.length) { this.navigation.scroller.scrollEdge(Edge.Top); }
      else { this.updates.check(true); this.reset(); }
    };
    this.changed();
  }
  aboutToDisappear(): void { this.entrance.stop(); this.version++; this.positions.cancel(); this.indexes.clear(); }

  accountChanged(): void {
    this.indexes.clear();
    this.changed();
  }

  changed(): void {
    this.version++;
    this.detailOverlay = '';
    this.resumeIndex = -1;
    this.marks = [];
    this.anchor = 0;
    this.busy = false;
    this.error = '';
    this.notice = '';
    this.season = undefined;
    this.video = undefined;
    if (this.seasonId) { this.loadDetail(); }
    else { this.reset(); }
  }

  private indexKey(): number {
    return this.kind * ORDERS.length + (isFollowList(this.kind) ? 0 : this.order);
  }

  filtersChanged(): void {
    if (this.seasonId) { return; }
    const cached = this.indexes.get(this.indexKey());
    if (cached === this.listing) { return; }
    this.positions.save(this.navigation.scroller, this.listing.pagination);
    if (!cached) { this.reset(); return; }
    this.listing = cached;
    this.positions.restore(this.getUIContext(), this.navigation.scroller, cached.pagination, this.topInset);
  }

  private reset(): void {
    this.positions.cancel();
    this.listing = new SeriesIndex();
    this.indexes.set(this.indexKey(), this.listing);
    this.navigation.scroller.scrollEdge(Edge.Top);
    this.next();
  }

  private next(): void {
    this.listing.next(this.kind, this.order, this.uid);
  }

  private prefetch(): void {
    if (!this.positions.restoring && !this.listing.error && !this.listing.busy && this.listing.more && this.listing.items.length &&
      this.listing.pagination.take(this.listing.items.length + (this.updates.pending.length || this.updates.error ? 1 : 0), this.columns * 2 - 1)) {
      this.next();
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
      this.readHistory();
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

  private resizePosters(width: number): void {
    const ui = this.getUIContext();
    const columns = posterCount(width, huiExtent(ui, $r('app.float.hui_space_dense')), ui.px2vp(ui.fp2px(16)) / 16);
    if (columns === this.columns || width <= 0) { return; }
    const pages = this.listing.pagination;
    this.positions.save(this.navigation.scroller, pages);
    this.columns = columns;
    if (this.listing.items.length) {
      this.positions.restore(ui, this.navigation.scroller, pages, this.topInset);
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
                      .onClick(() => { this.choose(p.season_id, '', ''); })
                  }, (p: Poster) => p.season_id + ':' + p.new_ep?.id)
                }
              }.width('100%').align(Alignment.Start).scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off)
                .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
            }
            if (this.updates.error) {
              RetryAction({ message: this.updates.error, label: '重新检查更新', run: () => this.updates.check(true) })
            }
          }.width('100%')
        }.columnStart(0).columnEnd(this.columns - 1)
      }
      if (isFollowList(this.kind) && !this.uid) {
        GridItem() {
          HuiButton({ theme: this.ui, label: '登录查看' + CATEGORIES[this.kind],
            immersive: this.ui.immersive, onTap: this.login }).margin($r('app.float.hui_space_section'))
        }.columnStart(0).columnEnd(this.columns - 1)
      } else {
        ForEach(this.listing.items, (p: Poster) => {
          GridItem() {
            Column({ space: $r('app.float.hui_space_xs') }) {
              Stack({ alignContent: Alignment.TopEnd }) {
                Image(p.cover.replace('http:', 'https:') + '@320w_426h_1c.webp')
                  .id(tileId(this.getUniqueId() + ':' + p.season_id)).width('100%').aspectRatio(0.75).borderRadius($r('app.float.hui_radius_media')).backgroundColor($r('app.color.subtle'))
                if (p.badge) {
                  HuiMediaBadge({ label: p.badge, fill: this.ui.fill })
                }
              }
              Text(p.title).lineHeight($r('app.float.hui_line_height_dense')).fontSize($r('app.float.hui_font_size_section')).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                .padding(wallpaperPadding(this.wallpaperVisible))
              Text(p.index_show || p.new_ep?.index_show || p.order || '').fontSize($r('app.float.hui_font_size_label')).fontColor($r('app.color.secondary')).maxLines(1)
                .padding(wallpaperPadding(this.wallpaperVisible, true))
            }.alignItems(HorizontalAlign.Start).backgroundColor(readingSurface(this.wallpaperVisible)).borderRadius($r('app.float.hui_radius_media'))
              .onClick(() => {
                this.choose(p.season_id, this.getUniqueId() + ':' + p.season_id, p.cover.replace('http:', 'https:') + '@320w_426h_1c.webp');
              })
          }
        }, (p: Poster) => String(p.season_id))
      }
    }.opacity(this.entrance.opacity)
      .translate({ y: this.entrance.offset })
      .onVisibleAreaChange([0], (visible: boolean) => this.entrance.visibility(visible))
      .onScrollStart(() => this.entrance.stop())
      .onTouch((event: TouchEvent) => { if (event.type === TouchType.Down) { this.entrance.stop(); } })
      .columnsTemplate('1fr '.repeat(this.columns).trim()).columnsGap($r('app.float.hui_space_dense'))
      .onSizeChange((_old: SizeOptions, size: SizeOptions) => this.resizePosters(Number(size.width)))
      .rowsGap($r('app.float.hui_space_l')).layoutWeight(1)
      .width('100%').scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
      .contentStartOffset(this.topInset)
      .contentEndOffset(this.clearance)
      .onWillScroll((_delta: number, _state: ScrollState, source: ScrollSource) => {
        this.manualScroll = huiIsUserScroll(source);
      })
      .onDidScroll((delta: number, state: ScrollState) => {
        if (!this.manualScroll || this.positions.restoring) { return; }
        if (state === ScrollState.Scroll) { this.listing.pagination.drag(delta); this.prefetch(); }
        if (state !== ScrollState.Idle) { huiReportScroll(this.navigation.scroller, delta, this.scroll); }
      })
      .onReachStart(() => this.scroll(0, 0))
      .onScrollIndex((first: number, last: number) => {
        this.listing.pagination.range(first, last);
        this.prefetch();
      })
      .onScrollStop(() => {
        this.listing.pagination.stop();
        huiReportScroll(this.navigation.scroller, 0, this.scroll);
      })
      .onReachEnd(() => this.prefetch())
    if (!this.listing.busy && !this.listing.error && !this.listing.items.length && (!isFollowList(this.kind) || this.uid)) {
      HuiEmptyState({ message: '暂无内容' }).margin($r('app.float.hui_space_l'))
    }
  }

  @Builder
  details(s: Season, v: VideoInfo) {
    List({ scroller: this.navigation.scroller, space: huiExtent(this.getUIContext(), $r('app.float.hui_space_dense')) }) {
      ListItem() {
        Column({ space: $r('app.float.hui_space_m') }) {
          Row({ space: $r('app.float.hui_space_m') }) {
            Image(v.pic).id(this.posterId).onAreaChange(() => this.posterReady()).width($r('app.float.series_cover_width')).height($r('app.float.series_cover_height')).borderRadius($r('app.float.hui_radius_media')).backgroundColor($r('app.color.subtle'))
            Column({ space: $r('app.float.hui_space_s') }) {
              Text(v.title).fontSize($r('app.float.hui_font_size_dialog')).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
              Text((s.styles ?? []).join(' · ')).fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary')).maxLines(2)
              Text(count(v.views) + ' 播放').fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary'))
              Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
                FollowButton({ video: v, updates: this.updates, uid: this.uid, login: this.login,
                  invalidate: this.invalidate, failed: (message: string) => { this.notice = message; } })
                  .margin({ right: $r('app.float.hui_space_s') })
                if (v.description.trim()) {
                  HuiButton({ theme: this.ui, label: '详情', compact: true, variant: AppButtonVariant.SECONDARY,
                    immersive: this.ui.immersive, onTap: () => { if (!this.detailOverlay) { this.detailOverlay = '详情'; } } })
                }
              }.width('100%')
            }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          }.width('100%').padding(this.wallpaperVisible ? $r('app.float.hui_space_m') : 0)
            .backgroundColor(readingSurface(this.wallpaperVisible)).borderRadius($r('app.float.hui_radius_media'))
          if (this.notice) {
            RetryAction({ message: this.notice, label: '刷新详情', run: () => this.changed() })
          }
          if (this.recent.setting(this.uid, 'resume', true) && this.resumeIndex >= 0 && v.parts[this.resumeIndex]) {
            Row({ space: $r('app.float.hui_space_compact') }) {
              SymbolGlyph($r('sys.symbol.play_fill')).fontSize($r('app.float.hui_icon_16')).fontColor([this.ui.accent])
              Text('继续播放  ·  ' + timeLabel(this.marks[this.resumeIndex]) + '  ' + v.parts[this.resumeIndex].part)
                .fontSize($r('app.float.hui_font_size_section')).fontColor(this.ui.accent).height($r('app.float.hui_control_compact')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
            }.height($r('app.float.hui_control_small')).width('100%').accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
              .padding(wallpaperPadding(this.wallpaperVisible)).backgroundColor(readingSurface(this.wallpaperVisible))
              .borderRadius($r('app.float.hui_radius_media')).onClick(() => this.play(v, v.parts[this.resumeIndex].cid))
          }
          if (v.parts.length) {
            EpisodePreview({ video: v, marks: this.marks, anchor: $anchor, clear: (part: Part) => this.clearProgress(part),
              select: (cid: number) => { if (!this.clearing && !this.detailOverlay) { this.play(v, cid); } },
              open: (index: number) => { if (!this.detailOverlay) { this.panelStart = index; this.detailOverlay = '选集'; } } })
          } else {
            Text('暂无可播放剧集').fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
              .padding(this.wallpaperVisible ? $r('app.float.hui_space_s') : 0)
              .backgroundColor(readingSurface(this.wallpaperVisible)).borderRadius($r('app.float.hui_radius_media'))
          }
        }.alignItems(HorizontalAlign.Start).padding({ top: $r('app.float.hui_space_s'), bottom: $r('app.float.hui_space_xs') })
      }
    }.scrollBar(BarState.Off).height('100%').width('100%')
      .contentStartOffset(this.topInset)
      .onWillScroll((_delta: number, _state: ScrollState, source: ScrollSource) => {
        this.manualScroll = huiIsUserScroll(source);
      })
      .onDidScroll((delta: number, state: ScrollState) => {
        if (!this.manualScroll || this.positions.restoring) { return; }
        if (state !== ScrollState.Idle) { huiReportScroll(this.navigation.scroller, delta, this.scroll); }
      })
      .onScrollStop(() => huiReportScroll(this.navigation.scroller, 0, this.scroll))
      .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
      .contentEndOffset(this.clearance)
  }

  build() {
    Column() {
      if (this.seasonId && !this.video) { Row().height(this.topInset) }
      if (!this.seasonId) {
        this.indexGrid()
      }
      if (this.seasonId && this.season && this.video) {
        Stack() {
          this.details(this.season, this.video)
          HuiTextDialog({ theme: this.ui, visible: this.detailOverlay === '详情', title: '剧情简介',
            subtitle: this.video.title, text: this.video.description, onDismiss: () => { if (this.detailOverlay === '详情') { this.detailOverlay = ''; } } })
          HuiSheet({ theme: this.ui, visible: this.detailOverlay === '选集', inset: this.topInset, initialSize: SheetSize.LARGE, locked: this.clearing,
            showClose: false, onDismiss: () => { if (this.detailOverlay === '选集') { this.detailOverlay = ''; } } }) {
            if (this.video && this.video.parts.length) {
              EpisodePanel({ video: this.video, marks: this.marks, initial: this.panelStart,
                clear: (part?: Part) => this.clearProgress(part),
                recent: this.recent, uid: this.uid, close: () => { this.detailOverlay = ''; },
                select: (cid: number) => {
                  if (this.clearing || this.detailOverlay !== '选集') { return; }
                  this.detailOverlay = '';
                  if (this.video) { this.play(this.video, cid); }
                } })
            }
          }
        }.width('100%').layoutWeight(1)
      }
      if (this.seasonId ? this.busy : this.listing.busy) { LoadingProgress().width($r('app.float.hui_size_32')).height($r('app.float.hui_size_32')).color(this.ui.accent) }
      if (this.seasonId ? this.error : this.listing.error) {
        RetryAction({ message: this.seasonId ? this.error : this.listing.error, run: () => { if (this.seasonId) { this.loadDetail(); } else { this.next(); } } })
          .margin({ bottom: this.clearance })
      }
    }.width('100%').height('100%').padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') })
  }
}
