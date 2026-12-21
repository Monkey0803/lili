import { PagedList } from '../ui/PagedList';
import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { HuiTheme, HuiChoiceChip } from 'harmony_ui';
import { CountAction, IconAction, RetryAction } from '../ui/Appearance';
import { count } from '../data/Bili';
import { CommentFeed, Community } from './Community';
import { CommentItem, Fragment } from './Api';

@Component
struct ReplyRow {
  @Consume ui: HuiTheme;
  @ObjectLink model: Community;
  @ObjectLink feed: CommentFeed;
  @ObjectLink item: CommentItem;
  root: string = '';
  build() {
    Column({ space: $r('app.float.hui_space_s') }) {
      Row({ space: $r('app.float.hui_space_s') }) {
        Image(this.item.avatar).width($r('app.float.hui_size_26')).height($r('app.float.hui_size_26')).borderRadius($r('app.float.hui_radius_round_13')).backgroundColor($r('app.color.subtle'))
        Text(this.item.author).fontSize($r('app.float.hui_font_size_caption')).fontWeight(FontWeight.Medium).fontColor($r('app.color.secondary'))
          .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.item.date).fontSize($r('app.float.hui_font_size_metadata')).fontColor($r('app.color.secondary'))
      }.width('100%')
      if (this.item.text) {
        Text() {
          ForEach(this.item.spans, (part: Fragment) => {
            if (part.url) {
              ImageSpan(part.url).width($r('app.float.hui_size_22')).height($r('app.float.hui_size_22')).verticalAlign(ImageSpanAlignment.CENTER)
            } else {
              Span(part.text)
            }
          })
        }.fontSize($r('app.float.hui_font_size_compact')).fontColor($r('app.color.ink')).lineHeight($r('app.float.hui_line_height_body')).width('100%')
      }
      if (this.item.pictures.length) {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.item.pictures, (url: string, index: number) => {
            Image(url).width(this.item.pictures.length === 1 ? '56%' : '31%').aspectRatio(1)
              .borderRadius($r('app.float.hui_radius_thumbnail')).backgroundColor($r('app.color.subtle')).margin({ right: $r('app.float.hui_space_xs'), bottom: $r('app.float.hui_space_xs') })
              .onClick(() => this.model.previewPictures(this.item, index))
          })
        }.width('100%')
      }
      if (!this.root && this.item.preview.length && this.feed.root !== this.item.id) {
        Column({ space: $r('app.float.hui_space_xs') }) {
          ForEach(this.item.preview, (line: string) => {
            Text(line).fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.ink')).width('100%').maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          })
        }.width('100%').padding($r('app.float.hui_space_dense')).backgroundColor($r('app.color.start')).borderRadius($r('app.float.hui_radius_thumbnail'))
          .onClick(() => this.model.expand(this.item.id))
      }
      Row({ space: $r('app.float.hui_space_l') }) {
        if (!this.root && this.item.children) {
          Row({ space: $r('app.float.hui_space_xs') }) {
            Text(this.feed.root === this.item.id ? '收起回复' : '查看 ' + count(this.item.children) + ' 条回复')
              .fontColor(this.ui.accent).fontSize($r('app.float.hui_font_size_caption'))
            SymbolGlyph(this.feed.root === this.item.id ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
              .fontSize($r('app.float.hui_font_size_section')).fontColor([this.ui.accent])
          }.height($r('app.float.hui_control_small')).accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
            .onClick(() => {
              if (this.feed.root === this.item.id) { this.feed.closeThread(); }
              else { this.model.expand(this.item.id); }
            })
        }
        Blank()
        CountAction({ label: this.item.liked ? '取消点赞' : '点赞', count: count(this.item.likes),
          symbol: this.item.liked ? $r('sys.symbol.hand_thumbsup_fill') : $r('sys.symbol.hand_thumbsup'),
          active: this.item.liked, run: () => this.model.vote(this.item) })
        IconAction({ glass: false, label: '回复', symbol: $r('sys.symbol.arrowshape_turn_up_left'),
          run: () => this.model.compose(this.item, this.root || this.item.id) })
      }.width('100%')
    }.width('100%').padding({ top: $r('app.float.hui_space_dense'), bottom: $r('app.float.hui_space_xs') })
  }
}

@Component
struct CommentList {
  @Consume ui: HuiTheme;
  @ObjectLink model: Community;
  @ObjectLink feed: CommentFeed;

  private prefetch(): void {
    if (this.model.newest === this.feed.newest && this.model.showComments && !this.feed.loading && !this.model.writing && !this.feed.error && this.feed.next &&
      this.feed.pagination.take(this.feed.items.length)) {
      this.model.load(true);
    }
  }

  build() {
    List() {
      ForEach(this.feed.items, (item: CommentItem) => {
        ListItem() {
          Column() {
            ReplyRow({ model: this.model, feed: this.feed, item: item })
            if (this.feed.root === item.id) {
              Column() {
                ForEach(this.feed.children, (child: CommentItem) => {
                  ReplyRow({ model: this.model, feed: this.feed, item: child, root: item.id })
                    .onVisibleAreaChange([0], (visible: boolean) => {
                      if (visible && this.model.newest === this.feed.newest) { this.model.prefetchReplies(item.id, child.id); }
                    })
                }, (child: CommentItem) => child.id + ':' + child.likes + ':' + child.liked)
                if (this.feed.childLoading) {
                  LoadingProgress().color(this.ui.accent).height($r('app.float.hui_size_32')).width($r('app.float.hui_size_32'))
                } else if (this.feed.childPage && this.feed.childError) {
                  RetryAction({ message: '回复加载失败', run: () => this.model.expand(item.id) })
                } else if (this.feed.children.length) {
                  IconAction({ glass: false, label: '收起本条回复', symbol: $r('sys.symbol.chevron_up'),
                    run: () => this.feed.closeThread() })
                } else {
                  Text('暂无可见回复').height($r('app.float.hui_control_small')).fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary'))
                }
              }.padding({ left: $r('app.float.hui_space_m'), right: $r('app.float.hui_space_dense') }).backgroundColor($r('app.color.start')).borderRadius($r('app.float.hui_radius_media')).width('100%')
            }
            Divider().color($r('app.color.subtle'))
          }
        }
      }, (item: CommentItem) => item.id + ':' + item.likes + ':' + item.liked + ':' + item.children)
      ListItem() {
        Row() {
          if (this.feed.loading) {
            LoadingProgress().color(this.ui.accent).height($r('app.float.hui_size_32')).width($r('app.float.hui_size_32'))
          } else if (this.feed.error) {
            RetryAction({ message: this.feed.error, label: '重试评论', run: () => this.model.load(this.feed.items.length > 0) })
          } else if (!this.feed.next) {
            Text(this.feed.items.length ? '已显示全部可见评论' : '暂无评论').fontSize($r('app.float.hui_font_size_caption')).height($r('app.float.hui_tap_target_size')).fontColor($r('app.color.secondary'))
          }
        }.justifyContent(FlexAlign.Center).width('100%')
      }
    }.width('100%').height('100%').scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
      .attributeModifier(new PagedList(this.feed.pagination, () => this.prefetch()))
  }
}

@Component
export struct Discussion {
  @Consume ui: HuiTheme;
  @ObjectLink model: Community;

  build() {
    Column() {
      Row({ space: $r('app.float.hui_space_l') }) {
        HuiChoiceChip({ theme: this.ui, label: '热门', compact: true, selected: !this.model.newest, onPick: () => this.model.selectSort(false) })
        HuiChoiceChip({ theme: this.ui, label: '最新', compact: true, selected: this.model.newest, onPick: () => this.model.selectSort(true) })
        Blank()
        IconAction({ label: '刷新', symbol: $r('sys.symbol.arrow_clockwise'), run: () => this.model.load(false) })
      }.width('100%')
      // Keep both native lists mounted so even a partially visible reply stays in place.
      Stack() {
        CommentList({ model: this.model, feed: this.model.hot })
          .visibility(this.model.newest ? Visibility.Hidden : Visibility.Visible)
        CommentList({ model: this.model, feed: this.model.latest })
          .visibility(this.model.newest ? Visibility.Visible : Visibility.Hidden)
      }.width('100%').layoutWeight(1)
      Row({ space: $r('app.float.hui_space_s') }) {
        SymbolGlyph($r('sys.symbol.square_and_pencil')).fontSize($r('app.float.hui_icon_size_small')).fontColor([$r('app.color.secondary')])
        Text('写评论…').fontSize($r('app.float.hui_font_size_section')).fontColor($r('app.color.secondary'))
      }.width('100%').height($r('app.float.hui_control_small')).accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
        .padding({ left: $r('app.float.hui_space_l') }).backgroundColor($r('app.color.subtle')).borderRadius($r('app.float.hui_radius_menu'))
        .margin({ top: $r('app.float.hui_space_s'), bottom: $r('app.float.hui_space_s') }).onClick(() => this.model.compose())
    }.padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') }).width('100%').height('100%')
  }
}
