import { Motion, MotionStyle, MotionPolicy } from 'harmony_motion';

@Component
export struct GestureHint {
  @Prop label: string = '';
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
      Row({ space: 7 }) {
        ForEach(this.ticks, (index: number) => {
          Row().width(1).height(this.tick(index) % 5 === 0 ? 10 : 5)
            .backgroundColor(Color.White)
            .opacity(this.tick(index) < 0 || this.tick(index) * 1000 > this.durationMs ? 0 : 0.65)
        }, (index: number) => index.toString())
      }.translate({ x: -(this.positionMs % 1000) * 8 / 1000 })
      Row().width(2).height(14).borderRadius(1).backgroundColor(Color.White)
    }.width(144).height(14).clip(true)
  }

  build() {
    Column({ space: 4 }) {
      Text(this.label).fontColor(Color.White).fontSize($r('app.float.hui_font_size_compact'))
      if (this.positionMs >= 0 && !MotionPolicy.reduced) {
        this.ruler()
      } else if (this.level >= 0) {
        Progress({ value: this.level, total: 100, type: ProgressType.Linear })
          .style({ strokeWidth: 3, enableSmoothEffect: false })
          .color(Color.White).backgroundColor('#50FFFFFF').width(96)
      }
    }.padding({ top: 8, bottom: 8, left: 16, right: 16 })
      .constraintSize({ maxWidth: '92%' }).borderRadius(28)
      .backgroundColor($r('app.color.hui_overlay_feedback')).hitTestBehavior(HitTestMode.None)
      .transition(TransitionEffect.asymmetric(Motion.state(), Motion.fade(MotionStyle.Quick)))
  }
}
