import { Motion, MotionStyle, Tempo } from 'harmony_motion';
import { detailWidth, PANE_GAP, PLAYER_FOOTER } from '../ui/Responsive';
import { detail, Part, VideoInfo } from '../data/Bili';
import { pgc } from '../data/Transport';
import { Season, toVideo } from '../series/Series';
import { RetryAction } from '../ui/Appearance';
import { VideoTarget } from './VideoRoute';

async function resolveVideo(target: VideoTarget): Promise<VideoInfo> {
  if (!target.seasonId) { return detail(target.bvid); }
  const video = toVideo(await pgc<Season>('view/web/season?season_id=' + target.seasonId));
  if (!video.parts.some((part: Part) => 'ep' + part.epId === target.bvid && part.cid === target.cid)) {
    throw new Error('该剧集已不可用');
  }
  return video;
}

@Component
export struct PlayerLoading {
  @State pane: number = 0;
  @State pageHeight: number = 0;
  @Prop cover: string = '';
  @Prop flying: boolean = false;
  screenId: string = '';
  private viewport: number = 0;
  measured: (width: number) => void = () => {};
  target: VideoTarget = { bvid: '' };
  ready: (video: VideoInfo) => void = () => {};
  clicked: number = 0;
  @State failed: boolean = false;
  private attempt: number = 0;

  aboutToAppear(): void { this.load(); }
  aboutToDisappear(): void { this.attempt++; }

  private async load(): Promise<void> {
    const attempt = ++this.attempt;
    this.failed = false;
    try {
      const video = await resolveVideo(this.target);
      if (attempt === this.attempt) { this.ready(video); }
    } catch (_) {
      if (attempt === this.attempt) { this.failed = true; }
    }
  }

  @Builder
  placeholder(width: string) {
    Row().width(width).height($r('app.float.hui_space_l')).backgroundColor($r('app.color.subtle'))
      .borderRadius($r('app.float.hui_radius_thumbnail'))
  }

  build() {
    Flex({ direction: this.pane ? FlexDirection.Row : FlexDirection.Column }) {
      Stack() {
        if (this.target.pic) {
          Image(this.cover || this.target.pic + '@640w_360h_1c.webp').width('100%').height('100%')
            .objectFit(this.cover ? ImageFit.Cover : ImageFit.Contain).opacity(this.flying ? 0 : 1)
        }
        if (!this.failed && !this.flying) {
          LoadingProgress().width($r('app.float.hui_tap_target_size')).height($r('app.float.hui_tap_target_size'))
            .padding($r('app.float.hui_space_s')).backgroundColor($r('app.color.hui_overlay_duration'))
            .borderRadius($r('app.float.hui_radius_round_18')).color(Color.White).accessibilityText('正在加载视频')
            .transition(Motion.fade(MotionStyle.Quick))
        }
      }.id(this.screenId).width(this.pane ? 'calc(100% - ' + (this.pane + PANE_GAP) + 'vp)' : '100%')
        .aspectRatio(16 / 9).constraintSize({ maxHeight: this.pane ? this.pageHeight - PLAYER_FOOTER : '55%' })
        .backgroundColor(this.flying ? $r('app.color.start') : Color.Black).flexShrink(0)
        .onAreaChange(() => {
          if (this.viewport > 0) { this.measured(this.viewport - (this.pane ? this.pane + PANE_GAP : 0)); }
        })
      Column({ space: $r('app.float.hui_space_m') }) {
        if (this.target.title) {
          Text(this.target.title).fontSize($r('app.float.hui_font_size_section')).fontColor($r('app.color.ink'))
            .fontWeight(FontWeight.Medium).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        } else if (!this.failed) {
          this.placeholder('85%')
        }
        if (this.failed) {
          RetryAction({ message: '视频详情加载失败，点击重试', run: () => this.load() })
        } else {
          this.placeholder('40%')
        }
      }.opacity(this.flying && !this.failed ? 0.55 : 1)
        .animation(Motion.options(Tempo.Feedback))
        .padding($r('app.float.hui_space_l')).width(this.pane ? this.pane : '100%').margin({ left: this.pane ? PANE_GAP : 0 }).alignItems(HorizontalAlign.Start)
    }.width('100%').height('100%')
      .onSizeChange((_old: SizeOptions, size: SizeOptions) => {
        const ui = this.getUIContext();
        this.viewport = Number(size.width);
        this.pageHeight = Number(size.height);
        this.pane = detailWidth(Number(size.width), this.pageHeight, ui.px2vp(ui.fp2px(16)) / 16);
        if (!this.pane) { this.measured(this.viewport); }
      })
      .onAppear(() => console.info('Lili pageMs=' + (Date.now() - this.clicked)))
  }
}
