export interface Interval { start: number; end: number }
export interface Credits { op?: Interval; ed?: Interval }

export function inRange(range: Interval | undefined, ms: number, duration: number): boolean {
  return !!range && range.start >= 0 && range.start * 1000 <= ms && ms < range.end * 1000 &&
    range.end * 1000 <= duration;
}

export function nextEpisode(index: number, size: number, enabled: boolean, preview: boolean): boolean {
  return enabled && !preview && index + 1 < size;
}
