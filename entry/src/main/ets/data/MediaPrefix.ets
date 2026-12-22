import { connection, http } from '@kit.NetworkKit';
import { AGENT, REFERER } from './Transport';
import { StartupBudget } from './StartupCache';

interface Fragment {
  data: ArrayBuffer;
  total: number;
  time: number;
}

export function routeId(): number {
  try { return connection.getDefaultNetSync().netId; } catch (_) { return -1; }
}

export class PrefixRoute {
  readonly id: number;
  readonly mobile: boolean;
  readonly limited: boolean;

  constructor(id: number, mobile: boolean, limited: boolean) {
    this.id = id;
    this.mobile = mobile;
    this.limited = limited;
  }

  matches(other: PrefixRoute | undefined): boolean {
    return !!other && other.id === this.id && other.mobile === this.mobile && other.limited === this.limited;
  }
}

export function prefixRoute(): PrefixRoute | undefined {
  try {
    const net = connection.getDefaultNetSync();
    const caps = connection.getNetCapabilitiesSync(net);
    const mobile = caps.bearerTypes.includes(connection.NetBearType.BEARER_CELLULAR);
    const wifi = caps.bearerTypes.includes(connection.NetBearType.BEARER_WIFI);
    if (net.netId <= 0 || mobile === wifi) { return undefined; }
    return new PrefixRoute(net.netId, mobile, mobile || connection.isDefaultNetMeteredSync());
  } catch (_) { return undefined; }
}

export function isMediaUrl(url: string): boolean {
  return /^https:\/\/[a-z0-9.-]+\.bilivideo\.(com|cn)(:8082)?\//i.test(url);
}

// Verify the target rendition before AVPlayer abandons its working track.
// Never send an account cookie or forward redirects to a different origin.
export async function readableTrack(url: string): Promise<boolean> {
  if (!isMediaUrl(url) && !/^http:\/\/127\.0\.0\.1:\d+\/\d+\.mpd\/hd$/.test(url)) { return false; }
  const client = http.createHttp();
  try {
    const result = await client.request(url, {
      header: { 'Range': 'bytes=0-1023' }, maxLimit: 1024, usingCache: false, maxRedirects: 0,
      connectTimeout: 1500, readTimeout: 1500, expectDataType: http.HttpDataType.ARRAY_BUFFER
    });
    return result.responseCode === 206 && (result.result as ArrayBuffer).byteLength === 1024;
  } catch (_) { return false; } finally { client.destroy(); }
}

class MediaPrefix {
  budget: StartupBudget = new StartupBudget();
  private items: Map<string, Fragment> = new Map<string, Fragment>();
  private active?: http.HttpRequest;
  private expiry: number = -1;

  cancel(): void {
    const pending = this.active;
    this.active = undefined;
    pending?.destroy();
  }

  clear(): void {
    this.cancel();
    clearTimeout(this.expiry);
    this.items.clear();
  }

  take(url: string): Fragment | undefined {
    const item = this.items.get(url);
    this.items.delete(url);
    return item && Date.now() - item.time < 20000 ? item : undefined;
  }

  async load(url: string, bytes: number, route: PrefixRoute, reserve: () => Promise<boolean>,
    current: () => boolean): Promise<void> {
    if (this.active || !route.matches(prefixRoute()) || !isMediaUrl(url)) { return; }
    if (route.limited) { bytes = Math.min(StartupBudget.mobileBytes, bytes); }
    if (this.items.has(url)) { return; }
    if (route.mobile) {
      if (!await reserve() || !current() || !route.matches(prefixRoute()) || this.active) { return; }
    } else if (!this.budget.reserve(bytes, Date.now())) { return; }
    const start = Date.now();
    const client = http.createHttp();
    this.active = client;
    try {
      const result = await client.request(url, {
        header: { 'User-Agent': AGENT, 'Referer': REFERER, 'Range': 'bytes=0-' + (bytes - 1) },
        maxLimit: bytes, usingCache: false, maxRedirects: 0, connectTimeout: 2000, readTimeout: 3000,
        expectDataType: http.HttpDataType.ARRAY_BUFFER
      });
      if (this.active !== client || result.responseCode !== 206 || !route.matches(prefixRoute())) { return; }
      const headers = result.header as Record<string, string>;
      const range = /^bytes 0-(\d+)\/(\d+)$/.exec(headers['content-range'] || headers['Content-Range'] || '');
      const data = result.result as ArrayBuffer;
      if (!range || Number(range[1]) + 1 !== data.byteLength || data.byteLength > bytes || Number(range[2]) < data.byteLength) { return; }
      if (!route.mobile) { this.budget.speed(data.byteLength, Date.now() - start); }
      this.items.set(url, { data: data, total: Number(range[2]), time: Date.now() });
      if (this.items.size > 6) { this.items.delete(Array.from(this.items.keys())[0]); }
      clearTimeout(this.expiry);
      this.expiry = setTimeout(() => this.items.clear(), 20000);
      console.info('Lili prefix bytes=' + data.byteLength);
    } catch (_) {
      if (!route.mobile && this.active === client) { this.budget.speed(0, 1); }
    } finally {
      if (this.active === client) { this.active = undefined; client.destroy(); }
    }
  }
}

export const mediaPrefix = new MediaPrefix();
