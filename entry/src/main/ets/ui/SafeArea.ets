import { window } from '@kit.ArkUI';
import { HuiEdges, HuiInsetObserver } from 'harmony_ui';

export function emptyEdges(): HuiEdges {
  return { top: 0, bottom: 0, left: 0, right: 0 };
}

// Index uses V1 state. Publish a single snapshot so rotation never mixes two window sizes.
export class SafeArea {
  private observer: HuiInsetObserver = new HuiInsetObserver();
  private generation: number = 0;

  async attach(ui: UIContext, publish: (edges: HuiEdges, extended: boolean, windowHeight: number) => void): Promise<void> {
    this.detach();
    const generation = this.generation;
    const host = ui.getHostContext();
    if (!host) { return; }
    let win: window.Window;
    try { win = await window.getLastWindow(host); }
    catch { console.warn('Lili window insets unavailable'); return; }
    if (generation !== this.generation) { return; }
    // Index expands both system edges in split-screen as well as fullscreen.
    this.observer.attach(win, ui, (edges: HuiEdges, extended: boolean) => {
      // RESIZE shortens the content area, but only a real window resize should change the wallpaper crop.
      let height = 0;
      try { height = ui.px2vp(win.getWindowProperties().windowRect.height); }
      catch (_) { /* Fall back to the measured page while the window is detached. */ }
      publish(edges, extended, height);
    }, true);
  }

  refresh(): void { this.observer.refresh(); }

  detach(): void {
    this.generation++;
    this.observer.detach();
  }
}
