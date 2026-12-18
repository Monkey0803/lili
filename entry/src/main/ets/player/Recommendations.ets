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

  aboutToAppear(): void { this.data.load(this.bvid); }

  build() {
    Column() {
      if (this.data.busy) {
        LoadingProgress().width(32).height(32).color(this.ui.accent).margin(22)
      } else if (this.data.error) {
        RetryAction({ message: this.data.error, label: '重新加载推荐', run: () => this.data.load(this.bvid) })
      } else if (this.data.loaded && !this.data.rows.length) {
        Text('暂无相关推荐').height(64).fontColor($r('app.color.secondary'))
      } else {
        List({ space: 14 }) {
          ForEach(this.data.rows, (v: VideoInfo) => {
            ListItem() {
              Row({ space: 12 }) {
                Stack({ alignContent: Alignment.BottomEnd }) {
                  Image(v.pic + '@320w_180h_1c.webp').width('100%').height('100%').objectFit(ImageFit.Cover)
                  Text(v.duration).fontColor(Color.White).fontSize(11).backgroundColor('#AA11131C')
                    .padding(3).margin(5).borderRadius(5)
                }.width('39%').aspectRatio(16 / 9).borderRadius(9).clip(true).backgroundColor($r('app.color.subtle'))
                Column({ space: 7 }) {
                  Text(v.title).fontSize(15).fontColor($r('app.color.ink')).fontWeight(FontWeight.Medium)
                    .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(v.author + ' · ' + count(v.views) + ' 播放').fontSize(12).fontColor($r('app.color.secondary'))
                    .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              }.width('100%').onClick(() => this.open(v.bvid))
            }
          }, (v: VideoInfo) => v.bvid)
        }.width('100%').layoutWeight(1)
      }
    }.width('100%').height('100%').padding(14)
  }
}
