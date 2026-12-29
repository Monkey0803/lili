// All durations here are media milliseconds, not wall-clock seconds.
export const RESERVE_MIN: number = 60000;
export const RESERVE_MAX: number = 120000;

interface DiskTrack { disk?: number[] }
interface DiskRanges { a?: DiskTrack; v?: DiskTrack; hd?: DiskTrack }

export class PlaybackBuffer {
  // Drop supplementary reads for the rest of a session after memory pressure.
  static pressure: number = 0;
  private generation: number = PlaybackBuffer.pressure;

  static ahead(nativeMs: number, position: number, low: boolean, stats: string): number {
    if (!stats || !Number.isFinite(nativeMs) || nativeMs < 0) { return nativeMs; }
    const tracks = JSON.parse(stats) as DiskRanges;
    const video = (low ? tracks.v : tracks.hd)?.disk;
    const audio = tracks.a?.disk;
    if (!video || !audio || Math.max(video[0], audio[0]) > position + nativeMs) { return nativeMs; }
    return Math.max(nativeMs, Math.min(video[1], audio[1]) - position);
  }

  private previous: number = -1;
  private declining: number = 0;
  private recovering: number = 0;
  private waitingSince: number = -1;
  private waits: number = 0;
  private waited: number = 0;
  private interrupted: number = -1;
  private reopenCount: number = 0;
  private reopenMs: number = 0;
  private peak: number = -1;
  private samples: number = 0;
  private peakCombined: number = -1;
  target: number = 0;
  direction: number = 0;

  resetTrend(): void {
    this.previous = -1;
    this.declining = 0;
    this.recovering = 0;
    this.target = 0;
    this.direction = 0;
  }

  wait(busy: boolean, now: number): void {
    if (busy && this.waitingSince < 0) {
      this.waitingSince = now;
      this.waits++;
    } else if (!busy && this.waitingSince >= 0) {
      this.waited += Math.max(0, now - this.waitingSince);
      this.waitingSince = -1;
    }
  }

  recovery(start: boolean, now: number): void {
    if (start && this.interrupted < 0) {
      this.interrupted = now;
      this.reopenCount++;
    } else if (!start && this.interrupted >= 0) {
      this.reopenMs += Math.max(0, now - this.interrupted);
      this.interrupted = -1;
    }
  }

  summary(): string {
    return 'stalls=' + this.waits + ' waitMs=' + this.waited + ' peakNativeMs=' + this.peak +
      ' recoveries=' + this.reopenCount + ' recoveryMs=' + this.reopenMs +
      ' peakCombinedMs=' + this.peakCombined + ' samples=' + this.samples;
  }

  sample(nativeMs: number, remaining: number, rate: number, speed: number, current: number, high: number,
    ms: number = nativeMs): void {
    this.direction = 0;
    if (!Number.isFinite(ms) || ms < 0 || remaining <= 0) { this.resetTrend(); return; }
    this.peak = Math.max(this.peak, nativeMs);
    this.peakCombined = Math.max(this.peakCombined, ms);
    this.samples++;
    const falling = this.previous >= 0 && ms < this.previous;
    const growing = this.previous >= 0 && ms > this.previous;
    this.previous = ms;
    // A full native buffer can have zero download speed. Only supplement it
    // when there is playable headroom and we are not competing with a stall.
    const ample = current > 0 && speed > current * rate;
    const limit = ample || growing || ms >= RESERVE_MIN ? RESERVE_MAX : RESERVE_MIN;
    // The emulator reports a 14-16s native plateau even with ample throughput.
    // Use the existing stall horizon as the minimum safety margin.
    this.target = this.generation === PlaybackBuffer.pressure && ms / rate > 10000 && !falling &&
      ms < limit ? Math.min(limit, remaining) : 0;
    if (remaining <= ms) { this.target = 0; return; }
    this.declining = falling ? this.declining + 1 : 0;
    // A stale download-rate sample can survive an outage. Require actual
    // buffer growth or a sustained full reserve before promoting again.
    const ready = ms >= RESERVE_MIN || (ms / rate > 10000 && growing && speed > high * rate);
    this.recovering = !falling && ready ? this.recovering + 1 : 0;
    // Use the existing watchdog's 10s stall horizon and stable-play sample count.
    if (this.declining >= 3 && ms / rate <= 10000) { this.direction = -1; }
    if (this.recovering >= 5) { this.direction = 1; }
  }
}
