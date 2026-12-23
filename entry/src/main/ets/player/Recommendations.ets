import { tileId } from '../motion/HomeTransition';
import { startup } from '../player/Startup';
import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { HuiEmptyState, HuiMediaBadge, huiExtent } from 'harmony_ui';
import { RetryAction } from '../ui/Appearance';
import { HuiTheme } from 'harmony_ui';
import { count, VideoInfo } from '../data/Bili';
import { Suggestions } from './VideoDetails';

@Component
export struct Recommendations {
  @Prop clearance: number = 0;
  @Consume ui: HuiTheme;
  @ObjectLink data: Suggestions;
  @Prop bvid: string;
  scope: string = '';
  savedOffset: number = 0;
  private list: Scroller = new Scroller();
  open: (video: VideoInfo, anchor: string, offset: number) => void = () => {};

  @BuilderParam intro: () => void;

  build() {
    List({ scroller: this.list, space: huiExtent(this.getUIContext(), $r('app.float.hui_space_m')) }) {
      ListItem() { this.intro() }
      ListItem() {
        Text('相关推荐').fontSize($r('app.float.hui_font_size_body')).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
          .onVisibleAreaChange([0], (visible: boolean) => {
            if (visible && !this.data.error) { this.data.load(this.bvid); }
          })
      }
      if (this.data.busy) {
        ListItem() { LoadingProgress().width($r('app.float.hui_size_32')).height($r('app.float.hui_size_32')).color(this.ui.accent) }
      } else if (this.data.error) {
        ListItem() {
          RetryAction({ message: this.data.error, label: '重新加载推荐', run: () => this.data.load(this.bvid) })
        }
      } else if (this.data.loaded && !this.data.rows.length) {
        ListItem() { HuiEmptyState({ message: '暂无相关推荐', inlineHint: true }).width('100%') }
      } else {
        ForEach(this.data.rows, (v: VideoInfo) => {
          ListItem() {
            Row({ space: $r('app.float.hui_space_m') }) {
              Stack({ alignContent: Alignment.BottomEnd }) {
                Image(v.pic + '@320w_180h_1c.webp').width('100%').height('100%').objectFit(ImageFit.Cover)
                if (v.duration) {
                  HuiMediaBadge({ label: v.duration })
                }
              }.id(tileId(this.scope + ':' + v.bvid)).width('39%').constraintSize({ maxWidth: 190 }).aspectRatio(16 / 9).borderRadius($r('app.float.hui_radius_thumbnail')).clip(true).backgroundColor($r('app.color.subtle'))
              Column({ space: $r('app.float.hui_space_s') }) {
                Text(v.title).fontSize($r('app.float.hui_font_size_compact')).fontColor($r('app.color.ink')).fontWeight(FontWeight.Medium)
                  .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(v.author + ' · ' + count(v.views) + ' 播放').fontSize($r('app.float.hui_font_size_label')).fontColor($r('app.color.secondary'))
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
            }.width('100%').onVisibleAreaChange([0.65], (show: boolean) => startup.show(v.bvid, show))
            .onClick(() => this.open(v, this.scope + ':' + v.bvid, this.list.currentOffset().yOffset))
          }
        }, (v: VideoInfo) => v.bvid)
      }
    }.scrollBar(BarState.Off).width('100%').height('100%').padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') })
      .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
      .contentEndOffset(this.clearance)
      .onAreaChange(() => {
        if (this.savedOffset > 0) {
          this.list.scrollTo({ xOffset: 0, yOffset: this.savedOffset, animation: false });
          this.savedOffset = 0;
        }
      })
  }
}
