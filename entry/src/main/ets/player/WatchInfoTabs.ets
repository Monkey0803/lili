import { HuiTheme } from 'harmony_ui';
import { Community } from '../social/Community';
import { count } from '../data/Bili';

@Component
export struct WatchInfoTabs {
  @Consume ui: HuiTheme;
  @ObjectLink social: Community;

  @Builder
  tab(label: string, comments: boolean) {
    Column({ space: $r('app.float.hui_space_xs') }) {
      Text(label).fontSize($r('app.float.hui_font_size_body')).fontWeight(FontWeight.Medium)
        .fontColor(this.social.showComments === comments ? this.ui.accent : $r('app.color.secondary'))
      Row().width($r('app.float.hui_size_24')).height($r('app.float.hui_indicator_height')).borderRadius($r('app.float.hui_radius_indicator'))
        .backgroundColor(this.social.showComments === comments ? this.ui.accent : Color.Transparent)
    }.height($r('app.float.hui_control_small')).justifyContent(FlexAlign.Center).accessibilityRole(AccessibilityRoleType.BUTTON)
      .onClick(() => {
        if (comments) { this.social.enterComments(); }
        else { this.social.showComments = false; }
      })
  }

  build() {
    Row({ space: $r('app.float.hui_space_xxl') }) {
      this.tab('简介', false)
      this.tab('评论  ' + count(this.social.total), true)
    }.width('100%').padding({ left: $r('app.float.hui_space_l') })
  }
}
