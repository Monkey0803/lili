import { Playback } from '../player/Playback';
import { warmStream } from '../data/Bili';
import { mediaPrefix, wifiRoute } from '../data/MediaPrefix';

@Entry
@Component
struct Index {
  @State player: Playback = new Playback();
  private surface: XComponentController = new XComponentController();
  private timer: number = -1;
  private step: number = 0;
  private closed: boolean = false;

  aboutToDisappear(): void {
    this.closed = true;
    clearTimeout(this.timer);
    mediaPrefix.clear();
    this.player.stop();
  }

  private async run(): Promise<void> {
    this.player.stop();
    if (this.step >= 20) { console.info('Lili probe done'); return; }
    const ep = ++this.step % 5 === 0 ? 247271 : 0;
    const id = ep ? '' : 'BV1uZmoz2EKQ';
    const cid = ep ? 202978442 : 44523063872;
    const route = wifiRoute();
    console.info('Lili probe wifi=' + route + ' step=' + this.step);
    try {
      const url = await warmStream(id, cid, ep, 0, 0);
      if (this.closed) { return; }
      await mediaPrefix.load(url, 524288, route);
    } catch (_) { console.info('Lili probe preload error'); }
    if (this.closed) { return; }
    this.player.prime();
    this.player.start(id, cid, this.surface.getXComponentSurfaceId(), 0, ep);
    this.timer = setTimeout(() => this.run(), 5000);
  }
  build() {
    Column() {
      XComponent({ id: 'test', type: XComponentType.SURFACE, controller: this.surface })
        .width('100%').aspectRatio(16 / 9).onLoad(() => { this.timer = setTimeout(() => this.run(), 500); })
    }
  }
}
