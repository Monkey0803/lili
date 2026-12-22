import core from 'liblili.so';

export const ANIME_MODES: string[] = ['关闭', '效率模式', '画质模式'];

// One native output per player generation. The worker owns EGL and all textures.
// Wait for its final event before reconnecting another producer to the same window.
export class AnimeOutput {
  private handle: number = 0;
  private done: () => void = () => {};
  private closed: Promise<void> = new Promise<void>((resolve) => { this.done = resolve; });

  open(surface: string, changed: (mode: number) => void, failed: () => void): Promise<string> {
    return new Promise<string>((resolve) => {
      let connected = false;
      this.handle = core.startAnime(surface, (event: string) => {
        if (event === 'failed' || event === 'closed') {
          const active = this.handle !== 0;
          this.handle = 0;
          this.done();
          if (!connected) { resolve(''); }
          else if (active) { failed(); }
        } else if (this.handle) {
          if (event === 'fast' || event === 'quality') { changed(event === 'fast' ? 1 : 2); }
          else { connected = true; resolve(event); }
        }
      });
      if (!this.handle) { this.done(); resolve(''); }
    });
  }

  update(width: number, height: number, mode: number, ratio: number): void {
    if (this.handle && mode && width > 0 && height > 0) {
      core.setAnime(this.handle, width, height, mode, ratio);
    }
  }

  close(): Promise<void> {
    if (this.handle) {
      core.setAnime(this.handle, 0, 0, 0, 0);
      this.handle = 0;
    }
    return this.closed;
  }
}
