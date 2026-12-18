import { call, folders, Folder } from '../social/Api';
import { timeLabel } from '../data/Bili';

export const HISTORY: string = '观看历史';
export const LATER: string = '稍后再看';
export const FAVORITES: string = '我的收藏';
export const FOLLOWING: string = '我的关注';
export const PROFILE: string = '个人资料';

export class EntryItem {
  cloudKey: string = '';
  editable: boolean = false;
  seasonId: number = 0;
  epId: number = 0;
  id: string;
  title: string;
  cover: string;
  note: string;
  aid: number;
  cid: number;
  progress: number;
  viewed: number;
  constructor(id: string, title: string, cover: string = '', note: string = '', aid: number = 0,
    cid: number = 0, progress: number = 0, viewed: number = 0) {
    this.id = id;
    this.title = title;
    this.cover = (cover ?? '').replace('http:', 'https:');
    this.note = note;
    this.aid = aid;
    this.cid = cid;
    this.progress = progress;
    this.viewed = viewed;
  }
}

interface Archive { bvid: string; cid: number; oid: number; business: string }
interface Author { name: string }
interface Resource {
  id?: number; bvid?: string; bv_id?: string; title: string; pic?: string; cover?: string; owner?: Author; upper?: Author;
  aid?: number; cid?: number; progress?: number; history?: Archive; view_at?: number; author_name?: string;
  mid?: number; uname?: string; face?: string; sign?: string; type?: number;
}
interface Cursor { max: number; view_at: number; business: string }
interface Page { list?: Resource[]; medias?: Resource[]; cursor?: Cursor; has_more?: boolean; total?: number }
interface Level { current_level: number }
interface Nav { mid: number; level_info?: Level; money?: number; vipStatus?: number }
interface Stats { following: number; follower: number; dynamic_count: number }
export interface Batch { rows: EntryItem[]; next: string }

export async function profile(uid: string): Promise<EntryItem[]> {
  const nav = await call<Nav>('web-interface/nav');
  if (!nav || String(nav.mid) !== uid) { throw new Error('请重新登录'); }
  const rows = [new EntryItem('uid', 'UID', '', uid),
    new EntryItem('level', '等级', '', 'LV' + (nav.level_info?.current_level ?? 0)),
    new EntryItem('vip', '会员状态', '', nav.vipStatus === 1 ? '大会员' : '普通用户'),
    new EntryItem('coins', '硬币', '', String(nav.money ?? '—'))];
  const stats = await call<Stats>('web-interface/nav/stat').catch(() => undefined);
  if (stats) {
    rows.push(new EntryItem('following', '关注', '', String(stats.following)),
      new EntryItem('followers', '粉丝', '', String(stats.follower)),
      new EntryItem('posts', '动态', '', String(stats.dynamic_count)));
  }
  return rows;
}

export async function later(aid: number, add: boolean): Promise<void> {
  if (!aid) { throw new Error('视频不可用'); }
  if (add) { await call<Object>('v2/history/toview/add', { 'aid': String(aid) }); }
  else { await call<Object>('v2/history/toview/v2/dels', { 'resources': String(aid) }); }
}

export function merge(rows: EntryItem[], incoming: EntryItem[]): EntryItem[] {
  const index = new Map<string, EntryItem>();
  rows.concat(incoming).forEach((v: EntryItem) => {
    const old = index.get(v.id);
    const best = !old || v.viewed > old.viewed ? v : old;
    if (old?.cloudKey || v.cloudKey) { best.cloudKey = old?.cloudKey || v.cloudKey; }
    index.set(v.id, best);
  });
  return Array.from(index.values()).sort((a: EntryItem, b: EntryItem) => b.viewed - a.viewed);
}

export function caption(item: EntryItem): string {
  const date = new Date(item.viewed * 1000);
  const prefix = item.viewed ? (date.getMonth() + 1) + '月' + date.getDate() + '日 · ' : '';
  const state = item.progress < 0 ? '已看完' : item.progress ? '看到 ' + timeLabel(item.progress) : '';
  return prefix + (state || item.note) + (item.epId && state ? ' · ' + item.note : '');
}

export async function library(uid: string, section: string, folder: string, cursor: string, group: number = -20): Promise<Batch> {
  if (!uid) { return { rows: [], next: '' }; }
  if (section === PROFILE) { return { rows: await profile(uid), next: '' }; }
  if (section === FAVORITES && !folder) {
    const list = await folders(uid);
    return { rows: list.map((f: Folder) => {
      const row = new EntryItem(String(f.id), f.title, '', ((f.attr ?? 0) & 1 ? '私密' : '公开') +
        (f.media_count === undefined ? '' : ' · ' + f.media_count));
      row.editable = !!((f.attr ?? 0) & 2);
      return row;
    }), next: '' };
  }
  const page = Number(cursor || '1');
  let path = 'v2/history/toview';
  if (section === FAVORITES) {
    path = 'v3/fav/resource/list?media_id=' + folder + '&type=0&platform=web&tid=0&order=mtime&ps=20&pn=' + page;
  } else if (section === FOLLOWING) {
    path = group !== -20 ? 'relation/tag?tagid=' + group + '&ps=20&pn=' + page :
      'relation/followings?vmid=' + uid + '&ps=20&order=desc&pn=' + page;
  } else if (section === HISTORY) {
    path = 'web-interface/history/cursor?type=archive&ps=20' + cursor;
  }
  let data: Page | undefined;
  if (section === FOLLOWING && group !== -20) {
    const list = await call<Resource[]>(path);
    if (list) { data = { list: list, has_more: list.length === 20 }; }
  } else { data = await call<Page>(path); }
  if (!data) { throw new Error('列表暂不可用'); }
  const raw = data.list ?? data.medias ?? [];
  const rows: EntryItem[] = [];
  raw.forEach((v: Resource) => {
    if (section === FOLLOWING && v.mid) {
      rows.push(new EntryItem(String(v.mid), v.uname ?? '', v.face, v.sign || 'UID ' + v.mid));
      return;
    }
    const id = v.history?.bvid || v.bvid || v.bv_id;
    if (!id || (section === FAVORITES && v.type && v.type !== 2)) { return; }
    const row = new EntryItem(id, v.title, v.pic || v.cover, v.author_name || v.owner?.name || v.upper?.name,
      v.aid || v.history?.oid || v.id, v.history?.cid || v.cid, v.progress, v.view_at);
    if (section === HISTORY && v.history?.oid && (!v.history.business || v.history.business === 'archive')) {
      row.cloudKey = 'archive_' + v.history.oid;
    }
    rows.push(row);
  });
  let next = '';
  const c = data.cursor;
  if (section === HISTORY && c?.max && raw.length) {
    next = '&max=' + c.max + '&view_at=' + c.view_at + '&business=' + encodeURIComponent(c.business || 'archive');
  } else if ((section === FOLLOWING && (data.has_more || page * 20 < (data.total ?? 0))) ||
    (section === FAVORITES && data.has_more)) { next = String(page + 1); }
  return { rows: rows, next: raw.length && next !== cursor ? next : '' };
}
