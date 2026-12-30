import { readingSurface } from '../ui/Appearance';
import { FirstBatch } from '../motion/FirstBatch';
import { tileId } from '../motion/HomeTransition';
import { VideoTile } from '../ui/VideoTile';
import { huiExtent, huiMediaColumns, huiIsUserScroll } from 'harmony_ui';
import { ListPositions } from '../ui/ListPositions';
import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { Post } from './Activity';
import { TimelineFooter } from './TimelineFooter';
import { TimelineList } from './Timeline';

@Component
export struct CreatorUploads {
  @Consume wallpaperVisible: boolean;
  @State entrance: FirstBatch = new FirstBatch();
  private batchChanged(): void {
    this.entrance.show(this.getUIContext(), this.list.pagination, this.list.entrance);
  }

  @ObjectLink @Watch('batchChanged') list: TimelineList;
  @Prop active: boolean = false;
  @Prop topInset: number = 0;
  @Prop clearance: number = 0;
  scroller: Scroller = new Scroller();
  play: (item: Post, anchor: string) => void = () => {};
  more: () => void = () => {};
  @State columns: number = 2;
  private positions: ListPositions = new ListPositions();
  private manual: boolean = false;

  aboutToDisappear(): void { this.entrance.stop(); this.positions.cancel(); }

  private contentInset(): number {
    return this.topInset + huiExtent(this.getUIContext(), $r('app.float.hui_space_m'));
  }

  private resize(width: number): void {
    const columns = huiMediaColumns(width);
    if (columns === this.columns) { return; }
    // Items keep their order when the column count changes, only their row changes.
    const pages = this.list.pagination;
    this.positions.save(this.scroller, pages, this.contentInset());
    this.columns = columns;
    if (this.list.rows.length) { this.positions.restore(this.getUIContext(), this.scroller, pages); }
  }

  private prefetch(): void {
    if (this.active && !this.positions.restoring && !this.list.loading && !this.list.error && this.list.next &&
      this.list.pagination.take(this.list.rows.length + (this.list.partial ? 1 : 0), this.columns * 2 - 1)) {
      this.more();
    }
  }

  build() {
    Column() {
      Grid(this.scroller) {
        if (this.list.partial) {
          GridItem() {
            Text('投稿接口受限，仅展示搜索中 UID 匹配的视频').fontSize($r('app.float.hui_font_size_label'))
              .fontColor($r('app.color.secondary')).width('100%')
              .backgroundColor(readingSurface(this.wallpaperVisible))
          }.columnStart(0).columnEnd(this.columns - 1)
        }
        ForEach(this.list.rows, (v: Post) => {
          GridItem() {
            VideoTile({ anchorId: tileId(this.getUniqueId() + ':' + v.id), cover: v.cover, title: v.title, duration: v.duration })
              .backgroundColor(readingSurface(this.wallpaperVisible)).borderRadius($r('app.float.hui_radius_media'))
              .onClick(() => this.play(v, this.getUniqueId() + ':' + v.id))
          }
        }, (v: Post) => v.id)
        GridItem() {
          TimelineFooter({ list: this.list, retry: this.more,
            emptyMessage: this.list.partial || this.list.keyword ? '未找到匹配的投稿' : '暂无投稿' })
        }.columnStart(0).columnEnd(this.columns - 1)
      }.width('100%').layoutWeight(1).columnsTemplate('1fr '.repeat(this.columns).trim())
        .rowsGap($r('app.float.hui_space_l')).columnsGap($r('app.float.hui_space_m'))
        .scrollBar(BarState.Off).contentStartOffset(this.contentInset())
        .contentEndOffset(this.clearance)
        .opacity(this.entrance.opacity)
        .translate({ y: this.entrance.offset })
        .onVisibleAreaChange([0], (visible: boolean) => this.entrance.visibility(visible))
        .onScrollStart(() => this.entrance.stop())
        .onTouch((event: TouchEvent) => { if (event.type === TouchType.Down) { this.entrance.stop(); } })
        .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
        .nestedScroll({ scrollForward: NestedScrollMode.PARENT_FIRST, scrollBackward: NestedScrollMode.SELF_FIRST })
        .onWillScroll((_delta: number, _state: ScrollState, source: ScrollSource) => {
          this.manual = huiIsUserScroll(source);
        })
        .onDidScroll((delta: number, state: ScrollState) => {
          if (this.manual && state === ScrollState.Scroll) { this.list.pagination.drag(delta); this.prefetch(); }
        })
        .onScrollIndex((first: number, last: number) => {
          this.list.pagination.range(first, last);
          this.prefetch();
        })
        .onScrollStop(() => this.list.pagination.stop())
        .onSizeChange((_old: SizeOptions, size: SizeOptions) => this.resize(Number(size.width)))
    }.width('100%').height('100%').padding({ left: $r('app.float.hui_space_l'),
      right: $r('app.float.hui_space_l') })
  }
}
