import { SelectionPulse } from '../motion/Feedback';
import { HuiTheme, HuiButton, AppButtonVariant } from 'harmony_ui';
import { CountAction, RetryAction } from '../ui/Appearance';
import { Community } from '../social/Community';
import { VideoInfo, count } from '../data/Bili';

@Component
export struct WatchInfo {
  @Consume ui: HuiTheme;
  @Prop wide: boolean;
  @Prop detailPane: number;
  @Prop video: VideoInfo;
  @Prop uid: string;
  @Prop part: number;
  @Prop status: string;
  @Prop showDanmaku: boolean;
  @Prop failed: boolean;
  @ObjectLink social: Community;
  @Link panel: string;
  author: (uid: string, name: string) => void = () => {};
  retry: () => void = () => {};
  visibleResult: (type: string, shown: boolean) => void = () => {};
  @BuilderParam links: () => void;

  build() {
    Column({ space: $r('app.float.hui_space_dense') }) {
      if (this.wide || !this.detailPane) {
        Row({ space: $r('app.float.hui_space_dense') }) {
          Image(this.video.avatar).width($r('app.float.hui_choice_compact')).height($r('app.float.hui_choice_compact')).borderRadius($r('app.float.hui_radius_round_18'))
            .onClick(() => this.author(String(this.video.creator), this.video.author))
          Text(this.video.author).constraintSize({ minHeight: $r('app.float.hui_tap_target_size') }).onClick(() => this.author(String(this.video.creator), this.video.author)).fontSize($r('app.float.hui_font_size_compact')).fontColor(this.ui.accent).fontWeight(FontWeight.Medium)
            .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.uid !== String(this.video.creator)) {
            SelectionPulse({ selected: this.social.followed }) {
              HuiButton({ theme: this.ui, label: this.social.followed ? '已关注' : '关注',
                compact: true, variant: this.social.followed ? AppButtonVariant.SECONDARY : AppButtonVariant.PRIMARY,
                disabled: this.social.writing, immersive: this.ui.immersive, onTap: () => this.social.follow() })
                .onVisibleAreaChange([0.5], (shown: boolean) => this.visibleResult('follow', shown))
            }
          }
        }
        Row({ space: $r('app.float.hui_space_dense') }) {
          Text(this.video.title).layoutWeight(1).fontSize($r('app.float.hui_font_size_title')).fontWeight(FontWeight.Bold).lineHeight($r('app.float.hui_line_height_title'))
            .fontColor($r('app.color.ink')).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          DescriptionIcon()
        }.width('100%').accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
          .onClick(() => { this.panel = '简介'; })
        Text(count(this.video.views) + ' 播放    ' + count(this.video.comments) + ' 弹幕')
          .fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary'))
        Row({ space: $r('app.float.hui_space_s') }) {
          CountAction({ label: this.social.liked ? '取消点赞' : '点赞', count: count(this.social.likes),
            symbol: this.social.liked ? $r('sys.symbol.hand_thumbsup_fill') : $r('sys.symbol.hand_thumbsup'),
            active: this.social.liked, run: () => this.social.toggleLike() }).layoutWeight(1)
          CountAction({ label: this.social.donated ? '已投币' : '投币', count: count(this.social.coins),
            symbol: $r('sys.symbol.coins'), marked: this.social.donated > 0, active: this.social.donated > 0,
            run: () => this.social.openCoin() }).layoutWeight(1)
          CountAction({ label: this.social.favorite ? '管理收藏' : '收藏', count: count(this.social.favorites),
            symbol: this.social.favorite ? $r('sys.symbol.star_fill') : $r('sys.symbol.star'),
            active: this.social.favorite, run: () => this.social.openFolders() }).layoutWeight(1)
        }.width('100%').enabled(!this.social.writing)
          .onVisibleAreaChange([0.5], (shown: boolean) => this.visibleResult('counts', shown))
      }
      if (!this.wide) { this.links() }
      if ((this.wide || !this.detailPane) && this.uid && !this.social.ready && !this.social.checking) {
        RetryAction({ message: '互动状态加载失败', run: () => this.social.check() })
      }
      if ((this.wide || !this.detailPane) && this.status && this.showDanmaku) {
        if (this.failed) {
          RetryAction({ message: this.status, label: '重试弹幕', run: () => { this.retry(); } })
        } else {
          Text(this.status).fontSize($r('app.float.hui_font_size_label')).fontColor($r('app.color.secondary'))
        }
      }
      if (!this.wide && this.video.parts.length > 1) {
        Row() {
          Text('P' + (this.part + 1) + '  ' + this.video.parts[this.part].part).layoutWeight(1)
            .fontSize($r('app.float.hui_font_size_section')).fontColor(this.ui.accent).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text('共 ' + this.video.parts.length + ' 集').fontColor($r('app.color.secondary')).fontSize($r('app.float.hui_font_size_caption'))
        }.width('100%').backgroundColor(this.ui.tint).borderRadius($r('app.float.hui_radius_media')).padding($r('app.float.hui_space_m'))
          .onClick(() => { this.panel = '选集'; })
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding({ top: $r('app.float.hui_space_m') })
  }
}


@Builder
export function DescriptionIcon() {
  SymbolGlyph($r('sys.symbol.chevron_right')).fontSize($r('app.float.hui_font_size_body'))
    .fontColor([$r('app.color.secondary')]).accessibilityText('查看完整简介')
}
