import { VideoTile } from '../ui/VideoTile';
import { huiMediaColumns, huiIsUserScroll, HuiTheme } from 'harmony_ui';
import { ListPositions } from '../ui/ListPositions';
import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { Post } from './Activity';
import { TimelineFooter } from './TimelineFooter';
import { TimelineList } from './Timeline';

@Component
export struct CreatorUploads {
  @Consume ui: HuiTheme;
  @ObjectLink list: TimelineList;
  @Prop active: boolean = false;
  @Prop clearance: number = 0;
  scroller: Scroller = new Scroller();
  play: (item: Post) => void = () => {};
  more: () => void = () => {};
  @State columns: number = 2;
  private positions: ListPositions = new ListPositions();
  private manual: boolean = false;

  aboutToDisappear(): void { this.positions.cancel(); }

  private resize(width: number): void {
    const columns = Math.max(2, huiMediaColumns(width));
    if (columns === this.columns) { return; }
    // Items keep their order when the column count changes, only their row changes.
    const pages = this.list.pagination;
    this.positions.save(this.scroller, pages);
    this.columns = columns;
    if (this.list.rows.length) { this.positions.restore(this.getUIContext(), this.scroller, pages); }
  }

  private prefetch(): void {
    if (this.active && !this.positions.restoring && !this.list.loading && !this.list.error && this.list.next &&
      this.list.pagination.take(this.list.rows.length, this.columns * 2 - 1)) {
      this.more();
    }
  }

  build() {
    Column() {
      if (this.list.partial) {
        Text('投稿接口受限，仅展示搜索中 UID 匹配的视频').fontSize($r('app.float.hui_font_size_label'))
          .fontColor($r('app.color.secondary')).width('100%').padding({ bottom: $r('app.float.hui_space_dense') })
      }
      Grid(this.scroller) {
        ForEach(this.list.rows, (v: Post) => {
          GridItem() {
            VideoTile({ cover: v.cover, title: v.title, duration: v.duration })
              .onClick(() => this.play(v))
          }
        }, (v: Post) => v.id)
        GridItem() {
          TimelineFooter({ list: this.list, retry: this.more,
            emptyMessage: this.list.partial ? '未找到匹配的投稿' : '暂无投稿' })
        }.columnStart(0).columnEnd(this.columns - 1)
      }.width('100%').layoutWeight(1).columnsTemplate('1fr '.repeat(this.columns).trim())
        .rowsGap($r('app.float.hui_space_l')).columnsGap($r('app.float.hui_space_m'))
        .scrollBar(BarState.Off).contentEndOffset(this.clearance)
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
      right: $r('app.float.hui_space_l'), top: $r('app.float.hui_space_m') })
  }
}
