// Remember successful backup lookups that led to playback for this HD target. Do not
// retain signed URLs, account information, or infer results across formats.
class RouteTiming {
  private route: number = -1;
  private quality: number = 0;
  private until: number = 0;
  private count: number = 0;

  repeated(route: number, quality: number): boolean {
    return route >= 0 && this.route === route && this.quality === quality && this.count >= 2 &&
      Date.now() < this.until;
  }

  delay(route: number, quality: number, coldHD: boolean = false): number {
    const repeated = this.repeated(route, quality);
    // Give a cached fragment time to render. Uncached HD can request an equivalent backup sooner.
    if (coldHD && quality >= 64) { return repeated ? 100 : 350; }
    return repeated ? 200 : 900;
  }

  observe(route: number, quality: number, backup: boolean): void {
    if (route < 0 || quality < 64) { return; }
    if (!backup || this.route !== route || this.quality !== quality || Date.now() >= this.until) {
      this.count = 0;
      this.until = Date.now() + 120000;
    }
    this.route = route;
    this.quality = quality;
    if (backup) { this.count++; }
  }
}

export const routeTiming: RouteTiming = new RouteTiming();

interface RelayTrack { exhausted: boolean; refresh: boolean; bytes: number }
interface RelayStats { a?: RelayTrack; v?: RelayTrack; hd?: RelayTrack }

export class PlaybackRecovery {
  // Survives decoder teardown while switching. Consume once, before any format fallback.
  restore?: () => void;

  rollback(): boolean {
    const restore = this.restore;
    this.restore = undefined;
    restore?.();
    return !!restore;
  }

  private refreshed: boolean = false;
  private reduced: boolean = false;
  private seekTimer: number = -1;
  requested: number = 0;
  private attempts: string[] = [];

  failedMp4(): boolean { return this.attempts.some((item: string) => item.startsWith('MP4/')); }

  stalled(before: string, after: string): boolean {
    const previous = JSON.parse(before) as RelayStats;
    const current = JSON.parse(after) as RelayStats;
    return previous.a?.bytes === current.a?.bytes && previous.v?.bytes === current.v?.bytes &&
      previous.hd?.bytes === current.hd?.bytes;
  }

  begin(): void {
    this.refreshed = false;
    this.reduced = false;
    this.requested = 0;
    this.attempts = [];
  }

  failure(format: string, quality: number, codec: number, reason: string, stats: string): string {
    this.attempts.push(format + '/' + quality + '/' + codec + '/' + reason);
    if (this.refreshed || !stats) { return ''; }
    const data = JSON.parse(stats) as RelayStats;
    const name = data.a?.exhausted && data.a.refresh ? 'a' :
      data.v?.exhausted && data.v.refresh ? 'v' : data.hd?.exhausted && data.hd.refresh ? 'hd' : '';
    if (name) { this.refreshed = true; }
    return name;
  }

  lower(choices: number[], current: number): number {
    if (this.reduced) { return 0; }
    const next = choices.filter((id: number) => id > 0 && id < current).sort((a: number, b: number) => b - a)[0];
    this.reduced = !!next;
    return next || 0;
  }

  cancelSeek(): void { clearTimeout(this.seekTimer); }

  watchSeek(stalled: () => void): void {
    this.cancelSeek();
    // Above the previous Mate 70 Pro resume P90 (6861 ms), measured here from seekDone.
    this.seekTimer = setTimeout(stalled, 7000);
  }

  retries: number = 0;
  watchdog: number = -1;
  moved: number = 0;
  private retryTimer: number = -1;

  cancel(): void {
    this.cancelSeek();
    clearTimeout(this.retryTimer);
    clearInterval(this.watchdog);
  }

  schedule(retry: () => void): number {
    if (this.retries >= 3) { return 0; }
    const delay = 1000 * Math.pow(2, this.retries++);
    this.retryTimer = setTimeout(retry, delay);
    return delay;
  }

  watch(current: () => boolean, active: () => boolean, buffering: () => boolean,
    promote: () => void, recover: () => void, sample?: () => void): void {
    clearInterval(this.watchdog);
    let stable = 0;
    let previous = Date.now();
    this.moved = previous;
    this.watchdog = setInterval(() => {
      if (!current()) { return; }
      const now = Date.now();
      // Suspension may delay both player events and media keys.
      const suspended = now - previous > 3000 || now < previous;
      previous = now;
      if (suspended || !active()) {
        this.moved = now;
        stable = 0;
        return;
      }
      sample?.();
      const idle = now - this.moved;
      if (buffering() || idle >= 1500) { stable = 0; }
      if (stable >= 2) {
        try { promote(); } catch (_) { stable = 0; }
      }
      if (idle > 10000) { recover(); }
      else if (!buffering() && idle < 1500 && ++stable >= 5) { this.retries = 0; }
    }, 1000);
  }
}
