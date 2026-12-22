import { EntryItem } from '../data/LibraryEntry';
import { later } from '../data/WatchLater';
import { call, saveFolders } from '../social/Api';
import { HISTORY, LATER, FAVORITES } from './Library';

export interface Group { tagid: number; name: string; count: number }
interface FolderInfo { attr: number; intro?: string; cover?: string }

export async function listGroups(): Promise<Group[]> {
  const rows = await call<Group[]>('relation/tags');
  if (!rows) { throw new Error('分组不可用'); }
  return rows.filter((g: Group) => g.tagid >= 0 || g.tagid === -10);
}

export async function memberships(mid: string): Promise<number[]> {
  const map = await call<Record<string, string>>('relation/tag/user?fid=' + mid);
  if (!map) { return []; }
  return Object.keys(map).map((key: string) => Number(key)).filter((id: number) => id > 0);
}

export async function assign(mid: string, groups: number[]): Promise<void> {
  await call<Object>('relation/tags/addUsers', { 'fids': mid, 'tagids': groups.join(',') || '0' });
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
