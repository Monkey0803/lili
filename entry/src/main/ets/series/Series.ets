import { Credits } from './Progress';
import { pgc } from '../data/Transport';
import { Part, VideoInfo } from '../data/Bili';
import { call } from '../social/Api';

export const CATEGORIES: string[] = ['番剧', '国创', '电影', '电视剧', '纪录片', '综艺', '我的追番', '我的追剧'];
const TYPES: number[] = [1, 4, 2, 5, 3, 7];
export const ORDERS: string[] = ['播放最多', '最新更新', '评分最高'];
const ORDER_IDS: number[] = [2, 0, 4];

export interface Poster {
  season_id: number; title: string; cover: string; badge?: string; index_show?: string;
  order?: string; new_ep?: Latest;
}
interface Latest { id?: number; title?: string; index_show?: string }
interface Batch { list?: Poster[]; has_next?: number; total?: number }
interface Status { follow: number; login: number }
interface Stats { views: number }
interface Episode {
  skip?: Credits;
  id: number; aid: number; bvid: string; cid: number; duration: number;
  show_title?: string; title: string; long_title?: string; badge?: string;
}
export interface Season extends Poster {
  evaluate?: string; styles?: string[]; user_status?: Status; stat?: Stats;
  episodes?: Episode[]; type: number;
}
export function isFollowList(kind: number): boolean {
  return kind >= TYPES.length;
}

export async function posters(kind: number, order: number, page: number, uid: string): Promise<Batch> {
  if (isFollowList(kind)) {
    if (!uid) { throw new Error('请先登录'); }
    const data = await call<Batch>('space/bangumi/follow/list?vmid=' + encodeURIComponent(uid) +
      '&type=' + (kind === 6 ? 1 : 2) + '&pn=' + page + '&ps=18');
    if (!data) { throw new Error('追番列表暂不可用'); }
    return data;
  }
  return pgc<Batch>('season/index/result?type=1&season_type=' + TYPES[kind] +
    '&order=' + ORDER_IDS[order] + '&sort=0&pagesize=18&page=' + page);
}

export async function follow(id: number, add: boolean): Promise<void> {
  const fields: Record<string, string> = {};
  fields['season_id'] = String(id);
  await pgc<Object>('web/follow/' + (add ? 'add' : 'del'), fields);
}

export function toVideo(season: Season): VideoInfo {
  const parts: Part[] = [];
  (season.episodes ?? []).forEach((ep: Episode) => {
    if (!ep.id || !ep.cid) { return; }
    const title = ep.show_title || [ep.title, ep.long_title || ''].join(' ').trim();
    parts.push({ episodeLabel: ep.title || title, episodeTitle: title + ' ' + (ep.long_title || ''),
      episodeBadge: ep.badge, skip: ep.skip, cid: ep.cid, page: parts.length + 1, part: title + (ep.badge ? ' · ' + ep.badge : ''),
      duration: Math.floor((ep.duration || 0) / 1000), epId: ep.id, bvid: ep.bvid, aid: ep.aid });
  });
  const video = new VideoInfo({ title: season.title, bvid: parts[0]?.bvid || '', pic: season.cover,
    duration: 0, pages: parts, play: season.stat?.views, desc: season.evaluate });
  video.seasonId = season.season_id;
  video.followLabel = season.type === 1 || season.type === 4 ? '追番' : '追剧';
  video.followed = !!season.user_status?.follow;
  video.latestEpisode = season.new_ep?.id ?? 0;
  return video;
}
