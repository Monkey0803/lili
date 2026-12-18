import { HuiTheme } from '@yostar/harmony-ui';
import { CountAction, IconAction } from '../ui/Appearance';
import { count } from '../data/Bili';
import { Community } from './Community';
import { CommentItem, Fragment } from './Api';

@Component
struct ReplyRow {
  @Consume ui: HuiTheme;
  @ObjectLink model: Community;
  @ObjectLink item: CommentItem;
  root: string = '';
  build() {
    Column({ space: 7 }) {
      Row({ space: 8 }) {
        Image(this.item.avatar).width(26).height(26).borderRadius(13).backgroundColor($r('app.color.subtle'))
        Text(this.item.author).fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.secondary'))
          .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.item.date).fontSize(11).fontColor($r('app.color.secondary'))
      }.width('100%')
      if (this.item.text) {
        Text() {
          ForEach(this.item.spans, (part: Fragment) => {
            if (part.url) {
              ImageSpan(part.url).width(22).height(22).verticalAlign(ImageSpanAlignment.CENTER)
            } else {
              Span(part.text)
            }
          })
        }.fontSize(15).fontColor($r('app.color.ink')).lineHeight(23).width('100%')
      }
      if (this.item.pictures.length) {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.item.pictures, (url: string, index: number) => {
            Image(url).width(this.item.pictures.length === 1 ? '56%' : '31%').aspectRatio(1)
              .borderRadius(9).backgroundColor($r('app.color.subtle')).margin({ right: 5, bottom: 5 })
              .onClick(() => this.model.previewPictures(this.item, index))
          })
        }.width('100%')
      }
      if (!this.root && this.item.preview.length && this.model.root !== this.item.id) {
        Column({ space: 4 }) {
          ForEach(this.item.preview, (line: string) => {
            Text(line).fontSize(13).fontColor($r('app.color.ink')).width('100%').maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          })
        }.width('100%').padding(10).backgroundColor($r('app.color.start')).borderRadius(9)
          .onClick(() => this.model.expand(this.item.id))
      }
      Row({ space: 18 }) {
        if (!this.root && this.item.children) {
          Text(this.model.root === this.item.id ? '收起回复' : '查看 ' + count(this.item.children) + ' 条回复')
            .fontColor(this.ui.accent).fontSize(13).height(34).onClick(() => {
              if (this.model.root === this.item.id) { this.model.closeThread(); }
              else { this.model.expand(this.item.id); }
            })
        }
        Blank()
        CountAction({ label: this.item.liked ? '取消点赞' : '点赞', count: count(this.item.likes),
          symbol: this.item.liked ? $r('sys.symbol.hand_thumbsup_fill') : $r('sys.symbol.hand_thumbsup'),
          active: this.item.liked, run: () => this.model.vote(this.item) })
        IconAction({ label: '回复', symbol: $r('sys.symbol.message'),
          run: () => this.model.compose(this.item, this.root || this.item.id) })
      }.width('100%')
    }.width('100%').padding({ top: 10, bottom: 4 })
  }
}

@Component
export struct Discussion {
  @Consume ui: HuiTheme;
  @ObjectLink model: Community;
  private list: Scroller = new Scroller();

  private sort(latest: boolean): void {
    this.list.scrollToIndex(0);
    this.model.load(false, latest);
  }

  build() {
    Column() {
      Row({ space: 16 }) {
        Text('热门').fontColor(this.model.newest ? $r('app.color.secondary') : this.ui.accent).height(36).fontSize(14)
          .onClick(() => this.sort(false))
        Text('最新').fontColor(this.model.newest ? this.ui.accent : $r('app.color.secondary')).height(36).fontSize(14)
          .onClick(() => this.sort(true))
        Blank()
        IconAction({ label: '刷新', symbol: $r('sys.symbol.arrow_clockwise'), run: () => this.model.load(false) })
      }.width('100%')
      List({ scroller: this.list }) {
        ForEach(this.model.items, (item: CommentItem) => {
          ListItem() {
            Column() {
              ReplyRow({ model: this.model, item: item })
              if (this.model.root === item.id) {
                Column() {
                  ForEach(this.model.children, (child: CommentItem) => {
                    ReplyRow({ model: this.model, item: child, root: item.id })
                  }, (child: CommentItem) => child.id + ':' + child.likes + ':' + child.liked)
                  if (this.model.childLoading) {
                    LoadingProgress().color(this.ui.accent).height(32).width(32)
                  } else if (this.model.childPage) {
                    Text(this.model.childError ? '加载失败，点击重试' : '更多回复').height(38)
                      .fontSize(13).fontColor(this.ui.accent).onClick(() => this.model.expand(item.id))
                  } else {
                    Text(this.model.children.length ? '收起回复' : '暂无可见回复').height(34).fontSize(13)
                      .fontColor($r('app.color.secondary')).onClick(() => this.model.closeThread())
                  }
                }.padding({ left: 14, right: 10 }).backgroundColor($r('app.color.start')).borderRadius(12).width('100%')
              }
              Divider().color($r('app.color.subtle'))
            }
          }
        }, (item: CommentItem) => item.id + ':' + item.likes + ':' + item.liked + ':' + item.children)
        ListItem() {
          Row() {
            if (this.model.loading) {
              LoadingProgress().color(this.ui.accent).height(32).width(32)
            } else if (this.model.error) {
              Text(this.model.error + ' · 重试').fontSize(13).fontColor(this.ui.accent).height(46)
                .onClick(() => this.model.load(this.model.items.length > 0))
            } else if (this.model.next) {
              Text('加载更多评论').fontColor(this.ui.accent).fontSize(14).height(46).onClick(() => this.model.load(true))
            } else {
              Text(this.model.items.length ? '已显示全部可见评论' : '暂无评论').fontSize(13).height(46).fontColor($r('app.color.secondary'))
            }
          }.justifyContent(FlexAlign.Center).width('100%')
        }
      }.width('100%').layoutWeight(1).scrollBar(BarState.Off)
      Text('写评论…').fontSize(14).fontColor($r('app.color.secondary')).width('100%').height(40)
        .padding({ left: 16 }).backgroundColor($r('app.color.subtle')).borderRadius(20)
        .margin({ top: 8, bottom: 8 }).onClick(() => this.model.compose())
    }.padding({ left: 16, right: 16 }).width('100%').height('100%')
  }
}
