import { preferences } from '@kit.ArkData';
import { PreferenceStore } from './PreferenceStore';
import { EntryItem, merge } from './LibraryEntry';
import { Part, VideoInfo } from './Bili';

const RECENT_LIMIT: number = 30;

function episodePrefix(uid: string, seasonId: number = 0): string {
  return 'episode.' + (uid || 'guest') + '.' + (seasonId ? seasonId + '.' : '');
}

function validEpisode(row: EntryItem): boolean {
  return !!row && Number.isSafeInteger(row.seasonId) && row.seasonId > 0 &&
    Number.isSafeInteger(row.epId) && row.epId > 0 && row.id === 'ep' + row.epId &&
    Number.isSafeInteger(row.cid) && row.cid > 0 && Number.isFinite(row.viewed) &&
    Number.isFinite(row.progress) && (row.progress === -1 || row.progress > 0);
}

function episodeKey(uid: string, row: EntryItem): string {
  return episodePrefix(uid, row.seasonId) + row.id;
}

// Share keys, never progress values, across Recent instances using the same preferences.
class EpisodeIndex {
  private static readonly stores: WeakMap<preferences.Preferences, EpisodeIndex> = new WeakMap();
  private readonly seasons: Map<string, Set<string>> = new Map();

  static keys(store: preferences.Preferences, prefix: string): Set<string> {
    let index = EpisodeIndex.stores.get(store);
    if (!index) {
      index = new EpisodeIndex();
      for (const key of Object.keys(store.getAllSync())) {
        if (key.startsWith('episode.')) { index.add(key); }
      }
      EpisodeIndex.stores.set(store, index);
    }
    return index.seasons.get(prefix) ?? new Set<string>();
  }

  private add(key: string): void {
    const prefix = key.slice(0, key.lastIndexOf('.') + 1);
    let keys = this.seasons.get(prefix);
    if (!keys) {
      keys = new Set<string>();
      this.seasons.set(prefix, keys);
    }
    keys.add(key);
  }

  static put(store: preferences.Preferences, key: string, value: string): void {
    store.putSync(key, value);
    EpisodeIndex.stores.get(store)?.add(key);
  }

  static remove(store: preferences.Preferences, key: string): void {
    store.deleteSync(key);
    const index = EpisodeIndex.stores.get(store);
    const prefix = key.slice(0, key.lastIndexOf('.') + 1);
    const keys = index?.seasons.get(prefix);
    if (keys && keys.delete(key) && !keys.size) { index?.seasons.delete(prefix); }
  }
}

export class WatchHistory {
  private migrated: Set<string> = new Set<string>();
  private lastSave: number = 0;
  private readonly storage: PreferenceStore;

  constructor(storage: PreferenceStore) { this.storage = storage; }

  read(uid: string): EntryItem[] {
    return this.storedRows(uid).slice(0, RECENT_LIMIT);
  }

  // Rows beyond the visible limit are retained only while an import is interrupted.
  private storedRows(uid: string): EntryItem[] {
    try {
      const rows = JSON.parse(this.storage.store?.getSync(uid || 'guest', '[]') as string) as EntryItem[];
      if (!Array.isArray(rows)) { return []; }
      return rows.filter((v: EntryItem) => !!v && typeof v.id === 'string' &&
        Number.isSafeInteger(v.cid) && v.cid >= 0 && Number.isFinite(v.progress));
    } catch (_) { return []; }
  }

  // Import before the first eviction. Only fill missing keys, so an interrupted import is repeatable.
  private migrate(uid: string, rows: EntryItem[]): boolean {
    const store = this.storage.store;
    if (!store || this.migrated.has(uid)) { return true; }
    let changed = false;
    try {
      for (const row of rows) {
        if (!validEpisode(row)) { continue; }
        const key = episodeKey(uid, row);
        if (!store.getSync(key, '')) {
          EpisodeIndex.put(store, key, JSON.stringify(row));
          changed = true;
        }
      }
      if (!changed) { this.migrated.add(uid); return true; }
      store.flush().then(() => { this.migrated.add(uid); })
        .catch(() => { console.warn('Episode history migration will retry'); });
      return true;
    } catch (_) {
      console.warn('Episode history migration will retry');
      return false;
    }
  }

  private decode(uid: string, key: string, raw: string): EntryItem | undefined {
    if (!raw) { return undefined; }
    try {
      const row = JSON.parse(raw) as EntryItem;
      if (validEpisode(row) && episodeKey(uid, row) === key) { return row; }
    } catch (_) { console.warn('Invalid episode history'); }
    return undefined;
  }

  episode(uid: string, seasonId: number, epId: number): EntryItem | undefined {
    const key = episodePrefix(uid, seasonId) + 'ep' + epId;
    const rows = this.storedRows(uid);
    try {
      this.migrate(uid, rows);
      const row = this.decode(uid, key, this.storage.store?.getSync(key, '') as string);
      if (row) { return row; }
    } catch (_) { console.warn('Episode history unavailable'); }
    return rows.find((v: EntryItem) => validEpisode(v) && v.seasonId === seasonId && v.epId === epId);
  }

  episodes(uid: string, seasonId: number): EntryItem[] {
    const rows = this.storedRows(uid);
    const saved = new Map<number, EntryItem>();
    const prefix = episodePrefix(uid, seasonId);
    try {
      this.migrate(uid, rows);
      const store = this.storage.store;
      if (store) {
        for (const key of EpisodeIndex.keys(store, prefix)) {
          const row = this.decode(uid, key, store.getSync(key, '') as string);
          if (row) { saved.set(row.epId, row); }
        }
      }
    } catch (_) { console.warn('Episode lookup fell back to recent history'); }
    for (const row of rows) {
      if (row.seasonId === seasonId && validEpisode(row) && !saved.has(row.epId)) { saved.set(row.epId, row); }
    }
    return Array.from(saved.values()).sort((a: EntryItem, b: EntryItem) => b.viewed - a.viewed);
  }

  clearAccountEpisodes(uid: string, keys: string[]): void {
    const store = this.storage.store;
    if (!store) { return; }
    const prefix = episodePrefix(uid);
    for (const key of keys) {
      if (key.startsWith(prefix)) { EpisodeIndex.remove(store, key); }
    }
    this.migrated.delete(uid);
  }

  async removeHistory(uid: string, id: string = '', seasonId: number = 0): Promise<void> {
    const store = this.storage.store;
    if (!store) { throw new Error('本机历史不可用'); }
    const owner = uid || 'guest';
    const prefix = episodePrefix(uid, seasonId);
    const removed = new Map<string, string>();
    let before: string = '';
    let after: string = '';
    try {
      before = store.getSync(owner, '[]') as string;
      const rows = JSON.parse(before) as EntryItem[];
      after = !seasonId && !id ? '[]' : JSON.stringify(rows.filter((v: EntryItem) => !!v &&
        ((seasonId > 0 && v.seasonId !== seasonId) || (!!id && v.id !== id))));
      if (!id || /^ep[0-9]+$/.test(id)) {
        const keys = seasonId ? Array.from(EpisodeIndex.keys(store, prefix)) : Object.keys(store.getAllSync());
        for (const key of keys) {
          if (key.startsWith(prefix) && (!id || key.endsWith('.' + id))) {
            removed.set(key, store.getSync(key, '') as string);
          }
        }
      }
      store.putSync(owner, after);
      for (const key of removed.keys()) { EpisodeIndex.remove(store, key); }
      await store.flush();
    } catch (_) {
      // Do not undo a subsequent save or account removal while the flush was pending.
      try {
        if (after && store.getSync(owner, '') === after) {
          store.putSync(owner, before);
          removed.forEach((value: string, key: string) => {
            if (!store.getSync(key, '')) { EpisodeIndex.put(store, key, value); }
          });
        }
      } catch (_) { console.warn('Could not restore local progress after failed deletion'); }
      throw new Error('本机进度清除失败');
    }
  }

  save(uid: string, video: VideoInfo, cid: number, position: number): void {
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
    const recent = this.storedRows(uid);
    const imported = this.migrate(uid, recent);
    try {
      if (video.seasonId) {
        if (!validEpisode(item)) { return; }
        // Keep rapid consecutive episode changes ordered even within a single second.
        this.lastSave = Math.max(Date.now(), this.lastSave + 1);
        item.viewed = this.lastSave / 1000;
        const store = this.storage.store;
        if (store) { EpisodeIndex.put(store, episodeKey(uid, item), JSON.stringify(item)); }
      }
      const merged = merge([item], recent);
      const visible = merged.slice(0, RECENT_LIMIT);
      const rows = imported ? visible : visible.concat(merged.slice(RECENT_LIMIT).filter(validEpisode));
      this.storage.write(uid || 'guest', JSON.stringify(rows));
    } catch (_) { console.warn('Episode history save failed'); }
  }
}
