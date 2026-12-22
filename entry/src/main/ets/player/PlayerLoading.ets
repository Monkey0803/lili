import { detail, Part, VideoInfo } from '../data/Bili';
import { pgc } from '../data/Transport';
import { Season, toVideo } from '../series/Series';
import { RetryAction } from '../ui/Appearance';
import { VideoTarget } from '../ui/NavigationPage';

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
    Column() {
      Stack() {
        if (this.target.pic) {
          Image(this.target.pic + '@640w_360h_1c.webp').width('100%').height('100%').objectFit(ImageFit.Contain)
        }
        if (!this.failed) {
          LoadingProgress().width($r('app.float.hui_tap_target_size')).height($r('app.float.hui_tap_target_size'))
            .padding($r('app.float.hui_space_s')).backgroundColor($r('app.color.hui_overlay_duration'))
            .borderRadius($r('app.float.hui_radius_round_18')).color(Color.White).accessibilityText('正在加载视频')
        }
      }.width('100%').aspectRatio(16 / 9).constraintSize({ maxHeight: '55%' }).backgroundColor(Color.Black)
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
      }.padding($r('app.float.hui_space_l')).width('100%').alignItems(HorizontalAlign.Start)
    }.width('100%').height('100%')
      .onAppear(() => console.info('Lili pageMs=' + (Date.now() - this.clicked)))
  }
}
