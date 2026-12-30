import { Motion, MotionPolicy, MotionStyle } from 'harmony_motion';

@Component
export struct LevelFeedback {
  @Prop isBrightness: boolean = false;
  @Prop level: number = 0;
  @Prop travel: number = 70;

  private symbol(): Resource {
    if (this.isBrightness) { return this.level < 50 ? $r('sys.symbol.sun_min') : $r('sys.symbol.sun_max'); }
    if (this.level === 0) { return $r('sys.symbol.speaker_slash_fill'); }
    return this.level < 50 ? $r('sys.symbol.speaker_wave_1_fill') : $r('sys.symbol.speaker_wave_3_fill');
  }

  build() {
    Column({ space: $r('app.float.hui_space_compact') }) {
      SymbolGlyph(this.symbol()).fontColor([Color.White]).fontSize($r('app.float.hui_icon_size_small'))
      Stack({ alignContent: Alignment.Bottom }) {
        Row().width($r('app.float.hui_space_xs')).height(this.travel * this.level / 100).borderRadius($r('app.float.hui_radius_badge')).backgroundColor(Color.White)
      }.width($r('app.float.hui_space_xs')).height(this.travel).borderRadius($r('app.float.hui_radius_badge')).backgroundColor($r('app.color.gesture_track'))
      Text(this.level + '%').fontSize($r('app.float.hui_font_size_metadata')).fontColor(Color.White).maxLines(1)
    }.width($r('app.float.hui_control_small')).padding({ top: $r('app.float.hui_space_dense'), bottom: $r('app.float.hui_space_dense') }).borderRadius($r('app.float.hui_radius_round_22'))
      .backgroundColor($r('app.color.hui_overlay_feedback'))
      .accessibilityGroup(true).accessibilityText((this.isBrightness ? '亮度 ' : '音量 ') + this.level + '%')
      .hitTestBehavior(HitTestMode.None)
      .transition(MotionPolicy.reduced ? Motion.fade(MotionStyle.Quick) :
        TransitionEffect.scale({ x: 0.65, y: 0.9 }).combine(Motion.fade(MotionStyle.Quick)))
  }
}
