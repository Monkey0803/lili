import { Motion, MotionStyle, MotionPolicy } from 'harmony_motion';

@Component
export struct GestureHint {
  @Prop label: string = '';
  @Prop fine: boolean = false;
  @Prop positionMs: number = -1;
  @Prop durationMs: number = 0;
  @Prop level: number = -1;
  private ticks: number[] = [-10,-9,-8,-7,-6,-5,-4,-3,-2,-1,0,1,2,3,4,5,6,7,8,9,10];

  private tick(index: number): number {
    return Math.floor(this.positionMs / 1000) + index;
  }

  @Builder
  ruler() {
    Stack() {
      Row({ space: $r('app.float.seek_tick_gap') }) {
        ForEach(this.ticks, (index: number) => {
          Row().width($r('app.float.hui_stroke')).height(this.tick(index) % 5 === 0 ?
            $r('app.float.seek_tick_major') : $r('app.float.seek_tick_minor'))
            .backgroundColor(Color.White)
            .opacity(this.tick(index) < 0 || this.tick(index) * 1000 > this.durationMs ? 0 : 0.65)
        }, (index: number) => index.toString())
      }.translate({ x: -(this.positionMs % 1000) * 8 / 1000 })
      Row().width($r('app.float.hui_space_xxs')).height($r('app.float.seek_ruler_height')).borderRadius($r('app.float.hui_stroke')).backgroundColor(Color.White)
    }.width($r('app.float.seek_ruler_width')).height($r('app.float.seek_ruler_height')).clip(true).transition(Motion.fade(MotionStyle.Quick))
  }

  build() {
    Column({ space: $r('app.float.hui_space_xs') }) {
      Text(this.label).fontColor(Color.White).fontSize($r('app.float.hui_font_size_compact'))
      if (this.positionMs >= 0 && !MotionPolicy.reduced) {
        Stack() {
          if (this.fine) { this.ruler() }
        }.height($r('app.float.seek_ruler_height'))
      } else if (this.level >= 0) {
        Progress({ value: this.level, total: 100, type: ProgressType.Linear })
          .style({ strokeWidth: 3, enableSmoothEffect: false })
          .color(Color.White).backgroundColor($r('app.color.gesture_track')).width($r('app.float.gesture_level_width'))
      }
    }.padding({ top: 8, bottom: 8, left: 16, right: 16 })
      .constraintSize({ maxWidth: '92%' }).borderRadius($r('app.float.gesture_radius'))
      .backgroundColor($r('app.color.hui_overlay_feedback')).hitTestBehavior(HitTestMode.None)
      .transition(Motion.fade(MotionStyle.Quick))
  }
}
