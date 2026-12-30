import { SelectionPulse } from '../motion/Feedback';
import { HuiTheme, HuiButton, AppButtonSize, AppButtonVariant, huiConfirmDialog } from 'harmony_ui';
import { Toast } from 'toast_kit';
import { readingSurface, IconAction, RetryAction } from '../ui/Appearance';
import { TITLE_HEIGHT } from '../ui/NavigationStyle';
import { count } from '../data/Bili';
import { FOLLOWS, FANS, SPECIAL, COMMON, COLLECTIONS, PUBLIC } from './CreatorDirectory';
import { Timeline } from './Timeline';

@Component
struct CreatorFollow {
  @Prop inTitle: boolean = false;
  @Consume ui: HuiTheme;
  @ObjectLink model: Timeline;
  login: () => void = () => {};

  private buttonSize(): AppButtonSize {
    const ui = this.getUIContext();
    return this.inTitle && ui.px2vp(ui.fp2px(16)) > 20 ? AppButtonSize.SMALL : AppButtonSize.NORMAL;
  }

  private changeFollow(): void {
    if (!this.model.user) { this.login(); return; }
    const run = (): void => {
      this.model.toggle().catch(() => Toast.showIn(this.getUIContext(), '操作失败，请重试'));
    };
    if (!this.model.following) { run(); return; }
    huiConfirmDialog(this.getUIContext(), this.ui, '取消关注',
      '确定不再关注' + this.model.name + '？', '保留', '取消关注', run, false);
  }

  build() {
    if (this.model.profile && this.model.user !== this.model.uid) {
      SelectionPulse({ selected: this.model.following }) {
        HuiButton({ theme: this.ui, label: this.model.following ? '已关注' : '关注',
          compact: true, buttonSize: this.buttonSize(), variant: this.model.following ? AppButtonVariant.SECONDARY : AppButtonVariant.PRIMARY,
          disabled: this.model.writing, immersive: this.ui.immersive && (!this.inTitle || this.model.following),
          onTap: () => this.changeFollow() })
      }
    }
  }
}

@Component
export struct CreatorHeader {
  @Consume wallpaperVisible: boolean;
  @ObjectLink model: Timeline;
  login: () => void = () => {};
  refresh: () => void = () => {};
  browse: (section: string) => void = () => {};

  @Builder
  directoryLink(label: string) {
    Text(label).fontColor($r('app.color.ink')).fontSize($r('app.float.hui_font_size_compact'))
      .height($r('app.float.hui_tap_target_size')).constraintSize({ minWidth: $r('app.float.hui_tap_target_size') })
      .textAlign(TextAlign.Center).accessibilityRole(AccessibilityRoleType.BUTTON).onClick(() => this.browse(label))
  }
  @Prop isToolbar: boolean = false;

  @Builder
  identity(small: boolean) {
    Image(this.model.profile?.card.face || '').width(small ? $r('app.float.hui_size_32') : $r('app.float.hui_size_68')).aspectRatio(1)
      .backgroundColor($r('app.color.subtle')).borderRadius($r('app.float.hui_size_34'))
      .border({ width: small ? 1 : 2, color: $r('app.color.surface') })
    Column({ space: $r('app.float.hui_space_xs') }) {
      Text(this.model.name).fontColor($r('app.color.ink')).fontSize(small ? $r('app.float.hui_font_size_title') : $r('app.float.hui_font_size_headline'))
        .minFontSize(small ? $r('app.float.hui_font_size_caption') : undefined)
        .maxFontSize(small ? $r('app.float.hui_font_size_title') : undefined)
        .maxFontScale(small ? 1.25 : undefined).fontWeight(FontWeight.Bold).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      if (!small) {
        Text('UID ' + this.model.uid).fontSize($r('app.float.hui_font_size_label')).fontColor($r('app.color.secondary'))
      }
    }.alignItems(HorizontalAlign.Start).layoutWeight(1)
    CreatorFollow({ model: this.model, login: this.login, inTitle: small })
  }

  @Builder
  statistic(value: number, label: string) {
    Text(count(value)).fontSize($r('app.float.hui_font_size_title')).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
    Text(label).fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary'))
  }

  build() {
    if (this.isToolbar) {
      Row({ space: $r('app.float.hui_space_xs') }) {
        if (this.model.compactHeader) {
          this.identity(true)
        } else {
          Blank()
        }
        IconAction({ compact: true, label: '刷新', symbol: $r('sys.symbol.arrow_clockwise'), run: this.refresh })
      }.height(TITLE_HEIGHT).width('100%')
        .padding({ left: $r('app.float.hui_title_leading'), right: $r('app.float.hui_space_s') })
        .hitTestBehavior(HitTestMode.Transparent)
    } else {
      Column({ space: $r('app.float.hui_space_m') }) {
        Row({ space: $r('app.float.hui_space_m') }) { this.identity(false) }.width('100%')
        if (this.model.profile) {
          Row({ space: $r('app.float.hui_space_compact') }) {
            this.statistic(this.model.profile.follower ?? this.model.profile.card.fans, '粉丝')
            Divider().vertical(true).height($r('app.float.hui_space_m'))
              .margin({ left: $r('app.float.hui_space_s'), right: $r('app.float.hui_space_s') })
            this.statistic(this.model.profile.archive_count ?? 0, '投稿')
          }
          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
            this.directoryLink(FOLLOWS)
            this.directoryLink(FANS)
            this.directoryLink(this.model.user === this.model.uid ? SPECIAL : COMMON)
            this.directoryLink(COLLECTIONS)
            this.directoryLink(PUBLIC)
          }.width('100%')
          if (this.model.profile.card.sign) {
            Text(this.model.profile.card.sign).fontColor($r('app.color.secondary'))
              .fontSize($r('app.float.hui_font_size_caption')).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        } else if (this.model.profileError) {
          RetryAction({ message: '资料加载失败', run: () => this.model.author() })
        }
      }.padding(this.wallpaperVisible ? $r('app.float.hui_space_m') :
        { left: $r('app.float.hui_space_xl'), right: $r('app.float.hui_space_xl'),
        top: $r('app.float.hui_space_dense'), bottom: $r('app.float.hui_space_xl') })
        .alignItems(HorizontalAlign.Start).width('100%').backgroundColor(readingSurface(this.wallpaperVisible))
        .borderRadius(this.wallpaperVisible ? $r('app.float.hui_radius_media') : 0)
    }
  }
}
