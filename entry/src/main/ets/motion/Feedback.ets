import { Motion, MotionPolicy, MotionStyle, Tempo } from 'harmony_motion';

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
  @BuilderParam content: () => void;

  changed(): void {
    if (MotionPolicy.reduced || !this.selected) { this.factor = 1; return; }
    const half = MotionPolicy.time(Tempo.Feedback, MotionStyle.Quick) / 2;
    this.getUIContext().keyframeAnimateTo({}, [
      { duration: half, curve: Curve.EaseOut, event: () => { this.factor = 1.06; } },
      { duration: half, curve: Curve.EaseOut, event: () => { this.factor = 1; } }
    ]);
  }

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
