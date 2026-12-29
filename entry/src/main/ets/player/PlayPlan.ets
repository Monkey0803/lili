import { nextEpisode } from '../series/Progress';

export const MODES: string[] = ['播完停止', '顺序播放', '单集循环', '列表循环'];
export const MINUTES: number[] = [1, 5, 15, 30, 60];

export const TIMER_VALUES: number[] = [0, -1, ...MINUTES];
export const TIMER_LABELS: string[] = ['关闭', '播完本集', ...MINUTES.map((n: number) => n + ' 分钟')];

export function playbackModes(multiple: boolean): number[] {
  return multiple ? MODES.map((_: string, index: number) => index) : [0, 2];
}

@Observed
export class PlayPlan {
  private wifi: number = 0;
  private cellular: number = 0;

  qualities(wifi: number, cellular: number): void {
    this.wifi = wifi;
    this.cellular = cellular;
  }

  quality(mobile: boolean): number { return mobile ? this.cellular : this.wifi; }

  mode: number = 0;
  minutes: number = 0;
  remaining: number = 0;
  endAfter: boolean = false;
  private deadline: number = 0;

  schedule(minutes: number, now: number = Date.now()): void {
    this.minutes = minutes;
    this.endAfter = minutes < 0;
    this.remaining = Math.max(0, minutes) * 60;
    this.deadline = this.remaining ? now + this.remaining * 1000 : 0;
  }

  expired(now: number = Date.now()): boolean {
    if (!this.deadline) { return false; }
    this.remaining = Math.max(0, Math.ceil((this.deadline - now) / 1000));
    if (this.remaining) { return false; }
    this.minutes = 0;
    this.deadline = 0;
    return true;
  }

  after(index: number, count: number, preview: boolean): number {
    if (this.endAfter || this.expired()) {
      this.schedule(0);
      return -1;
    }
    if (preview || this.mode === 0) { return -1; }
    if (this.mode === 2) { return index; }
    if (nextEpisode(index, count, true, preview)) { return index + 1; }
    return this.mode === 3 ? 0 : -1;
  }
}
