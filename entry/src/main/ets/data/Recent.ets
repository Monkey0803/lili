import { PreferenceStore } from './PreferenceStore';
import { UserPreferences } from './UserPreferences';
import { WatchHistory } from './WatchHistory';
import { RankStore } from './Feed';
import { StartupBudget } from './StartupCache';
import { HuiMaterialCapability } from 'harmony_ui';
import { preferences } from '@kit.ArkData';
import { EntryItem } from './LibraryEntry';
import { VideoInfo } from './Bili';

const OPTIONS: string[] = ['codec', 'quality', 'mobileQuality', 'rate', 'holdRate', 'startPlay', 'resume', 'showDm', 'showSub', 'watchLog', 'searchLog', 'suggest', 'episodeList',
  'segments', 'segments.minimum', 'segments.modes'];

export class Recent implements RankStore {
  private readonly storage: PreferenceStore = new PreferenceStore();
  private readonly history: WatchHistory = new WatchHistory(this.storage);
  private readonly options: UserPreferences = new UserPreferences(this.storage);

  private get store(): preferences.Preferences | undefined { return this.storage.store; }

  playbackQuality(uid: string, mobile: boolean, allowed: number[]): number {
    const quality = this.option(uid, 'quality', allowed, 0);
    return mobile ? this.option(uid, 'mobileQuality', allowed, quality) : quality;
  }

  async reserveMobilePrefix(): Promise<boolean> {
    if (!this.store) { return false; }
    try {
      const key = 'startup.mobileSlots';
      const saved = this.store.getSync(key, []) as number[];
      const slots = StartupBudget.mobileSlots(saved, Date.now());
      if (!slots) { return false; }
      // Update synchronously before awaiting durability so overlapping callers see the reservation.
      this.store.putSync(key, slots);
      await this.store.flush();
      return true;
    } catch (_) { return false; }
  }

  init(context: Context): void {
    try { this.storage.store = PreferenceStore.open(context); }
    catch (_) { return; }
  }

  readRank(rid: number): string {
    try { return this.store?.getSync('publicRank.' + rid, '') as string ?? ''; }
    catch (_) { return ''; }
  }

  saveRank(rid: number, data: string): void {
    this.storage.write('publicRank.' + rid, data);
  }

  autoHide(top: boolean): boolean {
    try { return this.store?.getSync(top ? 'appearance.hideTop' : 'appearance.hideBottom', true) !== false; }
    catch (_) { return true; }
  }

  async saveAutoHide(top: boolean, value: boolean): Promise<void> {
    try {
      if (!this.store) { throw new Error('外观设置不可用'); }
      this.store.putSync(top ? 'appearance.hideTop' : 'appearance.hideBottom', value);
      await this.store.flush();
    } catch (error) {
      console.error('Recent.saveAutoHide failed');
      throw error as Error;
    }
  }

  materialLevel(): string {
    try {
      const value = this.store?.getSync('appearance.materialLevel', 'adaptive');
      return typeof value === 'string' ? HuiMaterialCapability.normalizeLevel(value) : 'adaptive';
    } catch (_) { return 'adaptive'; }
  }

  materialEnabled(): boolean {
    try { return this.store?.getSync('appearance.materialEnabled', true) !== false; }
    catch (_) { return true; }
  }

  saveMaterialEnabled(enabled: boolean): Promise<void> {
    return this.saveMaterialPreference('appearance.materialEnabled', enabled, this.materialEnabled());
  }

  saveMaterialLevel(level: string): Promise<void> {
    return this.saveMaterialPreference('appearance.materialLevel', HuiMaterialCapability.normalizeLevel(level),
      this.materialLevel());
  }

  private async saveMaterialPreference(key: string, value: string | boolean, previous: string | boolean): Promise<void> {
    if (!this.store) { throw new Error('外观设置不可用'); }
    try {
      this.store.putSync(key, value);
      await this.store.flush();
    } catch (error) {
      // flush 失败后也要恢复 Preferences 的内存值，避免后续写入意外提交。
      try { this.store.putSync(key, previous); }
      catch (_) { console.error('Recent.materialPreference rollback failed'); }
      throw error as Error;
    }
  }

  blueTheme(): boolean {
    try { return this.store?.getSync('appearance.theme', 'rose') === 'blue'; }
    catch (_) { return false; }
  }

  wallpaper(): string { return this.options.wallpaper(); }

  wallpaperTransparency(): number { return this.options.wallpaperTransparency(); }

  saveWallpaper(transparency: number, name?: string): Promise<void> {
    return this.options.saveWallpaper(transparency, name);
  }

  async saveTheme(blue: boolean): Promise<void> {
    try {
      if (!this.store) { throw new Error('外观设置不可用'); }
      this.store.putSync('appearance.theme', blue ? 'blue' : 'rose');
      await this.store.flush();
    } catch (error) {
      console.error('Recent.saveTheme failed');
      throw error as Error;
    }
  }

  terms(uid: string): string[] {
    try { return JSON.parse(this.store?.getSync('terms.' + (uid || 'guest'), '[]') as string) as string[]; }
    catch (_) { return []; }
  }

  saveTerms(uid: string, terms: string[]): void {
    this.storage.write('terms.' + (uid || 'guest'), JSON.stringify(terms));
  }

  read(uid: string): EntryItem[] { return this.history.read(uid); }

  removeHistory(uid: string, id: string = ''): Promise<void> { return this.history.removeHistory(uid, id); }

  clearEpisodes(uid: string, seasonId: number, epId?: number): Promise<void> {
    if (!Number.isSafeInteger(seasonId) || seasonId <= 0 ||
      (epId !== undefined && (!Number.isSafeInteger(epId) || epId <= 0))) {
      return Promise.reject(new Error('剧集标识无效'));
    }
    return this.history.removeHistory(uid, epId === undefined ? '' : 'ep' + epId, seasonId);
  }

  episode(uid: string, seasonId: number, epId: number): EntryItem | undefined {
    return this.history.episode(uid, seasonId, epId);
  }

  episodes(uid: string, seasonId: number): EntryItem[] { return this.history.episodes(uid, seasonId); }

  playbackMode(uid: string, series: boolean): number { return this.options.playbackMode(uid, series); }

  saveMode(uid: string, series: boolean, mode: number): void { this.options.saveMode(uid, series, mode); }

  segmentModes(uid: string, defaults: number[]): number[] { return this.options.segmentModes(uid, defaults); }

  saveSegmentModes(uid: string, modes: number[]): void { this.options.saveSegmentModes(uid, modes); }

  option(uid: string, name: string, allowed: number[], fallback: number): number { return this.options.option(uid, name, allowed, fallback); }

  saveOption(uid: string, name: string, value: number): void { this.options.saveOption(uid, name, value); }

  setting(uid: string, name: string, fallback: boolean): boolean { return this.options.setting(uid, name, fallback); }

  setSetting(uid: string, name: string, value: boolean): void { this.options.setSetting(uid, name, value); }

  save(uid: string, video: VideoInfo, cid: number, position: number): void {
    if (this.setting(uid, 'watchLog', true)) { this.history.save(uid, video, cid, position); }
  }

  captionStyle(uid: string): string { return this.options.captionStyle(uid); }

  saveCaptionStyle(uid: string, value: string): void { this.options.saveCaptionStyle(uid, value); }

  danmaku(uid: string): string { return this.options.danmaku(uid); }

  saveDanmaku(uid: string, value: string): void { this.options.saveDanmaku(uid, value); }

  markers(uid: string): Map<number, number> {
    const result = new Map<number, number>();
    try {
      const rows = this.store?.getSync('updates.' + uid, []) as string[];
      rows?.forEach((row: string) => {
        const pair = row.split(':');
        result.set(Number(pair[0]), Number(pair[1]));
      });
    } catch (_) { console.warn('Lili updates unavailable'); }
    return result;
  }

  saveMarkers(uid: string, values: Map<number, number>): void {
    const rows: string[] = [];
    values.forEach((ep: number, id: number) => rows.push(id + ':' + ep));
    this.storage.write('updates.' + uid, rows);
  }

  clear(uid: string): void {
    try {
      this.store?.deleteSync(uid || 'guest');
      OPTIONS.forEach((key: string) => this.store?.deleteSync(key + '.' + (uid || 'guest')));
      this.store?.deleteSync('captions.' + (uid || 'guest'));
      this.store?.deleteSync('dm.' + (uid || 'guest'));
      this.store?.deleteSync('updates.' + uid);
      this.store?.deleteSync('seriesMode.' + (uid || 'guest'));
      this.store?.deleteSync('mode.' + (uid || 'guest'));
      this.store?.deleteSync('auto.' + (uid || 'guest'));
      this.store?.deleteSync('skip.' + (uid || 'guest'));
      this.store?.deleteSync('terms.' + (uid || 'guest'));
      const owner = 'segments.contributor.' + (uid || 'guest');
      const preferencesStore = this.store;
      if (preferencesStore) {
        const hasContributor = !!preferencesStore.getSync(owner, '');
        const suffix = '.' + (uid || 'guest');
        const keys = Object.keys(preferencesStore.getAllSync());
        this.history.clearAccountEpisodes(uid, keys);
        keys.forEach((key: string) => {
          if ((hasContributor && (key === owner || key.startsWith(owner + '.'))) ||
            (key.startsWith('watchRatio.') && key.endsWith(suffix))) { preferencesStore.deleteSync(key); }
        });
      }
    } catch (_) { console.warn('Lili history clear failed'); }
    this.store?.flush().catch(() => console.warn('Lili history clear failed'));
  }
}
