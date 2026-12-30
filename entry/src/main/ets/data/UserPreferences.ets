import { PreferenceStore } from './PreferenceStore';

export const DEFAULT_WALLPAPER_TRANSPARENCY: number = 82;
const TRANSPARENCY_KEY: string = 'appearance.wallpaperTransparency';

export function normalizeTransparency(value: number): number {
  return Number.isFinite(value) && value >= 0 && value <= 100 ? Math.round(value) : DEFAULT_WALLPAPER_TRANSPARENCY;
}

export class UserPreferences {
  private readonly storage: PreferenceStore;

  constructor(storage: PreferenceStore) { this.storage = storage; }

  wallpaper(): string {
    try {
      const name = this.storage.store?.getSync('appearance.wallpaper', '');
      return typeof name === 'string' && /^wallpaper-[0-9a-f-]{36}\.jpg$/i.test(name) ? name : '';
    } catch (_) { return ''; }
  }

  wallpaperTransparency(): number {
    try {
      const value = this.storage.store?.getSync(TRANSPARENCY_KEY, DEFAULT_WALLPAPER_TRANSPARENCY);
      if (typeof value === 'number') { return normalizeTransparency(value); }
    } catch (_) { /* Use the default for unavailable preferences. */ }
    return DEFAULT_WALLPAPER_TRANSPARENCY;
  }

  async saveWallpaper(transparency: number, name?: string): Promise<void> {
    const store = this.storage.store;
    if (!store) { throw new Error('外观设置不可用'); }
    const previous = this.wallpaper();
    const previousTransparency = this.wallpaperTransparency();
    try {
      if (name !== undefined) { store.putSync('appearance.wallpaper', name); }
      store.putSync(TRANSPARENCY_KEY, normalizeTransparency(transparency));
      await store.flush();
    } catch (_) {
      if (name !== undefined) { store.putSync('appearance.wallpaper', previous); }
      store.putSync(TRANSPARENCY_KEY, previousTransparency);
      throw new Error('壁纸未保存');
    }
  }

  playbackMode(uid: string, series: boolean): number {
    const fallback = series && this.setting(uid, 'auto', true) ? 1 : 0;
    try { return this.storage.store?.getSync((series ? 'seriesMode.' : 'mode.') + (uid || 'guest'), fallback) as number ?? fallback; }
    catch (_) { return fallback; }
  }

  saveMode(uid: string, series: boolean, mode: number): void {
    this.storage.write((series ? 'seriesMode.' : 'mode.') + (uid || 'guest'), mode);
  }

  segmentModes(uid: string, defaults: number[]): number[] {
    try {
      const data = this.storage.store?.getSync('segments.modes.' + (uid || 'guest'), '');
      if (typeof data === 'string' && data.length === defaults.length && /^[0-4]+$/.test(data)) {
        return data.split('').map((value: string) => Number(value));
      }
    } catch (_) { return defaults; }
    return defaults;
  }

  saveSegmentModes(uid: string, modes: number[]): void {
    this.storage.write('segments.modes.' + (uid || 'guest'), modes.join(''));
  }

  option(uid: string, name: string, allowed: number[], fallback: number): number {
    try {
      const value = this.storage.store?.getSync(name + '.' + (uid || 'guest'), fallback) as number;
      return allowed.includes(value) ? value : fallback;
    } catch (_) { return fallback; }
  }

  saveOption(uid: string, name: string, value: number): void {
    this.storage.write(name + '.' + (uid || 'guest'), value);
  }

  setting(uid: string, name: string, fallback: boolean): boolean {
    try { return this.storage.store?.getSync(name + '.' + (uid || 'guest'), fallback) as boolean ?? fallback; }
    catch (_) { return fallback; }
  }

  setSetting(uid: string, name: string, value: boolean): void {
    this.storage.write(name + '.' + (uid || 'guest'), value);
  }

  captionStyle(uid: string): string {
    try { return this.storage.store?.getSync('captions.' + (uid || 'guest'), '') as string || ''; }
    catch (_) { return ''; }
  }

  saveCaptionStyle(uid: string, value: string): void {
    this.storage.write('captions.' + (uid || 'guest'), value);
  }

  danmaku(uid: string): string {
    try { return this.storage.store?.getSync('dm.' + (uid || 'guest'), '') as string || ''; }
    catch (_) { return ''; }
  }

  saveDanmaku(uid: string, value: string): void {
    this.storage.write('dm.' + (uid || 'guest'), value);
  }
}
