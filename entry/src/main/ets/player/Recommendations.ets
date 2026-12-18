import { count, VideoInfo } from '../data/Bili';
import { Suggestions } from './VideoDetails';

@Component
export struct Recommendations {
  @ObjectLink data: Suggestions;
  @Prop bvid: string;
  open: (id: string) => void = () => {};

  aboutToAppear(): void { this.data.load(this.bvid); }

  build() {
    Column() {
      if (this.data.busy) {
        LoadingProgress().width(32).height(32).color('#E93669').margin(22)
      } else if (this.data.error) {
        Text(this.data.error).height(64).fontColor('#E93669').onClick(() => this.data.load(this.bvid))
      } else if (this.data.loaded && !this.data.rows.length) {
        Text('暂无相关推荐').height(64).fontColor('#697185')
      } else {
        List({ space: 14 }) {
          ForEach(this.data.rows, (v: VideoInfo) => {
            ListItem() {
              Row({ space: 12 }) {
                Stack({ alignContent: Alignment.BottomEnd }) {
                  Image(v.pic + '@320w_180h_1c.webp').width('100%').height('100%').objectFit(ImageFit.Cover)
                  Text(v.duration).fontColor(Color.White).fontSize(11).backgroundColor('#AA11131C')
                    .padding(3).margin(5).borderRadius(5)
                }.width('39%').aspectRatio(16 / 9).borderRadius(9).clip(true).backgroundColor('#EFF1F6')
                Column({ space: 7 }) {
                  Text(v.title).fontSize(15).fontColor('#191D2A').fontWeight(FontWeight.Medium)
                    .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(v.author + ' · ' + count(v.views) + ' 播放').fontSize(12).fontColor('#697185')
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
