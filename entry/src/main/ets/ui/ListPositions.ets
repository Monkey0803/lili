import { FrameCallback, LengthMetrics } from '@kit.ArkUI';
import { Pagination } from './Pagination';

interface Anchor {
  index: number;
  top: number;
  // A variable header must restore the distance from its edge, even if its height changed.
  inset?: number;
}

export class RestoreFrame extends FrameCallback {
  private restore: () => void;

  constructor(restore: () => void) {
    super();
    this.restore = restore;
  }

  onFrame(): void { this.restore(); }
}

// One scroller can display different data sets. Keep each anchor with its pagination lifetime.
export class ListPositions {
  private anchors: WeakMap<Pagination, Anchor> = new WeakMap<Pagination, Anchor>();
  private revision: number = 0;
  restoring: boolean = false;

  cancel(): void {
    this.revision++;
    this.restoring = false;
  }

  reset(pages: Pagination): void {
    this.cancel();
    this.anchors.delete(pages);
  }

  save(scroller: Scroller, pages: Pagination, inset?: number): void {
    pages.stop();
    if (this.restoring) { return; }
    const index = pages.firstVisible;
    if (index < 0) { return; }
    try {
      const rect = scroller.getItemRect(index);
      if (rect.height > 0) { this.anchors.set(pages, { index: index, top: rect.y, inset: inset }); }
    } catch (_) { /* A detached list has no visible item. */ }
  }

  restore(ui: UIContext, scroller: Scroller, pages: Pagination, inset: number = 0): void {
    const anchor = this.anchors.get(pages);
    const token = ++this.revision;
    this.restoring = true;
    ui.postFrameCallback(new RestoreFrame(() => {
      if (token !== this.revision) { return; }
      if (anchor) {
        scroller.scrollToIndex(anchor.index, false, ScrollAlign.START,
          { extraOffset: LengthMetrics.vp((anchor.inset ?? inset) - anchor.top) });
      } else {
        scroller.scrollEdge(Edge.Top);
      }
      this.restoring = false;
    }));
  }
}
