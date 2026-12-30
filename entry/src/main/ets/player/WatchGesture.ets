export function panPosition(initial: number, dx: number, width: number, duration: number): number {
  const change = dx / width * Math.min(120000, duration);
  return Math.max(0, Math.min(duration, initial + change));
}

export function panLevel(initial: number, dy: number, height: number): number {
  return Math.max(0, Math.min(1, initial - dy / height));
}

export function verticalZone(x: number, width: number): string {
  return x < width * 0.4 ? '亮度' : x > width * 0.6 ? '音量' : '';
}

export function ratioKey(bvid: string, season: number, collection: number): string {
  return 'watchRatio.' + (season > 0 ? 'series.' + season :
    collection > 0 ? 'collection.' + collection : 'video.' + bvid);
}

// Scale only the new distance. A change in speed must never move a stationary preview.
export class Swipe {
  private previous: number = 0;
  fine: boolean = false;

  delta(offset: number, velocity: number): number {
    const dx = offset - this.previous;
    this.previous = offset;
    const speed = Math.abs(velocity);
    // Hysteresis avoids oscillating the ruler around the precision range.
    this.fine = speed < (this.fine ? 240 : 140);
    return dx * (0.25 + 1.75 * Math.min(1, speed / 800));
  }
}

export class HoldPath {
  private x: number = 0;
  private y: number = 0;
  private step: number = 0;
  index: number = 0;
  confirm: boolean = false;
  expanded: boolean = false;

  begin(x: number, y: number, index: number, height: number): void {
    this.x = x;
    this.y = y;
    this.index = index;
    this.step = Math.max(12, Math.min(32, height / 10));
    this.confirm = false;
    this.expanded = false;
  }

  move(x: number, y: number, last: number): void {
    const dx = Math.abs(x - this.x);
    const dy = this.y - y;
    if (this.confirm) {
      if (dx < 16) { this.confirm = false; this.y = y; }
      return;
    }
    if (dx >= 40 && dx > Math.abs(dy) * 1.5) { this.confirm = true; return; }
    const steps = Math.trunc(dy / this.step);
    if (!steps) { return; }
    this.expanded = true;
    this.index = Math.min(last, Math.max(0, this.index + steps));
    this.y -= steps * this.step;
    this.x = x;
  }
}

// Keep the selected aspect separate from a temporary fill override.
export class AspectChoice {
  // Values 0–5 are the manual RATIOS indexes, 6–11 also remember crop-to-fill.
  static readonly values: number[] = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11];
  base: number = 0;
  fill: boolean = false;

  restore(value: number): void {
    this.base = value % 6;
    this.fill = value >= 6;
  }

  encoded(): number { return this.base + (this.fill ? 6 : 0); }
  mode(): number { return this.fill ? 1 : this.base; }
}
