import { EntryItem, merge } from '../data/LibraryEntry';
import { Pagination } from '../ui/Pagination';
import { LibraryControls } from './LibraryControls';
import { Group, listGroups } from './Management';
import { followingRevision } from '../social/Api';
import { Recent } from '../data/Recent';
import { HISTORY, FOLLOWING, library, matches } from './Library';

@Observed
export class LibraryList {
  entrance: number = 0;
  readonly pagination: Pagination = new Pagination();
  rows: EntryItem[] = [];
  next: string = '';
  error: string = '';
  retryMore: boolean = false;
  busy: boolean = false;
}

interface LibraryRequest {
  refreshing?: boolean;
  controls: LibraryControls;
  section: string;
  folder: string;
  recent: Recent;
  currentUid: () => string;
  currentList: () => LibraryList;
  reset: () => void;
  scrollTop: () => void;
  failed: () => void;
}

export class LibraryListModel {
  stamp: number = 0;
  groups: Map<number, LibraryList> = new Map<number, LibraryList>();
  revision: number = 0;
  readingGroups: boolean = false;

  async load(ctx: LibraryRequest, more: boolean = false, switching: boolean = false): Promise<void> {
    if (more && (ctx.controls.busy || ctx.controls.removing || !ctx.currentList().next)) { return; }
    const directory = ctx.section === FOLLOWING && !more && !switching;
    if (directory) {
      this.readingGroups = true;
      this.revision = followingRevision();
      this.groups.clear();
      ctx.reset();
    }
    if (!switching && !more) { this.stamp++; }
    const id = this.stamp;
    const list = ctx.currentList();
    list.busy = true;
    const uid = ctx.currentUid();
    list.retryMore = more;
    list.error = '';
    ctx.controls.busy = true;
    const scope = ctx.controls.scope;
    const query = ctx.controls.query;
    const local = ctx.section === HISTORY && (!scope || scope === '视频') && !more ?
      ctx.recent.read(uid).filter((v: EntryItem) => matches(v, query)) : [];
    if (!more && ctx.section === HISTORY && !list.rows.length) { list.rows = local; }
    try {
      let groups = ctx.controls.groups;
      let group = ctx.controls.group;
      if (directory) {
        const available = await listGroups().catch((e: Error): Group[] => {
          if (ctx.controls.groups.length) { throw e; }
          if (this.valid(id, uid, ctx.currentUid())) { list.error = '分组未加载'; }
          return [];
        });
        if (!this.valid(id, uid, ctx.currentUid())) { return; }
        groups = [{ tagid: -20, name: '全部关注', count: 0 }, ...available];
        if (!groups.some((g: Group) => g.tagid === group)) { group = -20; }
        this.readingGroups = false;
        ctx.controls.groups = groups;
        if (ctx.controls.group !== group) {
          list.rows = [];
          list.next = '';
          ctx.controls.group = group;
        }
      }
      const page = await library(uid, ctx.section, ctx.folder, more ? list.next : '', group, scope, query);
      if (!this.valid(id, uid, ctx.currentUid())) { return; }
      if (!more) {
        list.pagination.reset();
        if (directory && list === ctx.currentList()) { ctx.scrollTop(); }
      }
      list.rows = merge(more ? list.rows : local, page.rows);
      list.next = page.next;
      if (!more && list.rows.length && (!list.entrance || ctx.refreshing)) { list.entrance++; }
      console.info('Lili personal ' + ctx.section + ' folder=' + !!ctx.folder + ' count=' + list.rows.length);
    } catch (e) {
      if (this.valid(id, uid, ctx.currentUid())) {
        list.error = (e as Error).message || '加载失败';
        if (list.rows.length) { ctx.failed(); }
      }
    } finally {
      if (id === this.stamp) {
        if (directory) { this.readingGroups = false; }
        list.busy = false;
        if (list === ctx.currentList()) { ctx.controls.busy = false; }
      }
    }
  }
  valid(id: number, uid: string, current: string): boolean {
    return this.stamp === id && current === uid;
  }
}
