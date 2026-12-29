import { EntryItem } from '../data/LibraryEntry';
import { later } from '../data/WatchLater';
import { call, saveFolders } from '../social/Api';
import { HISTORY, LATER, FAVORITES, library } from './Library';

export interface Group { tagid: number; name: string; count: number }
interface FolderInfo { attr: number; intro?: string; cover?: string }

export async function listGroups(): Promise<Group[]> {
  const rows = await call<Group[]>('relation/tags');
  if (!rows) { throw new Error('分组不可用'); }
  return rows.filter((g: Group) => g.tagid >= 0 || g.tagid === -10);
}

export async function memberships(mid: string, includeSpecial: boolean = false): Promise<number[]> {
  const map = await call<Record<string, string>>('relation/tag/user?fid=' + mid);
  if (!map && includeSpecial) { throw new Error('无法确认已有分组'); }
  if (!map) { return []; }
  return Object.keys(map).map((key: string) => Number(key)).filter((id: number) => id > 0 || (includeSpecial && id === -10));
}

export async function assign(mid: string, groups: number[]): Promise<void> {
  await call<Object>('relation/tags/addUsers', { 'fids': mid, 'tagids': groups.join(',') || '0' });
}

export async function appendGroup(mid: string, group: number, valid: () => boolean): Promise<void> {
  if (group <= 0 || !valid()) { throw new Error('分组无效'); }
  const previous = await memberships(mid, true);
  if (!valid()) { throw new Error('账号已变更'); }
  if (!previous.includes(group)) { await assign(mid, previous.concat([group])); }
}

export async function setSpecial(mid: string, enable: boolean): Promise<void> {
  await call<Object>('relation/tag/special/' + (enable ? 'add' : 'del'), { 'fid': mid });
}

export async function nameGroup(id: number, title: string): Promise<void> {
  if (!title.trim() || id < 0) { throw new Error('分组名称无效'); }
  if (!id) { await call<Object>('relation/tag/create', { 'tag': title.trim() }); }
  else { await call<Object>('relation/tag/update', { 'tagid': String(id), 'name': title.trim() }); }
}

export async function nameFolder(item: EntryItem | undefined, title: string, hidden: boolean,
  valid: () => boolean): Promise<void> {
  if (!title.trim()) { throw new Error('请输入收藏夹名称'); }
  const fields: Record<string, string> = { 'title': title.trim(), 'privacy': hidden ? '1' : '0' };
  if (item) {
    const data = await call<FolderInfo>('v3/fav/folder/info?media_id=' + item.id);
    if (!valid()) { return; }
    if (!item.editable || !data || !(data.attr & 2)) { throw new Error('无法修改此收藏夹'); }
    fields['media_id'] = item.id;
    fields['intro'] = data.intro ?? '';
    if (data.cover) { fields['cover'] = data.cover; }
    fields['privacy'] = String(data.attr & 1);
  }
  await call<Object>('v3/fav/folder/' + (item ? 'edit' : 'add'), fields);
}

export async function deleteContainer(folder: boolean, id: number): Promise<void> {
  if (!(id > 0)) { throw new Error('无法删除系统分组'); }
  if (folder) { await call<Object>('v3/fav/folder/del', { 'media_ids': String(id) }); }
  else { await call<Object>('relation/tag/del', { 'tagid': String(id) }); }
}

export async function moveVideo(item: EntryItem, from: string, to: number = 0): Promise<void> {
  if (!item.aid || !(Number(from) > 0) || Number(from) === to) { throw new Error('视频或收藏夹不可用'); }
  if (item.resourceType && item.resourceType !== 2) {
    await call<Object>('v3/fav/resource/batch-deal', { 'resources': item.aid + ':' + item.resourceType,
      'add_media_ids': to ? String(to) : '', 'del_media_ids': from });
    return;
  }
  await saveFolders(item.aid, to ? [to] : [], [Number(from)]);
}

export async function removeVideo(section: string, item: EntryItem, folder: string, uid: string): Promise<void> {
  if (section === LATER) { await later(item.aid, false); }
  else if (section === FAVORITES) { await moveVideo(item, folder); }
  else if (section === HISTORY && uid && item.cloudKey) {
    await call<Object>('v2/history/delete', { 'kid': item.cloudKey });
  }
}

export async function clearList(section: string, watched: boolean = false): Promise<void> {
  if (section === HISTORY) { await call<Object>('v2/history/clear', {}); }
  else if (section === LATER && watched) { await call<Object>('v2/history/toview/del', { 'viewed': 'true' }); }
  else if (section === LATER) { await call<Object>('v2/history/toview/clear', {}); }
}

export async function historyPaused(): Promise<boolean> {
  const value = await call<boolean>('v2/history/shadow?jsonp=jsonp');
  if (typeof value !== 'boolean') { throw new Error('平台状态不可用'); }
  return value;
}

export async function setHistoryPaused(paused: boolean, valid: () => boolean): Promise<void> {
  if (!valid()) { return; }
  await call<Object>('v2/history/shadow/set', { 'switch': String(paused), 'jsonp': 'jsonp' });
  if (!valid()) { return; }
  if (await historyPaused() !== paused) { throw new Error('平台状态尚未确认'); }
}

export async function cleanInvalid(folder: string): Promise<void> {
  if (!/^\d+$/.test(folder)) { throw new Error('不可修改订阅内容'); }
  await call<Object>('v3/fav/resource/clean', { 'media_id': folder, 'platform': 'web' });
}

export async function moveUp(rows: EntryItem[], item: EntryItem, folder: string): Promise<EntryItem[]> {
  const at = rows.findIndex((v: EntryItem) => v.id === item.id);
  if (at <= 0 || (folder && !/^\d+$/.test(folder))) { throw new Error('无法上移'); }
  const before = rows[at - 1];
  const sorted = rows.slice();
  sorted.splice(at - 1, 2, item, before);
  if (!folder) {
    if (!item.editable || !before.editable) { throw new Error('默认夹位置固定'); }
    await call<Object>('v3/fav/folder/sort', { 'sort': sorted.map((v: EntryItem) => v.id).join(',') });
  } else {
    const after = rows[at - 2];
    if (!item.aid || (after && !after.aid)) { throw new Error('资源不可用'); }
    const prefix = after ? after.aid + ':' + after.resourceType : '0:0';
    await call<Object>('v3/fav/resource/sort', { 'media_id': folder, 'sort': prefix + ':' + item.aid + ':' + item.resourceType });
  }
  return sorted;
}

export async function organize(section: string, rows: EntryItem[], folder: string, to: number, copy: boolean, uid: string,
  valid: () => boolean): Promise<EntryItem[]> {
  if ((section !== LATER && (section !== FAVORITES || !/^\d+$/.test(folder))) ||
    (to && Number(folder) === to) || (copy && !to)) { throw new Error('操作目标无效'); }
  const failures: EntryItem[] = [];
  for (const item of rows) {
    if (!valid()) { throw new Error('账号已切换'); }
    try {
      if (!item.aid) { throw new Error('资源不可用'); }
      if (section === LATER && !to) { await later(item.aid, false); }
      else if (section === LATER) {
        await call<Object>('v2/history/toview/' + (copy ? 'copy' : 'move'), {
          'resources': String(item.aid), 'tar_media_id': String(to), 'mid': uid, 'platform': 'web'
        });
      } else {
        await call<Object>('v3/fav/resource/batch-deal', { 'resources': item.aid + ':' + item.resourceType,
          'add_media_ids': to ? String(to) : '', 'del_media_ids': copy ? '' : folder });
      }
    } catch (_) { failures.push(item); }
  }
  return failures;
}

export async function clearCloudHistory(uid: string, scope: string, valid: () => boolean): Promise<void> {
  if (!uid || !valid()) { throw new Error('账号已切换'); }
  if (!scope) {
    await clearList(HISTORY);
  } else {
    if (!['视频', '直播', '专栏'].includes(scope)) { throw new Error('不支持的历史分类'); }
    // Collect scoped keys before mutating anything. Never fall back to the global clear endpoint.
    const keys = new Set<string>();
    const cursors = new Set<string>();
    let cursor = '';
    do {
      if (cursors.has(cursor) || !valid()) { throw new Error('分类读取未完成'); }
      cursors.add(cursor);
      const page = await library(uid, HISTORY, '', cursor, -20, scope, '', true);
      for (const item of page.rows) {
        const key = item.cloudKey;
        const allowed = scope === '视频' ? /^(archive|pgc)_\d+$/ :
          scope === '直播' ? /^live_\d+$/ : /^(article|article-list)_\d+$/;
        if (!allowed.test(key)) { throw new Error('分类不一致，请刷新'); }
        keys.add(key);
      }
      cursor = page.next;
    } while (cursor);
    const values = Array.from(keys);
    for (let i = 0; i < values.length; i += 20) {
      if (!valid()) { throw new Error('账号已切换'); }
      await call<Object>('v2/history/delete', { 'kid': values.slice(i, i + 20).join(','), 'jsonp': 'jsonp' });
    }
  }
  if (!valid()) { return; }
  const check = await library(uid, HISTORY, '', '', -20, scope, '', true);
  if (check.rows.length || check.next) { throw new Error('云端清理结果尚未确认'); }
}
