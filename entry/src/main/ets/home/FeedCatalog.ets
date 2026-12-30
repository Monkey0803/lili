import { Motion, NativeMotion } from 'harmony_motion';
import { FirstBatch } from '../motion/FirstBatch';
import { tileId } from '../motion/HomeTransition';
import { SearchHitCard } from '../search/SearchResults';
import { startup } from '../player/Startup';
import { huiMediaColumns, huiIsUserScroll } from 'harmony_ui';
import { VideoTile } from '../ui/VideoTile';
import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { HuiButton, HuiTheme } from 'harmony_ui';
import { wallpaperPadding, readingSurface, IconAction, RetryAction } from '../ui/Appearance';
import { Hit } from '../search/Lookup';
import { CHANNELS, Feed, Load } from '../data/Feed';
import { FeedTab, count, RANK_RESTRICTED, VideoInfo } from '../data/Bili';

@Component
export struct FeedCatalog {
  @Consume wallpaperVisible: boolean;
  @Consume ui: HuiTheme;
  @State entrance: FirstBatch = new FirstBatch();
  aboutToDisappear(): void { this.entrance.stop(); }
  private batchChanged(): void {
    this.entrance.show(this.getUIContext(), this.model.pagination, this.model.entrance);
  }

  @ObjectLink @Watch('batchChanged') model: Feed;
  @Prop topInset: number;
  @Prop clearance: number;
  @State columns: number = 2;
  @Link atEnd: boolean;
  home: boolean = false;
  controller: Scroller = new Scroller();
  private manual: boolean = false;
  openHit: (hit: Hit, key: string) => void = () => {};
  play: (video: VideoInfo, index: number, anchor: string) => void = () => {};
  openWeb: (url: string) => void = () => {};
  next: (home: boolean, columns: number) => void = () => {};
  catalogScroll: (home: boolean, delta: number) => void = () => {};
  cancelRestore: () => void = () => {};
  reachedTop: () => void = () => {};
  firstChanged: (first: number) => void = () => {};
  widthChanged: (width: number) => void = () => {};
  prepareCover: (key: string, url: string) => void = () => {};
  releaseCover: (cancel: boolean) => void = () => {};

  @Builder
  card(v: VideoInfo, index: number, ranking: boolean, recommend: boolean) {
    Column({ space: $r('app.float.hui_space_s') }) {
      VideoTile({ anchorId: tileId(this.getUniqueId() + ':' + this.model.source.key(v)), cover: v.pic + '@640w_360h_1c.webp', title: v.title, duration: v.duration,
        showMetadata: true, draggableCover: !recommend, rank: ranking ? index + 1 : 0, highlight: this.ui.fill })
      Row({ space: $r('app.float.hui_space_xs') }) {
        Text(v.author).fontSize($r('app.float.hui_font_size_metadata')).fontColor($r('app.color.secondary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        SymbolGlyph($r('sys.symbol.play_fill')).fontSize($r('app.float.hui_icon_10')).fontColor([$r('app.color.secondary')])
        Text(count(v.views)).fontSize($r('app.float.hui_font_size_metadata')).fontColor($r('app.color.secondary'))
      }.width('100%').padding(wallpaperPadding(this.wallpaperVisible, true))
    }.alignItems(HorizontalAlign.Start)
      .backgroundColor(readingSurface(this.wallpaperVisible)).borderRadius($r('app.float.hui_radius_media'))
      .attributeModifier(Motion.press(0.985))
      .animation(NativeMotion.feedback())
      .onVisibleAreaChange([0.65], (show: boolean) => startup.show(v.bvid, show, 0, 0, recommend))
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down && event.touches.length === 1) {
          startup.press(v);
          this.prepareCover(this.getUniqueId() + ':' + this.model.source.key(v), v.pic + '@640w_360h_1c.webp');
        } else if (event.type === TouchType.Cancel || event.touches.length > 1) {
          this.releaseCover(true);
          startup.cancelPress();
        } else if (event.type === TouchType.Up) { this.releaseCover(false); }
      })
      .gesture(LongPressGesture().onAction(() => {
        if (!recommend) { return; }
        this.releaseCover(true);
        startup.cancelPress();
        this.getUIContext().showAlertDialog({ title: '不感兴趣', message: '本次浏览不再推荐此视频',
          primaryButton: { value: '取消', action: () => {} },
          secondaryButton: { value: '不感兴趣', action: () => {
            if (this.model.source.getData(index) === v) { this.model.dismiss(v.bvid); }
          } } });
      }))
      .onClick(() => this.play(v, index, this.getUniqueId() + ':' + this.model.source.key(v)))
  }

  @Builder
  feedNotice() {
    Row() {
      Text((this.model.cachedRank ? '缓存 · ' : '') + (this.model.fallback ? '推荐暂不可用，正在展示热门视频' :
        (this.model.section === FeedTab.Ranking ? '全站榜' : CHANNELS[this.model.channel].name + '分区榜')))
        .fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary'))
      Blank()
      if (this.model.size > 0) {
        Text('共 ' + this.model.size + ' 条').fontColor($r('app.color.secondary')).fontSize($r('app.float.hui_font_size_label'))
      }
    }.width('100%').height($r('app.float.hui_size_22'))
  }

  @Builder
  content() {
    Refresh({ refreshing: this.model.refreshing }) {
      Grid(this.controller) {
        if (this.home && (this.model.section === FeedTab.Ranking || this.model.section === FeedTab.Channel || this.model.fallback)) {
          GridItem() { this.feedNotice() }.columnStart(0).columnEnd(this.columns - 1)
        }
        if (this.model.filters.kind) {
          ForEach(this.model.hits, (hit: Hit) => {
            GridItem() { SearchHitCard({ hit: hit, openHit: this.openHit }) }
          }, (hit: Hit) => JSON.stringify(hit))
        } else {
          LazyForEach(this.model.source, (v: VideoInfo, index: number) => {
            GridItem() { this.card(v, index, this.model.section === FeedTab.Ranking,
              this.home && (this.model.section === FeedTab.Recommend || this.model.section === FeedTab.Desktop)) }
          }, (v: VideoInfo) => this.model.source.key(v))
        }
      }.columnsTemplate(this.model.filters.kind ? '1fr' : '1fr '.repeat(this.columns).trim()).rowsGap($r('app.float.hui_space_xl')).columnsGap($r('app.float.hui_space_m'))
        .opacity(this.entrance.opacity)
        .translate({ y: this.entrance.offset })
        .onVisibleAreaChange([0], (visible: boolean) => this.entrance.visibility(visible))
        .onScrollStart(() => { this.releaseCover(true); this.entrance.stop(); })
        .width('100%').height('100%').cachedCount(2).scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
        .contentStartOffset(this.topInset)
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) { this.entrance.stop(); }
          if (this.home && event.type === TouchType.Down) { this.cancelRestore(); }
        })
        .contentEndOffset(this.clearance)
        .onWillScroll((_delta: number, _state: ScrollState, source: ScrollSource) => {
          this.manual = huiIsUserScroll(source);
          if (this.manual) {
            startup.cancelPress();
            if (this.home) { this.cancelRestore(); }
          }
        })
        .onDidScroll((delta: number, state: ScrollState) => {
          if (!this.manual) { return; }
          if (Math.abs(delta) > 10) { startup.scroll(); }
          if (state === ScrollState.Scroll) { this.model.pagination.drag(delta); this.next(this.home, this.columns); }
          if (state !== ScrollState.Idle) { this.catalogScroll(this.home, delta); }
        })
        .onReachStart(() => { if (this.home) { this.reachedTop(); } })
        .onScrollIndex((first: number, last: number) => {
          if (this.home) { this.firstChanged(first); }
          if (this.home && last < this.model.size - 1) { this.atEnd = false; }
          this.model.pagination.range(first, last);
          this.next(this.home, this.columns);
        })
        .onScrollStop(() => {
          this.model.pagination.stop();
          this.catalogScroll(this.home, 0);
        })
        .onReachEnd(() => {
          if (this.home) { this.atEnd = this.model.size > 0; }
          this.next(this.home, this.columns);
        })
        .onAreaChange((_old: Area, area: Area) => {
          const columns = huiMediaColumns(Number(area.width));
          this.columns = columns;
          if (this.home) { this.widthChanged(Number(area.width)); }
        })
    }.width('100%').layoutWeight(1).onRefreshing(() => this.model.load(Load.Refresh))
    if (this.model.error) {
      if (this.home && this.model.error === RANK_RESTRICTED && (this.model.section === FeedTab.Ranking ||
        (this.model.section === FeedTab.Channel && CHANNELS[this.model.channel].id === 1008))) {
        HuiButton({ theme: this.ui, label: '打开官方榜单', compact: true, onTap: () => {
          this.openWeb('https://www.bilibili.com/v/popular/rank/' + (this.model.section === FeedTab.Ranking ? 'all' : 'game'));
        } })
      }
      RetryAction({ message: this.model.error, run: () => this.model.retry() })
        .margin({ bottom: this.clearance })
    } else if (this.home && this.atEnd && !this.model.more && this.model.size > 0) {
      IconAction({ label: '回到顶部', symbol: $r('sys.symbol.arrow_up'), run: (): void => { this.controller.scrollEdge(Edge.Top); } })
        .margin({ bottom: this.clearance })
    }
  }

  build() {
    Column() { this.content() }.width('100%').height('100%')
  }
}
