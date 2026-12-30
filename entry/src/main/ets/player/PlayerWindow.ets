import { HuiVideoWindow } from 'harmony_ui';
import { window } from '@kit.ArkUI';

export class PlayerWindow {
  brightness: number = 0.5;
  private originalBrightness: number = -1;
  private presentation?: HuiVideoWindow;
  private win?: window.Window;
  private full: boolean = false;
  private inverted: boolean = false;
  private disposed: boolean = false;
  private awake: boolean = false;

  keepAwake(enabled: boolean): void {
    if (this.disposed || enabled === this.awake) { return; }
    this.awake = enabled;
    this.presentation?.keepAwake(enabled);
  }

  private orientationRequest: number = 0;
  private attachFailed: boolean = false;
  onRotationFailed: () => void = () => {};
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
    try {
      if (!host) { throw new Error('No player host'); }
      const win = await window.getLastWindow(host);
      if (this.disposed) { return; }
      const properties = win.getWindowProperties();
      this.presentation = new HuiVideoWindow(win, true);
      if (this.awake) { this.presentation.keepAwake(true); }
      this.originalBrightness = properties.brightness;
      if (properties.brightness >= 0) { this.brightness = properties.brightness; }
      this.win = win;
      if (this.full) { this.setFull(true, this.inverted); }
    } catch (_) {
      this.attachFailed = true;
      if (this.full && !this.disposed) { this.onRotationFailed(); }
      console.warn('Lili cannot access player window');
    }
  }

  setFull(full: boolean, inverted: boolean = false): void {
    this.inverted = inverted;
    this.restoreBack();
    this.full = full;
    const token = ++this.orientationRequest;
    this.presentation?.setFull(full, () => {
      if (!this.disposed && !this.full && token === this.orientationRequest) { this.onRotationFailed(); }
    });
    if (full) {
      this.rotate(inverted);
    }
    console.info('Lili fullscreen=' + full);
  }

  rotate(inverted: boolean): void {
    this.inverted = inverted;
    if (!this.full || this.disposed) { return; }
    if (!this.win) {
      if (this.attachFailed) { this.onRotationFailed(); }
      return;
    }
    const token = ++this.orientationRequest;
    const failed = (): void => {
      if (this.disposed || !this.full || token !== this.orientationRequest) { return; }
      console.warn('Lili orientation unavailable');
      this.onRotationFailed();
    };
    try {
      const request = inverted ? this.win.setPreferredOrientation(window.Orientation.LANDSCAPE_INVERTED) :
        this.presentation?.rotate(true);
      request?.catch(failed);
    } catch (_) { failed(); }
  }

  adjust(value: number): void {
    this.brightness = value;
    this.win?.setWindowBrightness(value).catch(() => { console.warn('Lili brightness unavailable'); });
  }

  dispose(): void {
    this.keepAwake(false);
    this.disposed = true;
    this.restoreBack();
    if (this.full) { this.setFull(false); }
    this.win?.setWindowBrightness(this.originalBrightness).catch(() => {});
    this.presentation = undefined;
    this.win = undefined;
  }
}
