import { HuiVideoWindow } from '@yostar/harmony-ui';
import { window } from '@kit.ArkUI';

export class PlayerWindow {
  brightness: number = 0.5;
  private originalBrightness: number = -1;
  private presentation?: HuiVideoWindow;
  private win?: window.Window;
  private full: boolean = false;
  private disposed: boolean = false;
  private backTimer: number = -1;
  private guarded: boolean = false;

  // Only suppress the edge gesture during the follow-through of a double tap.
  // Leave the system Back key, title button and fullscreen exit available.
  guardDoubleTap(): void {
    const win = this.win;
    if (!win || this.full || this.disposed) { return; }
    try {
      if (!this.guarded) {
        if (!win.isGestureBackEnabled()) { return; }
        this.guarded = true;
        win.setGestureBackEnabled(false).catch(() => { console.warn('Lili edge guard unavailable'); });
      }
      clearTimeout(this.backTimer);
      this.backTimer = setTimeout(() => this.restoreBack(), 350);
    } catch (_) { this.restoreBack(); }
  }

  restoreBack(): void {
    if (!this.guarded) { return; }
    clearTimeout(this.backTimer);
    this.guarded = false;
    try {
      this.win?.setGestureBackEnabled(true).catch(() => { console.warn('Lili edge restore unavailable'); });
    } catch (_) { console.warn('Lili window detached'); }
  }

  async attach(context: UIContext): Promise<void> {
    const host = context.getHostContext();
    if (!host) { return; }
    try {
      const win = await window.getLastWindow(host);
      if (this.disposed) { return; }
      const properties = win.getWindowProperties();
      this.presentation = new HuiVideoWindow(win, true);
      this.originalBrightness = properties.brightness;
      if (properties.brightness >= 0) { this.brightness = properties.brightness; }
      this.win = win;
      if (this.full) { this.setFull(true); }
    } catch (_) { console.warn('Lili cannot access player window'); }
  }

  setFull(full: boolean): void {
    this.restoreBack();
    this.full = full;
    this.presentation?.setFull(full);
    if (full) {
      this.presentation?.rotate(true).catch(() => { console.warn('Lili orientation unavailable'); });
    }
    console.info('Lili fullscreen=' + full);
  }

  adjust(value: number): void {
    this.brightness = value;
    this.win?.setWindowBrightness(value).catch(() => { console.warn('Lili brightness unavailable'); });
  }

  dispose(): void {
    this.disposed = true;
    this.restoreBack();
    if (this.full) { this.setFull(false); }
    this.win?.setWindowBrightness(this.originalBrightness).catch(() => {});
    this.presentation = undefined;
    this.win = undefined;
  }
}
