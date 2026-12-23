import { Pagination } from '../ui/Pagination';
import { isFollowList, Poster, posters } from './Series';

@Observed
export class SeriesIndex {
  entrance: number = 0;
  readonly pagination: Pagination = new Pagination();
  items: Poster[] = [];
  busy: boolean = false;
  more: boolean = true;
  error: string = '';
  private page: number = 0;

  async next(kind: number, order: number, uid: string): Promise<void> {
    if (this.busy || !this.more || (!uid && isFollowList(kind))) { return; }
    this.busy = true;
    this.error = '';
    try {
      const data = await posters(kind, order, this.page + 1, uid);
      const ids = new Set<number>(this.items.map((p: Poster) => p.season_id));
      const rows = (data.list ?? []).filter((p: Poster) => {
        if (!p.season_id || ids.has(p.season_id)) { return false; }
        ids.add(p.season_id);
        return true;
      });
      this.items = this.items.concat(rows);
      if (!this.page && rows.length) { this.entrance++; }
      this.page++;
      this.more = rows.length > 0 && (data.has_next !== undefined ? !!data.has_next : this.page * 18 < (data.total ?? 0));
    } catch (e) {
      this.error = (e as Error).message;
    } finally {
      this.busy = false;
    }
  }
}
