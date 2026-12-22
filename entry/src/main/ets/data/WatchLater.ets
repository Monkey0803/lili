import { call } from '../social/Api';

export async function later(aid: number, add: boolean): Promise<void> {
  if (!aid) { throw new Error('视频不可用'); }
  if (add) { await call<Object>('v2/history/toview/add', { 'aid': String(aid) }); }
  else { await call<Object>('v2/history/toview/v2/dels', { 'resources': String(aid) }); }
}
