// Remember only successful, equivalent HD fallbacks for this route. Do not
// retain signed URLs, account information, or infer results across formats.
class RouteTiming {
  private route: number = -1;
  private quality: number = 0;
  private until: number = 0;
  private count: number = 0;

  delay(route: number, quality: number, coldHD: boolean = false): number {
    const repeated = route >= 0 && this.route === route && this.quality === quality && this.count >= 2 &&
      Date.now() < this.until;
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

export class PlaybackRecovery {
  retries: number = 0;
  watchdog: number = -1;
  moved: number = 0;
  private retryTimer: number = -1;

  cancel(): void {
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
    promote: () => void, recover: () => void): void {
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
