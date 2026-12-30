import { EntryItem } from '../data/LibraryEntry';
import { call, folders, Folder } from '../social/Api';
import { timeLabel } from '../data/Bili';

export const HISTORY: string = '观看历史';
export const LATER: string = '稍后再看';
export const FAVORITES: string = '我的收藏';
export const FOLLOWING: string = '我的关注';
export const PROFILE: string = '个人资料';

interface Archive { epid?: number; bvid: string; cid: number; oid: number; business: string }
interface Author { name: string }
interface Resource {
  kid?: number; attr?: number; media_id?: number; media_count?: number; state?: number;
  ogv?: Episode;
  id?: number; bvid?: string; bv_id?: string; title: string; pic?: string; cover?: string; owner?: Author; upper?: Author;
  aid?: number; cid?: number; progress?: number; history?: Archive; view_at?: number; author_name?: string;
  mid?: number; uname?: string; face?: string; sign?: string; type?: number;
}
interface Cursor { max: number; view_at: number; business: string }
interface Episode { ep_id?: number }
interface Info { media_count?: number }
interface Page { info?: Info; list?: Resource[]; medias?: Resource[]; cursor?: Cursor; has_more?: boolean; total?: number }
interface Level { current_level: number }
interface Nav { mid: number; level_info?: Level; money?: number; vipStatus?: number }
interface Stats { following: number; follower: number; dynamic_count: number }
export interface Batch { rows: EntryItem[]; next: string }

export async function profile(uid: string): Promise<EntryItem[]> {
  const nav = await call<Nav>('web-interface/nav');
  if (!nav || String(nav.mid) !== uid) { throw new Error('请重新登录'); }
  const stats = await call<Stats>('web-interface/nav/stat').catch(() => undefined);
  return [
    new EntryItem('level', '等级', '', nav.level_info ? 'LV' + nav.level_info.current_level : '—'),
    new EntryItem('vip', '会员状态', '', nav.vipStatus === 1 ? '大会员' : '普通用户'),
    new EntryItem('coins', '硬币', '', String(nav.money ?? '—')),
    new EntryItem('following', '关注', '', String(stats?.following ?? '—')),
    new EntryItem('followers', '粉丝', '', String(stats?.follower ?? '—')),
    new EntryItem('posts', '动态', '', String(stats?.dynamic_count ?? '—'))
  ];
}

export function caption(item: EntryItem): string {
  const date = new Date(item.viewed * 1000);
  const prefix = item.viewed ? (date.getMonth() + 1) + '月' + date.getDate() + '日 · ' : '';
  const state = item.progress < 0 ? '已看完' : item.progress ? '看到 ' + timeLabel(item.progress) : '';
  return prefix + (state || item.note) + (item.epId && state ? ' · ' + item.note : '');
}

interface Opus { opus_id: string; content?: string; author?: Author; cover?: Picture }
interface Picture { url?: string }
interface Articles { items?: Opus[]; has_more?: boolean }
interface Topic { id: number; name: string }
interface Topics { topic_items?: Topic[] }
interface TopicPage { topic_list?: Topics }

async function otherFavorites(scope: string, page: number): Promise<Batch> {
  if (scope === '专栏') {
    const data = await call<Articles>('polymer/web-dynamic/v1/opus/feed/fav?page_size=20&page=' + page);
    if (!data) { throw new Error('专栏不可用'); }
    const rows = (data.items ?? []).filter((v: Opus) => /^\d+$/.test(v.opus_id)).map((v: Opus) => {
      const item = new EntryItem(v.opus_id, v.content || '专栏', v.cover?.url, v.author?.name);
      item.link = 'https://www.bilibili.com/opus/' + v.opus_id;
      return item;
    });
    return { rows: rows, next: data.has_more && rows.length ? String(page + 1) : '' };
  }
  const data = await call<TopicPage>('topic/web/fav/list?page_size=24&page_num=' + page);
  if (!data) { throw new Error('话题不可用'); }
  const rows = (data.topic_list?.topic_items ?? []).map((v: Topic) => {
    const item = new EntryItem(String(v.id), v.name || '话题');
    item.link = 'https://www.bilibili.com/v/topic/detail/?topic_id=' + v.id;
    return item;
  });
  return { rows: rows, next: rows.length === 24 ? String(page + 1) : '' };
}

export function matches(item: EntryItem, query: string): boolean {
  return !query || (item.title + ' ' + item.note + ' ' + item.id).toLowerCase().includes(query.toLowerCase());
}

export function folderDirectory(section: string, folder: string, scope: string): boolean {
  return section === FAVORITES && !folder && (!scope || scope === '订阅');
}

export function historyType(scope: string): string {
  return scope === '视频' ? 'archive' : scope === '直播' ? 'live' : scope === '专栏' ? 'article' : 'all';
}

function historyLink(h: Archive): string {
  if (h.business === 'live' && h.oid) { return 'https://live.bilibili.com/' + h.oid; }
  if (h.business === 'pgc' && h.epid) { return 'https://www.bilibili.com/bangumi/play/ep' + h.epid; }
  if (h.business === 'article' && h.oid) { return 'https://www.bilibili.com/read/cv' + h.oid; }
  if (h.business === 'article-list' && h.cid) { return 'https://www.bilibili.com/read/cv' + h.cid; }
  return '';
}

export async function library(uid: string, section: string, folder: string, cursor: string, group: number = -20,
  scope: string = '', query: string = '', requireComplete: boolean = false): Promise<Batch> {
  if (!uid) { return { rows: [], next: '' }; }
  if (section === PROFILE) { return { rows: await profile(uid), next: '' }; }
  const page = Number(cursor || '1');
  if (section === FAVORITES && !folder && (scope === '专栏' || scope === '话题')) { return otherFavorites(scope, page); }
  if (section === FAVORITES && !folder && !scope) {
    const list = await folders(uid);
    return { rows: list.map((f: Folder) => {
      const row = new EntryItem(String(f.id), f.title, '', ((f.attr ?? 0) & 1 ? '私密' : '公开') +
        (f.media_count === undefined ? '' : ' · ' + f.media_count));
      row.editable = !!((f.attr ?? 0) & 2);
      return row;
    }), next: '' };
  }
  let path = 'v2/history/toview';
  if (section === FAVORITES) {
    if (scope === '订阅') {
      path = 'v3/fav/folder/collected/list?up_mid=' + uid + '&platform=web&ps=20&pn=' + page;
    } else if (folder.startsWith('season:')) {
      path = 'space/fav/season/list?season_id=' + folder.slice(7) + '&ps=20&pn=' + page;
    } else {
      const cross = scope === '跨夹';
      if (cross && !query) { return { rows: [], next: '' }; }
      const media = cross ? String((await folders(uid))[0]?.id || '') : folder.replace(/^sub:/, '');
      if (!media) { return { rows: [], next: '' }; }
      path = 'v3/fav/resource/list?media_id=' + media + '&type=' + (cross ? '1' : '0') +
        '&keyword=' + encodeURIComponent(query) + '&platform=web&tid=0&order=mtime&ps=20&pn=' + page;
    }
  } else if (section === FOLLOWING) {
    path = group !== -20 ? 'relation/tag?tagid=' + group + '&ps=20&pn=' + page :
      'relation/followings?vmid=' + uid + '&ps=20&order=desc&pn=' + page;
  } else if (section === HISTORY) {
    path = query ? 'web-interface/history/search?business=' + historyType(scope) + '&pn=' + page +
      '&keyword=' + encodeURIComponent(query) : 'web-interface/history/cursor?type=' + historyType(scope) + '&ps=20' + cursor;
  }
  let data: Page | undefined;
  if (section === FOLLOWING && group !== -20) {
    const list = await call<Resource[]>(path);
    if (list) { data = { list: list, has_more: list.length === 20 }; }
  } else { data = await call<Page>(path); }
  if (!data) { throw new Error('列表暂不可用'); }
  if (section === HISTORY && !Array.isArray(data.list)) {
    // Search returns a null list for zero matches. Keep cursor and deletion reads strict.
    if (query && !requireComplete && data.list === null && data.has_more === false) {
      return { rows: [], next: '' };
    }
    throw new Error('历史列表读取未完成');
  }
  const raw = data.list ?? data.medias ?? [];
  const rows: EntryItem[] = [];
  raw.forEach((v: Resource) => {
    if (section === FOLLOWING && v.mid) {
      rows.push(new EntryItem(String(v.mid), v.uname ?? '', v.face, v.sign || 'UID ' + v.mid));
      return;
    }
    if (section === FAVORITES && scope === '订阅') {
      const season = v.type === 21;
      const key = season ? v.id : (v.media_id || v.id);
      if (!key) { return; }
      const sub = new EntryItem((season ? 'season:' : 'sub:') + key, v.title, v.cover,
        (season ? '合集' : '收藏夹') + (v.state === 1 ? ' · 已失效' : ''));
      sub.unavailable = v.state === 1;
      rows.push(sub);
      return;
    }
    const business = v.history?.business || 'archive';
    const kid = v.kid || v.history?.oid;
    const type = v.type ?? 2;
    const video = v.history?.bvid || v.bvid || v.bv_id;
    let link = v.history ? historyLink(v.history) : '';
    if (section === FAVORITES && v.id) {
      if (type === 12) { link = 'https://www.bilibili.com/audio/au' + v.id; }
      if (type === 24) { link = 'https://www.bilibili.com/bangumi/play/ep' + (v.ogv?.ep_id || v.id); }
    }
    const episode = section === HISTORY && business === 'pgc' ? v.history?.epid : undefined;
    const id = episode ? 'ep' + episode : video || (kid ? business + '_' + kid : v.id ? type + ':' + v.id : '');
    if (!id) { return; }
    const row = new EntryItem(id, v.title || '已失效', v.pic || v.cover, v.author_name || v.owner?.name || v.upper?.name,
      v.aid || v.history?.oid || v.id, v.history?.cid || v.cid, v.progress, v.view_at);
    row.resourceType = type;
    row.link = link;
    row.unavailable = (!link && !video) || (section === FAVORITES && (v.attr === 1 || v.attr === 9));
    if (section === HISTORY && kid && /^[a-z-]+$/.test(business)) { row.cloudKey = business + '_' + kid; }
    rows.push(row);
  });
  let next = '';
  const c = data.cursor;
  if (section === HISTORY && query && raw.length && data.has_more !== false) {
    next = String(page + 1);
  } else if (section === HISTORY && c?.max && raw.length && data.has_more !== false) {
    next = '&max=' + c.max + '&view_at=' + c.view_at + '&business=' + encodeURIComponent(c.business || 'archive');
  } else if ((section === FOLLOWING && (data.has_more || page * 20 < (data.total ?? 0))) ||
    (section === FAVORITES && raw.length <= 20 && (data.has_more ?? (page * 20 < (data.info?.media_count ?? 0))))) { next = String(page + 1); }
  if (requireComplete && section === HISTORY && (rows.length !== raw.length || (next && next === cursor) ||
    (data.has_more === true && (!raw.length || !next)))) {
    throw new Error('历史分页读取未完成');
  }
  return { rows: rows, next: raw.length && next !== cursor ? next : '' };
}
