import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { huiExtent } from '@yostar/harmony-ui';
import { RetryAction } from '../ui/Appearance';
import { HuiTheme } from '@yostar/harmony-ui';
import { count, VideoInfo } from '../data/Bili';
import { Suggestions } from './VideoDetails';

@Component
export struct Recommendations {
  @Consume ui: HuiTheme;
  @ObjectLink data: Suggestions;
  @Prop bvid: string;
  open: (id: string) => void = () => {};

  @BuilderParam intro: () => void;

  build() {
    List({ space: huiExtent(this.getUIContext(), $r('app.float.hui_space_m')) }) {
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
        ListItem() { Text('暂无相关推荐').height($r('app.float.hui_size_64')).fontColor($r('app.color.secondary')) }
      } else {
        ForEach(this.data.rows, (v: VideoInfo) => {
          ListItem() {
            Row({ space: $r('app.float.hui_space_m') }) {
              Stack({ alignContent: Alignment.BottomEnd }) {
                Image(v.pic + '@320w_180h_1c.webp').width('100%').height('100%').objectFit(ImageFit.Cover)
                Text(v.duration).fontColor(Color.White).fontSize($r('app.float.hui_font_size_metadata')).backgroundColor($r('app.color.hui_overlay_duration'))
                  .padding($r('app.float.hui_space_xs')).margin($r('app.float.hui_space_xs')).borderRadius($r('app.float.hui_radius_badge'))
              }.width('39%').constraintSize({ maxWidth: 190 }).aspectRatio(16 / 9).borderRadius($r('app.float.hui_radius_thumbnail')).clip(true).backgroundColor($r('app.color.subtle'))
              Column({ space: $r('app.float.hui_space_s') }) {
                Text(v.title).fontSize($r('app.float.hui_font_size_compact')).fontColor($r('app.color.ink')).fontWeight(FontWeight.Medium)
                  .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(v.author + ' · ' + count(v.views) + ' 播放').fontSize($r('app.float.hui_font_size_label')).fontColor($r('app.color.secondary'))
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
            }.width('100%').onClick(() => this.open(v.bvid))
          }
        }, (v: VideoInfo) => v.bvid)
      }
    }.width('100%').height('100%').padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') })
      .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
      .contentEndOffset(huiExtent(this.getUIContext(), $r('app.float.hui_space_l')))
  }
}
