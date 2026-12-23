interface Pending<T> {
  time: number;
  task: Promise<T>;
}

// A warm result is handed off once. Do not reuse mutable details or expired play URLs.
export class StartupCache<T> {
  private items: Map<string, Pending<T>> = new Map<string, Pending<T>>();

  private label: string;

  constructor(label: string = '') { this.label = label; }

  remove(key: string): void { this.items.delete(key); }

  clear(): void { this.items.clear(); }

  request(key: string, warm: boolean, fetch: () => Promise<T>): Promise<T> {
    const now = Date.now();
    const hit = this.items.get(key);
    if (!warm) { this.items.delete(key); }
    const reusable = hit !== undefined && now - hit.time < 20000;
    if (!warm && this.label) { console.info('Lili startup cache=' + this.label + ' reused=' + reusable); }
    if (hit && reusable) { return hit.task; }
    if (!warm) { return fetch(); }
    const task = fetch();
    const entry: Pending<T> = { time: now, task: task };
    this.items.set(key, entry);
    while (this.items.size > 12) { this.items.delete(Array.from(this.items.keys())[0]); }
    task.catch(() => { if (this.items.get(key) === entry) { this.items.delete(key); } });
    return task;
  }
}

export class StartupBudget {
  static readonly mobileBytes: number = 512 * 1024;

  // Each timestamp reserves one full mobile fragment, even on cancellation.
  // Retain yesterday's last five minutes across the local midnight boundary.
  static mobileSlots(saved: number[], now: number): number[] | undefined {
    const day = new Date(now).setHours(0, 0, 0, 0);
    const cutoff = now - 300000;
    if (!Array.isArray(saved) || saved.some((t: number) => !Number.isSafeInteger(t) || t < 0 || t > now)) {
      return undefined;
    }
    const kept = saved.filter((t: number) => t >= day || t > cutoff);
    const daily = 30 * 1024 * 1024 / StartupBudget.mobileBytes;
    const rolling = 5 * 1024 * 1024 / StartupBudget.mobileBytes;
    if (kept.filter((t: number) => t >= day).length >= daily ||
      kept.filter((t: number) => t > cutoff).length >= rolling) { return undefined; }
    kept.push(now);
    return kept;
  }

  private spent: number[] = [];
  private amounts: number[] = [];
  private outcomes: boolean[] = [];
  private fast: number = 0;
  private slow: boolean = false;

  record(hit: boolean): void {
    this.outcomes.push(hit);
    if (this.outcomes.length > 8) { this.outcomes.shift(); }
  }

  speed(bytes: number, ms: number): void {
    const rate = bytes / Math.max(ms, 1);
    this.fast = rate > 2048 ? this.fast + 1 : 0;
    this.slow = rate < 384;
  }

  count(busy: boolean): number {
    const hits = this.outcomes.filter((v: boolean) => v).length;
    if (busy || this.slow || (this.outcomes.length >= 6 && hits === 0)) { return 1; }
    return this.fast >= 3 && hits >= 3 && hits * 2 >= this.outcomes.length ? 6 : 3;
  }

  // Reserve the full amount before dispatch, including cancelled downloads.
  reserve(bytes: number, now: number): boolean {
    while (this.spent.length && this.spent[0] <= now - 300000) {
      this.spent.shift();
      this.amounts.shift();
    }
    if (this.amounts.reduce((a: number, b: number) => a + b, 0) + bytes > 30 * 1024 * 1024) { return false; }
    this.spent.push(now);
    this.amounts.push(bytes);
    return true;
  }
}
