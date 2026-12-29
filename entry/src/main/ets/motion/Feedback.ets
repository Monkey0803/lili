import { Motion, NativeMotion, NativeTransition, MotionPolicy, MotionStyle, Tempo } from 'harmony_motion';

// Measure the real label boxes so changes in font scale or count do not
// require fixed indicator offsets.
@Observed
export class TabPositions {
  private centers: number[] = [];

  measure(index: number, area: Area): void {
    const x = Number(area.position.x) + Number(area.width) / 2;
    if (!Number.isFinite(x) || this.centers[index] === x) { return; }
    const next = this.centers.slice();
    next[index] = x;
    this.centers = next;
  }

  delta(index: number): number {
    return (this.centers[index] ?? this.centers[0] ?? 0) - (this.centers[0] ?? 0);
  }
}

// Only a change after mounting pulses. Loading a previously selected row is silent.
@Component
export struct SelectionPulse {
  @Prop @Watch('changed') selected: boolean;
  @State factor: number = 1;
  private pulse: NativeTransition = new NativeTransition();
  @BuilderParam content: () => void;

  changed(): void {
    const ui = this.getUIContext();
    if (MotionPolicy.reduced || !this.selected) {
      this.pulse.run(ui, NativeMotion.feedback(), () => { this.factor = 1; });
      return;
    }
    this.pulse.run(ui, Motion.options(Tempo.Press, MotionStyle.Quick), () => {
      this.factor = 1.055;
    }, () => {
      this.pulse.run(ui, NativeMotion.feedback(), () => { this.factor = 1; });
    });
  }

  aboutToDisappear(): void { this.pulse.cancel(); }

  build() {
    Stack() { this.content() }.scale({ x: this.factor, y: this.factor })
  }
}

export function countChange(): TransitionEffect {
  if (MotionPolicy.reduced) { return Motion.fade(); }
  const enter = TransitionEffect.translate({ y: 6 }).combine(TransitionEffect.OPACITY);
  const exit = TransitionEffect.translate({ y: -6 }).combine(TransitionEffect.OPACITY);
  return TransitionEffect.asymmetric(enter, exit).animation(Motion.options(Tempo.Feedback, MotionStyle.Quick));
}
