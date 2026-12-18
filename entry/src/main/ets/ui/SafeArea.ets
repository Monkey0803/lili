import { window } from '@kit.ArkUI';
import { HuiEdges, huiAvoidAreas, huiInsetsPx } from '@yostar/harmony-ui';

export function emptyEdges(): HuiEdges {
  return { top: 0, bottom: 0, left: 0, right: 0 };
}

// Index uses V1 state. Publish a single snapshot so rotation never mixes two window sizes.
export class SafeArea {
  private win?: window.Window;
  private listener?: () => void;
  private generation: number = 0;

  async attach(ui: UIContext, publish: (edges: HuiEdges, extended: boolean) => void): Promise<void> {
    this.detach();
    const generation = this.generation;
    const host = ui.getHostContext();
    if (!host) { return; }
    let win: window.Window;
    try { win = await window.getLastWindow(host); }
    catch { console.warn('Lili window insets unavailable'); return; }
    if (generation !== this.generation) { return; }
    this.win = win;
    const refresh = (): void => {
      if (generation !== this.generation) { return; }
      try {
        // Split windows report non-fullscreen even though the root expands behind both system bars.
        if (!win.getWindowProperties().isLayoutFullScreen &&
          win.getWindowStatus() !== window.WindowStatusType.SPLIT_SCREEN) {
          publish(emptyEdges(), false);
          return;
        }
        const px = huiInsetsPx(huiAvoidAreas(win));
        publish({ left: ui.px2vp(px.left), right: ui.px2vp(px.right),
          top: ui.px2vp(px.top), bottom: ui.px2vp(px.bottom) }, true);
      } catch { console.warn('Lili cannot read window insets'); }
    };
    this.listener = refresh;
    refresh();
    try { win.on('avoidAreaChange', refresh); } catch { console.warn('Lili avoidAreaChange unavailable'); }
    try { win.on('windowStatusChange', refresh); } catch { console.warn('Lili windowStatusChange unavailable'); }
    try { win.on('windowSizeChange', refresh); } catch { console.warn('Lili windowSizeChange unavailable'); }
  }

  refresh(): void { this.listener?.(); }

  detach(): void {
    this.generation++;
    const listener = this.listener;
    this.listener = undefined;
    if (listener && this.win) {
      try { this.win.off('avoidAreaChange', listener); } catch { /* Window closed. */ }
      try { this.win.off('windowStatusChange', listener); } catch { /* Window closed. */ }
      try { this.win.off('windowSizeChange', listener); } catch { /* Window closed. */ }
    }
    this.win = undefined;
  }
}
