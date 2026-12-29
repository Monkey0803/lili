import { requestApi, heatData, storyboardIndex } from '../data/Transport';
import { coverUrl } from '../data/CoverUrl';

export function parsePosition(input: string, duration: number): number {
  const value = input.trim().replace(/：/g, ':');
  if (!/^\d{1,7}(:[0-5]?\d){0,2}$/.test(value)) { return -1; }
  let seconds = 0;
  value.split(':').forEach((field: string) => { seconds = seconds * 60 + Number(field); });
  return duration > 0 && seconds * 1000 <= duration ? seconds * 1000 : -1;
}

export interface Played { start: number; end: number }
export class PlayedRanges {
  rows: Played[] = [];
  private previous: number = -1;
  private stamp: number = 0;

  sample(ms: number, playing: boolean, rate: number, now: number): boolean {
    const start = this.previous;
    const elapsed = now - this.stamp;
    this.previous = playing ? ms : -1;
    this.stamp = now;
    if (!playing || start < 0 || ms <= start || ms - start > elapsed * rate + 500) { return false; }
    let left = 0;
    while (left < this.rows.length && this.rows[left].end < start) { left++; }
    let right = left;
    let a = start;
    let b = ms;
    while (right < this.rows.length && this.rows[right].start <= b) {
      a = Math.min(a, this.rows[right].start);
      b = Math.max(b, this.rows[right].end);
      right++;
    }
    this.rows.splice(left, right - left, { start: a, end: b });
    return true;
  }
}

interface Shot {
  image: string[];
  pvdata: string;
  img_x_len: number;
  img_y_len: number;
  img_x_size: number;
  img_y_size: number;
}
interface ShotResponse { data?: Shot }
interface Heat { step_sec?: number; events?: Record<string, number[]> }
interface Params { data: Heat }
interface HeatModule { name?: string; params: Params }
interface ResponseHeat extends Heat { modules?: HeatModule[] }

export function heatSamples(raw: string, duration: number): number[] {
  const response = JSON.parse(raw) as ResponseHeat;
  const list = response.modules ?? [];
  const block = list.find((m: HeatModule) => m.name === 'pbp' || (!m.name && list.length === 1));
  const heat: Heat = block?.params?.data ?? response;
  const values = heat.events?.['default'] ?? [];
  const step = (heat.step_sec ?? 0) * 1000;
  if (values.length < 2 || values.length > 4096 || !(step > 0 && duration > 0)) { return []; }
  const peak = Math.max(...values);
  if (!(peak > 0)) { return []; }
  const bins: number[] = new Array<number>(96).fill(0);
  values.forEach((v: number, i: number) => {
    const begin = Math.floor(i * step * bins.length / duration);
    const end = Math.min(bins.length, Math.ceil((i + 1) * step * bins.length / duration));
    for (let j = begin; j < end; j++) { bins[j] = Math.max(bins[j], v / peak); }
  });
  return bins;
}

export class Storyboard {
  times: number[] = [];
  urls: string[] = [];
  cols: number = 1;
  rows: number = 1;
  height: number = 72;

  frame(ms: number): number {
    let l = 0;
    let h = this.times.length;
    while (l < h) {
      const mid = (l + h) >> 1;
      if (this.times[mid] * 1000 <= ms) { l = mid + 1; } else { h = mid; }
    }
    return Math.max(0, l - 1);
  }

  sheet(ms: number): string {
    return this.urls[Math.floor(this.frame(ms) / (this.cols * this.rows))] ?? '';
  }

  async load(cid: number, bvid: string): Promise<Storyboard> {
    const response = await requestApi('player/videoshot?cid=' + cid + '&bvid=' + encodeURIComponent(bvid));
    const data = (JSON.parse(String(response.result)) as ShotResponse).data;
    if (!data || !data.image?.length || data.image.length > 128 || !data.pvdata) { return this; }
    this.cols = data.img_x_len;
    this.rows = data.img_y_len;
    if (!(this.cols >= 1 && this.cols <= 20 && this.rows >= 1 && this.rows <= 20 &&
      data.img_x_size > 0 && data.img_y_size > 0)) { return this; }
    this.height = Math.min(96, Math.round(128 * data.img_y_size / data.img_x_size));
    this.urls = data.image.map((u: string) => coverUrl(u)).map((u: string) =>
      /^https:\/\/[a-z0-9.-]+\.hdslb\.com\//i.test(u) ? u : '');
    const bytes = new DataView(await storyboardIndex(coverUrl(data.pvdata)));
    const max = Math.min(bytes.byteLength / 2 - 1, this.urls.length * this.cols * this.rows);
    for (let i = 1; i <= max; i++) {
      const sec = bytes.getUint16(2 * i);
      if (sec < this.times[this.times.length - 1]) { this.times = []; break; }
      this.times.push(sec);
    }
    return this;
  }
}

@Observed
export class Timeline {
  board: Storyboard = new Storyboard();
  heat: number[] = [];
  watched: Played[] = [];
  private ranges: PlayedRanges = new PlayedRanges();
  private loaded: boolean = false;
  private next: number = 0;

  update(aid: number, cid: number, bvid: string, duration: number, ms: number, playing: boolean, rate: number): void {
    const now = Date.now();
    if (now < this.next) { return; }
    this.next = now + 1000;
    if (this.ranges.sample(ms, playing, rate, now)) { this.watched = this.ranges.rows.slice(); }
    if (this.loaded || !cid || !bvid || !duration) { return; }
    this.loaded = true;
    new Storyboard().load(cid, bvid).then((b: Storyboard) => { this.board = b; }).catch(() => {});
    heatData(aid, cid, bvid).then((s: string) => { this.heat = heatSamples(s, duration); }).catch(() => {});
  }
}
