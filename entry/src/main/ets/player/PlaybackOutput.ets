import { AnimeOutput } from './AnimeOutput';

export class PlaybackOutput {
  private output?: AnimeOutput;
  private draining?: Promise<void>;

  get closing(): boolean { return !!this.draining; }
  get attached(): boolean { return !!this.output; }

  update(width: number, height: number, mode: number, ratio: number): void {
    this.output?.update(width, height, mode, ratio);
  }

  detach(): void {
    if (this.output) {
      this.draining = this.output.close();
      this.output = undefined;
    }
  }

  async input(surface: string, current: () => boolean, enabled: () => boolean,
    changed: (mode: number) => void, failed: () => void, fallback: () => void): Promise<string> {
    if (this.draining) {
      await this.draining;
      if (!current()) { return ''; }
      this.draining = undefined;
    }
    if (!enabled()) { return surface; }
    const output = new AnimeOutput();
    this.output = output;
    const input = await output.open(surface, (mode: number) => {
      if (this.output === output && current()) { changed(mode); }
    }, () => {
      if (this.output === output && current()) { failed(); }
    });
    if (!current() || this.output !== output) { return ''; }
    if (!input) { fallback(); return surface; }
    return input;
  }
}
