import { Motion, NativeTransition, MotionPolicy, MotionStyle, Tempo } from 'harmony_motion';
import { RestoreFrame } from '../ui/ListPositions';
import { Pagination } from '../ui/Pagination';

// Per-list data revision, not mounting/visibility of individual recycled cells.
@Observed
export class FirstBatch {
  progress: number = 1;
  private seen: WeakMap<Pagination, number> = new WeakMap<Pagination, number>();
  private transition: NativeTransition = new NativeTransition();
  private revision: number = 0;
  private context?: UIContext;
  get opacity(): number { return 0.72 + 0.28 * this.progress; }
  get offset(): number { return 6 * (1 - this.progress); }
  private visible: boolean = true;

  visibility(visible: boolean): void {
    this.visible = visible;
    if (!visible) { this.stop(); }
  }

  show(ui: UIContext, list: Pagination, revision: number): void {
    if (!revision || this.seen.get(list) === revision) { return; }
    this.seen.set(list, revision);
    this.stop();
    if (MotionPolicy.reduced || !this.visible) { return; }
    const revisionAtStart = this.revision;
    this.context = ui;
    this.progress = 0;
    // Commit the initial list state once. ArkUI drives both properties together.
    ui.postFrameCallback(new RestoreFrame(() => {
      if (revisionAtStart !== this.revision) { return; }
      this.transition.run(ui, Motion.options(Tempo.Feedback, MotionStyle.Balanced), () => {
        this.progress = 1;
      }, () => { this.context = undefined; });
    }));
  }

  stop(): void {
    if (!this.context) { return; }
    this.revision++;
    const ui = this.context;
    this.context = undefined;
    this.transition.cancel();
    ui.animateTo({ duration: 0 }, () => { this.progress = 1; });
  }
}
