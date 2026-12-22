import { PreferenceStore } from './PreferenceStore';
import { EntryItem, merge } from './LibraryEntry';
import { Part, VideoInfo } from './Bili';

export class WatchHistory {
  private readonly storage: PreferenceStore;

  constructor(storage: PreferenceStore) { this.storage = storage; }

  read(uid: string): EntryItem[] {
    try {
      const rows = JSON.parse(this.storage.store?.getSync(uid || 'guest', '[]') as string) as EntryItem[];
      if (!Array.isArray(rows)) { return []; }
      return rows.filter((v: EntryItem) => !!v && typeof v.id === 'string' &&
        Number.isSafeInteger(v.cid) && v.cid >= 0 && Number.isFinite(v.progress));
    } catch (_) { return []; }
  }

  async removeHistory(uid: string, id: string = ''): Promise<void> {
    try {
      if (!this.storage.store) { throw new Error('本机历史不可用'); }
      const rows = id ? this.read(uid).filter((v: EntryItem) => v.id !== id) : [];
      this.storage.store.putSync(uid || 'guest', JSON.stringify(rows));
      await this.storage.store.flush();
    } catch (error) {
      console.error('Recent.removeHistory failed');
      throw error as Error;
    }
  }

  episodes(uid: string, seasonId: number): EntryItem[] {
    return this.read(uid).filter((v: EntryItem) => v.seasonId === seasonId);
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
    const rows = merge([item], this.read(uid)).slice(0, 30);
    this.storage.write(uid || 'guest', JSON.stringify(rows));
  }
}
