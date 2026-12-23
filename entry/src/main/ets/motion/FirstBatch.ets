import { Easing, MotionController, MotionPolicy, MotionStyle, Tempo } from 'harmony_motion';
import { Pagination } from '../ui/Pagination';

// Per-list data revision, not mounting/visibility of individual recycled cells.
@Observed
export class FirstBatch {
  progress: number = 1;
  private seen: WeakMap<Pagination, number> = new WeakMap<Pagination, number>();
  private controller?: MotionController;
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
    this.controller = new MotionController((value: number) => { this.progress = value; });
    this.controller.run(ui, 1, MotionPolicy.time(Tempo.Feedback, MotionStyle.Balanced), Easing.EaseOut);
  }

  stop(): void {
    this.controller?.cancel();
    this.controller = undefined;
    this.progress = 1;
  }
}
