import { window } from '@kit.ArkUI';

export class PlayerWindow {
  brightness: number = 0.5;
  private originalBrightness: number = -1;
  private layout: boolean = false;
  private orientation: window.Orientation = window.Orientation.UNSPECIFIED;
  private win?: window.Window;
  private full: boolean = false;
  private disposed: boolean = false;

  async attach(context: UIContext): Promise<void> {
    const host = context.getHostContext();
    if (!host) { return; }
    try {
      const win = await window.getLastWindow(host);
      if (this.disposed) { return; }
      const properties = win.getWindowProperties();
      this.layout = properties.isLayoutFullScreen;
      this.orientation = win.getPreferredOrientation();
      this.originalBrightness = properties.brightness;
      if (properties.brightness >= 0) { this.brightness = properties.brightness; }
      this.win = win;
      if (this.full) { this.setFull(true); }
    } catch (_) { console.warn('Lili cannot access player window'); }
  }

  setFull(full: boolean): void {
    this.full = full;
    const win = this.win;
    if (!win) { return; }
    // EntryAbility owns edge-to-edge layout. Only override it on windows using system layout.
    if (!this.layout) { win.setWindowLayoutFullScreen(full).catch(() => {}); }
    win.setWindowSystemBarEnable(full ? [] : ['status', 'navigation']).catch(() => {});
    win.setSpecificSystemBarEnabled('navigationIndicator', !full)
      .catch(() => { console.warn('Lili navigation indicator unavailable'); });
    win.setPreferredOrientation(full ? window.Orientation.LANDSCAPE : this.orientation)
      .catch(() => { console.warn('Lili orientation unavailable'); });
    console.info('Lili fullscreen=' + full);
  }

  adjust(value: number): void {
    this.brightness = value;
    this.win?.setWindowBrightness(value).catch(() => { console.warn('Lili brightness unavailable'); });
  }

  dispose(): void {
    this.disposed = true;
    if (this.full) { this.setFull(false); }
    this.win?.setWindowBrightness(this.originalBrightness).catch(() => {});
    this.win = undefined;
  }
}
