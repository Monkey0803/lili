import { HuiTheme } from 'harmony_ui';
import { IconAction, RetryAction } from '../ui/Appearance';
import { Captions } from './Captions';

@Component
export struct WatchActions {
  @Consume ui: HuiTheme;
  @Prop season: boolean;
  @Prop queued: boolean;
  @Prop queueBusy: boolean;
  @Prop collectionSize: number;
  @Prop collectionTitle: string;
  @Prop chapterCount: number;
  @Prop chapterError: boolean;
  @ObjectLink captions: Captions;
  @Link panel: string;
  queueVisible: (shown: boolean) => void = () => {};
  enqueue: () => void = () => {};
  share: (copy: boolean) => void = () => {};

  @Builder
  links() {
    Row({ space: $r('app.float.hui_space_l') }) {
      if (!this.season) {
        IconAction({ label: this.queued ? '已加入稍后再看' : '稍后再看',
          symbol: this.queued ? $r('sys.symbol.checkmark') : $r('sys.symbol.clock'),
          disabled: this.queued, selected: this.queued, busy: this.queueBusy, busyLabel: '正在加入稍后再看',
          run: () => this.enqueue() })
          .onVisibleAreaChange([0.5], (shown: boolean) => this.queueVisible(shown))
      }
      Blank()
      IconAction({ label: '分享', symbol: $r('sys.symbol.share'), run: () => this.share(false) })
      IconAction({ label: '复制链接', symbol: $r('sys.symbol.link'), run: () => this.share(true) })
    }.width('100%')
    if (this.collectionSize || this.chapterCount || this.chapterError) {
      Row({ space: $r('app.float.hui_space_s') }) {
        if (this.collectionSize) {
          Text('合集 · ' + this.collectionTitle + '  (' + this.collectionSize + ')')
            .layoutWeight(1).fontColor(this.ui.accent).height($r('app.float.hui_control_compact')).fontSize($r('app.float.hui_font_size_section')).padding({ left: $r('app.float.hui_space_dense'), right: $r('app.float.hui_space_dense') })
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).backgroundColor(this.ui.tint).borderRadius($r('app.float.hui_radius_media'))
            .onClick(() => { this.panel = '视频合集'; })
        }
        if (this.chapterCount || this.chapterError) {
          if (this.chapterError && this.captions.discovering) {
            LoadingProgress().width($r('app.float.hui_size_24')).height($r('app.float.hui_size_24')).color(this.ui.accent)
          } else if (this.chapterError) {
            RetryAction({ message: '章节加载失败', label: '重试章节', run: () => this.captions.discover(true) })
              .layoutWeight(1)
          } else {
            Text('视频章节 · ' + this.chapterCount)
              .fontColor($r('app.color.secondary')).height($r('app.float.hui_control_compact')).fontSize($r('app.float.hui_font_size_section')).padding({ left: $r('app.float.hui_space_m'), right: $r('app.float.hui_space_m') })
              .backgroundColor($r('app.color.subtle')).borderRadius($r('app.float.hui_radius_media')).onClick(() => { this.panel = '视频章节'; })
          }
        }
      }.width('100%')
    }
  }

  build() {
    Column({ space: $r('app.float.hui_space_dense') }) { this.links() }.width('100%')
  }
}
