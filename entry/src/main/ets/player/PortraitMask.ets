import { faceDetector } from '@kit.CoreVisionKit';
import { frame } from './VideoShot';

interface Region { x: number; y: number; w: number; h: number }

// Limit surface readbacks to four per second, never queue a second frame.
export class PortraitMask {
  private regions: Region[] = [];
  private initialized: boolean = false;
  private busy: boolean = false;
  private version: number = 0;
  private at: number = -1;
  private next: number = 0;
  private stopped: boolean = false;

  clear(): void {
    this.version++;
    this.regions = [];
    this.at = -1;
    this.next = 0;
    this.stopped = false;
    if (!this.busy && this.initialized) { this.release(); }
  }

  private async release(): Promise<void> {
    this.busy = true;
    this.initialized = false;
    try { await faceDetector.release(); } catch (_) {} finally { this.busy = false; }
  }

  draw(ctx: CanvasRenderingContext2D, surface: string, ms: number, redraw: () => void): void {
    if (!surface || this.stopped) { return; }
    if (!this.busy && this.at !== ms && Date.now() >= this.next) {
      this.next = Date.now() + 250;
      this.scan(surface, ms, this.version, redraw);
    }
    if (Math.abs(ms - this.at) > 750) { return; }
    this.regions.forEach((r: Region) => {
      ctx.clearRect(r.x * ctx.width, r.y * ctx.height, r.w * ctx.width, r.h * ctx.height);
    });
  }

  private async scan(surface: string, ms: number, token: number, redraw: () => void): Promise<void> {
    this.busy = true;
    try {
      if (!this.initialized) { this.initialized = await faceDetector.init(); }
      if (!this.initialized || token !== this.version) { this.stopped = token === this.version; return; }
      const map = await frame(surface);
      if (!map) { return; }
      try {
        const size = (await map.getImageInfo()).size;
        const scale = Math.min(1, 480 / Math.max(size.width, size.height));
        if (scale < 1) { await map.scale(scale, scale); }
        const input = (await map.getImageInfo()).size;
        const faces = await faceDetector.detect({ pixelMap: map });
        if (token !== this.version) { return; }
        this.regions = faces.map((face: faceDetector.Face): Region => {
          const r = face.rect;
          return { x: (r.left - r.width * 0.15) / input.width, y: (r.top - r.height * 0.3) / input.height,
            w: r.width * 1.3 / input.width, h: r.height * 1.4 / input.height };
        });
        this.at = ms;
        redraw();
      } finally { await map.release(); }
    } catch (_) {
      if (token === this.version) { this.regions = []; this.stopped = true; }
    } finally {
      this.busy = false;
      if (token !== this.version && this.initialized) { this.release(); }
    }
  }
}
