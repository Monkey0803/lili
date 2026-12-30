import { Motion, MotionStyle, MotionPolicy, Tempo } from 'harmony_motion';
import { RATES } from './Playback';

@Component
export struct SpeedFeedback {
  @Prop rate: number = 1;
  @Prop wheel: boolean = false;
  @Prop confirming: boolean = false;
  @Prop locked: boolean = false;
  @Prop top: number = 0;
  @Prop heightVp: number = 0;
  unlock: () => void = () => {};

  @Builder
  neighbor(offset: number) {
    Text(RATES[RATES.indexOf(this.rate) + offset] ? RATES[RATES.indexOf(this.rate) + offset] + '×' : '')
      .fontSize($r('app.float.hui_font_size_label')).height($r('app.float.hui_size_18')).fontColor(Color.White).opacity(0.72)
      .transition(Motion.fade(MotionStyle.Quick))
  }

  build() {
    Column() {
      if (this.wheel && !this.confirming) { this.neighbor(1) }
      Row({ space: $r('app.float.hui_space_s') }) {
        Text(this.rate + '×').fontColor(Color.White).fontWeight(FontWeight.Medium)
          .fontSize(this.wheel && !this.confirming ? $r('app.float.hui_font_size_headline') : $r('app.float.hui_font_size_compact'))
        if (this.locked) {
          Text('已锁定').fontSize($r('app.float.hui_font_size_label')).fontColor(Color.White)
          SymbolGlyph($r('sys.symbol.xmark')).fontSize($r('app.float.hui_font_size_label')).fontColor([Color.White])
        } else if (this.confirming || !this.wheel) {
          Text(this.confirming ? '松手锁定' : '↔ 横滑锁定').fontSize($r('app.float.hui_font_size_label')).fontColor(Color.White)
        }
      }
      if (this.wheel && !this.confirming) { this.neighbor(-1) }
    }.padding({ top: $r('app.float.hui_space_compact'), bottom: $r('app.float.hui_space_compact'), left: $r('app.float.hui_space_m'), right: $r('app.float.hui_space_m') })
      .backgroundColor($r('app.color.hui_overlay_feedback')).borderRadius($r('app.float.hui_radius_round_18'))
      .accessibilityGroup(true).accessibilityText(this.rate + ' 倍速' + (this.locked ? '，点击解除锁定' : ''))
      .responseRegion({ x: 0, y: -8, width: '100%', height: 48 })
      .hitTestBehavior(this.locked ? HitTestMode.Default : HitTestMode.None)
      .onClick(() => { if (this.locked) { this.unlock(); } })
      .position({ x: '50%', y: this.wheel ? this.heightVp / 2 : this.top + 24 })
      .markAnchor({ x: '50%', y: '50%' })
      .animation(MotionPolicy.reduced ? undefined : Motion.options(Tempo.Feedback, MotionStyle.Quick))
      .transition(Motion.fade(MotionStyle.Quick))
  }
}
