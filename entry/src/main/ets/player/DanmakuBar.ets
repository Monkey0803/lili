import { IconAction } from '../ui/Appearance';

@Component
export struct DanmakuBar {
  @Link showDanmaku: boolean;
  @Prop fullscreen: boolean;
  @Link panel: string;
  compose: () => void = () => {};

  build() {
    Row({ space: $r('app.float.hui_space_compact') }) {
      IconAction({ label: this.showDanmaku ? '关闭弹幕' : '开启弹幕', overVideo: this.fullscreen,
        selected: this.showDanmaku, glass: false, compact: true,
        symbol: this.showDanmaku ? $r('sys.symbol.barrage_on') : $r('sys.symbol.barrage_off'),
        run: () => { this.showDanmaku = !this.showDanmaku; } })
      Text('发个弹幕吧…').fontSize($r('app.float.hui_font_size_caption')).height($r('app.float.hui_size_32')).padding({ left: $r('app.float.hui_space_m'), right: $r('app.float.hui_space_m') })
        .fontColor(this.fullscreen ? Color.White : $r('app.color.secondary'))
        .backgroundColor(this.fullscreen ? $r('app.color.hui_overlay_input') : $r('app.color.subtle')).borderRadius($r('app.float.hui_radius_card'))
        .layoutWeight(1).maxLines(1).accessibilityRole(AccessibilityRoleType.BUTTON).onClick(() => this.compose())
      IconAction({ label: '弹幕设置', symbol: $r('sys.symbol.barrage_setting'), glass: false, compact: true,
        overVideo: this.fullscreen, run: () => { this.panel = '弹幕设置'; } })
    }.height($r('app.float.hui_control_small')).padding({ left: $r('app.float.hui_space_dense'), right: $r('app.float.hui_space_dense') })
  }
}
