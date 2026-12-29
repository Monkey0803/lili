import { EntryItem } from '../data/LibraryEntry';
import { sessionVersion } from '../data/Transport';
import { call, Folder, folders } from '../social/Api';
import { library, Batch, FOLLOWING, FAVORITES } from '../personal/Library';
import { Group, appendGroup, listGroups, setSpecial } from '../personal/Management';
import { Pagination } from '../ui/Pagination';

interface Person { mid: number; uname: string; face: string; sign?: string }
interface Relations { list?: Person[]; total?: number }
export const COLLECTIONS: string = '合集';
export const PUBLIC: string = '公开收藏';
export const FANS: string = '粉丝';
export const FOLLOWS: string = '关注';
export const COMMON: string = '共同关注';
export const SPECIAL: string = '特别关注';

interface CollectionMeta { season_id?: number; series_id?: number; name: string; cover?: string; total?: number }
interface CollectionRow { meta: CollectionMeta }
interface PageCount { total?: number }
interface CollectionIndex { seasons_list?: CollectionRow[]; series_list?: CollectionRow[]; page?: PageCount }
interface CollectionsReply { items_lists: CollectionIndex }
interface Archive { bvid: string; title: string; pic?: string }
interface ArchivesReply { archives?: Archive[]; page?: PageCount }

async function collections(uid: string, folder: string, page: number): Promise<Batch> {
  const rows: EntryItem[] = [];
  let total: number | undefined;
  if (!folder) {
    const response = await call<CollectionsReply>('polymer/web-space/seasons_series_list?mid=' + uid +
      '&page_num=' + page + '&page_size=20');
    const list = response?.items_lists;
    if (!list) { throw new Error('合集读取失败'); }
    total = list.page?.total;
    const seasons: CollectionRow[] = list.seasons_list ?? [];
    seasons.concat(list.series_list ?? []).forEach((row: CollectionRow) => {
      const meta = row.meta;
      if (!meta?.name || (!meta.season_id && !meta.series_id)) { return; }
      const key = meta.season_id ? 'season:' + meta.season_id : 'series:' + meta.series_id;
      rows.push(new EntryItem(key, meta.name, meta.cover, meta.total ? meta.total + ' 个视频' : ''));
    });
  } else {
    if (!/^(series|season):[1-9]\d*$/.test(folder)) { throw new Error('无效合集'); }
    const id = folder.split(':')[1];
    const path = folder.startsWith('season:') ?
      'polymer/web-space/seasons_archives_list?mid=' + uid + '&season_id=' + id +
      '&sort_reverse=false&page_size=20&page_num=' + page :
      'series/archives?mid=' + uid + '&series_id=' + id + '&sort=desc&ps=20&pn=' + page;
    const response = await call<ArchivesReply>(path + '&web_location=333.1387');
    if (!response) { throw new Error('合集读取失败'); }
    total = response.page?.total;
    response.archives?.forEach((video: Archive) => {
      if (video.bvid && video.title) { rows.push(new EntryItem(video.bvid, video.title, video.pic)); }
    });
  }
  const more = total === undefined ? rows.length >= 20 : page * 20 < total;
  return { rows: rows, next: rows.length && more ? String(page + 1) : '' };
}

async function directoryPage(uid: string, section: string, folder: string, cursor: string): Promise<Batch> {
  if (!/^[1-9]\d*$/.test(uid)) { throw new Error('无效用户'); }
  if (section === COLLECTIONS) { return collections(uid, folder, Number(cursor || '1')); }
  if (section === PUBLIC) {
    if (folder) {
      const page = await library(uid, FAVORITES, folder, cursor);
      return { rows: page.rows.filter((row: EntryItem) => !row.unavailable && (!!row.link || row.id.startsWith('BV'))),
        next: page.next };
    }
    const groups = await folders(uid);
    const rows = groups.filter((f: Folder) => f.id > 0 && f.attr !== undefined && !(f.attr & 1))
      .map((f: Folder) => new EntryItem(String(f.id), f.title, '', String(f.media_count ?? 0) + ' 项'));
    return { rows: rows, next: '' };
  }
  if (section === FOLLOWS || section === SPECIAL) {
    return library(uid, FOLLOWING, '', cursor, section === SPECIAL ? -10 : -20);
  }
  const page = Number(cursor || '1');
  const common = section === COMMON;
  const path = common ? 'relation/same/followings' : 'relation/fans';
  const extra = common ? '&web_location=333.789&x-bili-device-req-json=' +
    encodeURIComponent('{"platform":"web","device":"pc","spmid":"333.1387"}') : '&order=desc';
  const data = await call<Relations>(path + '?vmid=' + uid + '&ps=20&pn=' + page + extra);
  if (!data) { throw new Error('列表不可用'); }
  const list = data.list ?? [];
  const rows = list.filter((p: Person) => p.mid > 0).map((p: Person) =>
    new EntryItem(String(p.mid), p.uname, p.face, p.sign || 'UID ' + p.mid));
  const more = data.total === undefined ? list.length >= 20 : page * 20 < data.total;
  return { rows: rows, next: more && list.length ? String(page + 1) : '' };
}

@Observed
export class CreatorDirectory {
  readonly pagination: Pagination = new Pagination();
  section: string = '';
  folder: string = '';
  title: string = '';
  rows: EntryItem[] = [];
  loading: boolean = false;
  writing: boolean = false;
  error: string = '';
  status: string = '';
  next: string = '';
  groups: Group[] = [];
  selected: string[] = [];
  private epoch: number = 0;
  private account: number = -1;
  private uid: string = '';
  private user: string = '';

  get editable(): boolean {
    return !!this.user && (this.section === COMMON ||
      (this.user === this.uid && (this.section === FOLLOWS || this.section === SPECIAL)));
  }

  private valid(epoch: number): boolean { return this.account === sessionVersion && this.epoch === epoch; }

  close(): void {
    this.epoch++;
    this.section = '';
    this.rows = [];
    this.selected = [];
    this.groups = [];
    this.next = '';
    this.status = '';
    this.error = '';
    this.loading = false;
    this.writing = false;
    this.pagination.reset();
  }

  open(uid: string, user: string, section: string, folder?: EntryItem): void {
    if ((this.writing && this.account === sessionVersion) || (section === SPECIAL && uid !== user) ||
      (section === COMMON && (!user || user === uid))) { return; }
    if (folder && (this.section !== section || (section !== PUBLIC && section !== COLLECTIONS) || !!this.folder || !this.rows.some((row: EntryItem) => row.id === folder.id))) { return; }
    this.close();
    this.account = sessionVersion;
    this.uid = uid;
    this.user = user;
    this.section = section;
    this.folder = folder?.id ?? '';
    this.title = folder?.title ?? section;
    this.load();
    if (this.editable) {
      const token = this.epoch;
      listGroups().then((groups: Group[]) => {
        if (this.valid(token)) { this.groups = groups.filter((g: Group) => g.tagid > 0); }
      }).catch(() => {
        if (this.valid(token)) { this.status = '关注分组加载失败，请重新打开'; }
      });
    }
  }

  async load(): Promise<void> {
    if (!this.section || this.loading || this.writing || this.account !== sessionVersion) { return; }
    const token = this.epoch;
    this.loading = true;
    this.error = '';
    try {
      const result = await directoryPage(this.uid, this.section, this.folder, this.next);
      if (!this.valid(token)) { return; }
      const seen = new Set<string>(this.rows.map((row: EntryItem) => row.id));
      const fresh = result.rows.filter((row: EntryItem) => {
        if (seen.has(row.id)) { return false; }
        seen.add(row.id);
        return true;
      });
      this.rows = this.rows.concat(fresh);
      this.next = result.rows.length && !fresh.length ? '' : result.next;
    } catch (e) {
      if (!this.valid(token)) { return; }
      const message = (e as Error).message;
      this.error = /隐藏|隐私|无权|登录|权限/.test(message) ? message : '加载失败，请重试';
    } finally {
      if (this.epoch === token) {
        this.loading = false;
        if (this.account !== sessionVersion) { this.close(); }
      }
    }
  }

  toggle(id: string): void {
    if (!this.editable || this.writing || !this.rows.some((row: EntryItem) => row.id === id)) { return; }
    this.status = '';
    this.selected = this.selected.includes(id) ?
      this.selected.filter((value: string) => value !== id) : this.selected.concat([id]);
  }

  async apply(group: number): Promise<void> {
    const token = this.epoch;
    if (!this.valid(token) || !this.editable || !this.selected.length || this.writing || this.loading) { return; }
    if (group !== -10 && !this.groups.some((g: Group) => g.tagid === group)) { return; }
    this.writing = true;
    this.status = '';
    try {
      const remove = group === -10 && this.section === SPECIAL;
      const failed: string[] = [];
      const targets = this.selected;
      for (const id of targets) {
        if (!this.valid(token)) { return; }
        try {
          if (group === -10) { await setSpecial(id, !remove); }
          else { await appendGroup(id, group, () => this.valid(token)); }
        } catch (_) { failed.push(id); }
      }
      if (!this.valid(token)) { return; }
      if (remove) {
        this.rows = this.rows.filter((row: EntryItem) => !targets.includes(row.id) || failed.includes(row.id));
      }
      this.selected = failed;
      this.status = failed.length ? '已完成 ' + (targets.length - failed.length) + ' 人，' + failed.length +
        ' 人未确认，已保留选择' : '已更新 ' + targets.length + ' 人';
    } finally {
      if (this.epoch === token) {
        this.writing = false;
        if (this.account !== sessionVersion) { this.close(); }
      }
    }
  }
}
