import { RankStore } from '../data/Feed';
import { StartupBudget } from '../data/StartupCache';
import { HuiMaterialCapability, HuiAppearance, HuiModeStore } from 'harmony_ui';
import { preferences } from '@kit.ArkData';
import { EntryItem, merge } from './Library';
import { Part, VideoInfo } from '../data/Bili';

const OPTIONS: string[] = ['codec', 'quality', 'rate', 'startPlay', 'resume', 'showDm', 'showSub', 'watchLog', 'searchLog', 'suggest', 'episodeList',
  'segments', 'segments.minimum', 'segments.modes'];

export class Recent implements RankStore {
  private static readonly storeName: string = 'lili_recent';

  static appearance(context: Context): HuiModeStore {
    return HuiAppearance.preference((): preferences.Preferences =>
      preferences.getPreferencesSync(context, { name: Recent.storeName }));
  }

  private store?: preferences.Preferences;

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
    try { this.store = preferences.getPreferencesSync(context, { name: Recent.storeName }); }
    catch (_) { console.warn('Lili history unavailable'); }
  }

  readRank(rid: number): string {
    try { return this.store?.getSync('publicRank.' + rid, '') as string ?? ''; }
    catch (_) { return ''; }
  }

  saveRank(rid: number, data: string): void {
    this.write('publicRank.' + rid, data);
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
    this.write('terms.' + (uid || 'guest'), JSON.stringify(terms));
  }

  read(uid: string): EntryItem[] {
    try {
      const rows = JSON.parse(this.store?.getSync(uid || 'guest', '[]') as string) as EntryItem[];
      if (!Array.isArray(rows)) { return []; }
      return rows.filter((v: EntryItem) => !!v && typeof v.id === 'string' &&
        Number.isSafeInteger(v.cid) && v.cid >= 0 && Number.isFinite(v.progress));
    } catch (_) { return []; }
  }

  async removeHistory(uid: string, id: string = ''): Promise<void> {
    try {
      if (!this.store) { throw new Error('本机历史不可用'); }
      const rows = id ? this.read(uid).filter((v: EntryItem) => v.id !== id) : [];
      this.store.putSync(uid || 'guest', JSON.stringify(rows));
      await this.store.flush();
    } catch (error) {
      console.error('Recent.removeHistory failed');
      throw error as Error;
    }
  }

  episodes(uid: string, seasonId: number): EntryItem[] {
    return this.read(uid).filter((v: EntryItem) => v.seasonId === seasonId);
  }

  playbackMode(uid: string, series: boolean): number {
    const fallback = series && this.setting(uid, 'auto', true) ? 1 : 0;
    try { return this.store?.getSync((series ? 'seriesMode.' : 'mode.') + (uid || 'guest'), fallback) as number ?? fallback; }
    catch (_) { return fallback; }
  }

  saveMode(uid: string, series: boolean, mode: number): void {
    this.write((series ? 'seriesMode.' : 'mode.') + (uid || 'guest'), mode);
  }

  segmentModes(uid: string, defaults: number[]): number[] {
    try {
      const data = this.store?.getSync('segments.modes.' + (uid || 'guest'), '');
      if (typeof data === 'string' && data.length === defaults.length && /^[0-4]+$/.test(data)) {
        return data.split('').map((value: string) => Number(value));
      }
    } catch (_) { return defaults; }
    return defaults;
  }

  saveSegmentModes(uid: string, modes: number[]): void {
    this.write('segments.modes.' + (uid || 'guest'), modes.join(''));
  }

  option(uid: string, name: string, allowed: number[], fallback: number): number {
    try {
      const value = this.store?.getSync(name + '.' + (uid || 'guest'), fallback) as number;
      return allowed.includes(value) ? value : fallback;
    } catch (_) { return fallback; }
  }

  saveOption(uid: string, name: string, value: number): void {
    this.write(name + '.' + (uid || 'guest'), value);
  }

  setting(uid: string, name: string, fallback: boolean): boolean {
    try { return this.store?.getSync(name + '.' + (uid || 'guest'), fallback) as boolean ?? fallback; }
    catch (_) { return fallback; }
  }

  setSetting(uid: string, name: string, value: boolean): void {
    this.write(name + '.' + (uid || 'guest'), value);
  }

  save(uid: string, video: VideoInfo, cid: number, position: number): void {
    if (!this.setting(uid, 'watchLog', true)) { return; }
    const item = new EntryItem(video.bvid, video.title.slice(0, 120), video.pic, video.author, video.aid,
      cid, position, Math.floor(Date.now() / 1000));
    if (video.seasonId) {
      const part = video.parts.find((v: Part) => v.cid === cid);
      if (!part?.epId) { return; }
      item.id = 'ep' + part.epId;
      item.seasonId = video.seasonId;
      item.epId = part.epId;
      item.note = part.part.slice(0, 80);
      item.aid = part.aid ?? 0;
    }
    const rows = merge([item], this.read(uid)).slice(0, 30);
    this.write(uid || 'guest', JSON.stringify(rows));
  }

  captionStyle(uid: string): string {
    try { return this.store?.getSync('captions.' + (uid || 'guest'), '') as string || ''; }
    catch (_) { return ''; }
  }

  saveCaptionStyle(uid: string, value: string): void {
    this.write('captions.' + (uid || 'guest'), value);
  }

  danmaku(uid: string): string {
    try { return this.store?.getSync('dm.' + (uid || 'guest'), '') as string || ''; }
    catch (_) { return ''; }
  }

  saveDanmaku(uid: string, value: string): void {
    this.write('dm.' + (uid || 'guest'), value);
  }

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
    this.write('updates.' + uid, rows);
  }

  private write(key: string, data: string | string[] | boolean | number): void {
    try {
      this.store?.putSync(key, data);
      this.store?.flush().catch(() => console.warn('Lili history flush failed'));
    } catch (_) { console.warn('Lili history save failed'); }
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
    } catch (_) { console.warn('Lili history clear failed'); }
    this.store?.flush().catch(() => console.warn('Lili history clear failed'));
  }
}
