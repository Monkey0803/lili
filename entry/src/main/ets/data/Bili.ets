import { Credits } from '../series/Progress';
import { plain, Query } from '../search/Query';
import { pgc, requestApi } from './Transport';
import { util } from '@kit.ArkTS';
import core from 'liblili.so';

interface Owner { mid: number; name: string; face: string }
interface Stats { aid?: number; view: number; danmaku: number; like: number; coin: number; favorite: number; reply: number }
export interface Part { skip?: Credits; epId?: number; bvid?: string; aid?: number; cid: number; page: number; part: string; duration: number }
interface EpisodeRef { bvid?: string; cid?: number; title?: string; arc?: EpisodeTitle }
interface EpisodeTitle { title?: string }
interface Section { title?: string; episodes?: EpisodeRef[] }
interface Collection { title?: string; sections?: Section[] }
export interface CollectionItem { bvid: string; cid: number; title: string; section: string }

function collectionItems(group?: Collection): CollectionItem[] {
  const rows: CollectionItem[] = [];
  const seen = new Set<string>();
  (group?.sections ?? []).forEach((section: Section) => {
    (section.episodes ?? []).forEach((ep: EpisodeRef) => {
      const title = plain(ep.title || ep.arc?.title);
      const key = ep.bvid + ':' + ep.cid;
      if (!ep.bvid || !title || seen.has(key)) { return; }
      seen.add(key);
      rows.push({ bvid: ep.bvid, cid: ep.cid || 0, title: title, section: section.title || '' });
    });
  });
  return rows;
}

interface Raw {
  ugc_season?: Collection;
  mid?: number;
  aid?: number;
  copyright?: number;
  pages?: Part[];
  title: string;
  bvid: string;
  cid?: number;
  pic: string;
  owner?: Owner;
  author?: string;
  stat?: Stats;
  play?: number;
  duration: string | number;
  desc?: string;
}
interface Link { url: string; backup_url?: string[] }
interface Payload extends Raw {
  item?: Raw[];
  list?: Raw[];
  result?: Raw[];
  no_more?: boolean;
  numPages?: number;
  is_preview?: number;
  durl?: Link[];
  quality?: number;
}
interface Reply<T> { code: number; message: string; data: T }
export interface Line { at: number; text: string; color: string }

export function count(n: number): string {
  if (n >= 100000000) { return (n / 100000000).toFixed(1) + '亿'; }
  return n >= 10000 ? (n / 10000).toFixed(1) + '万' : String(n);
}
export function timeLabel(seconds: number): string {
  let s = Math.max(0, Math.floor(seconds));
  return Math.floor(s / 60).toString().padStart(2, '0') + ':' + (s % 60).toString().padStart(2, '0');
}
export class VideoInfo {
  collection: CollectionItem[];
  collectionTitle: string;
  seasonId: number = 0;
  aid: number;
  creator: number;
  coinLimit: number;
  likes: number;
  coins: number;
  favorites: number;
  replies: number;
  title: string;
  bvid: string;
  cid: number;
  pic: string;
  author: string;
  avatar: string;
  views: number;
  comments: number;
  duration: string;
  description: string;
  parts: Part[];
  constructor(v: Raw) {
    this.collection = collectionItems(v.ugc_season);
    this.collectionTitle = plain(v.ugc_season?.title) || '视频合集';
    this.title = plain(v.title);
    this.bvid = v.bvid;
    this.aid = v.aid ?? v.stat?.aid ?? 0;
    this.creator = v.owner?.mid ?? v.mid ?? 0;
    this.coinLimit = v.copyright === 2 ? 1 : 2;
    this.likes = v.stat?.like ?? 0;
    this.coins = v.stat?.coin ?? 0;
    this.favorites = v.stat?.favorite ?? 0;
    this.replies = v.stat?.reply ?? 0;
    this.parts = v.pages ?? [];
    this.cid = this.parts[0]?.cid ?? v.cid ?? 0;
    this.pic = v.pic.startsWith('//') ? 'https:' + v.pic : v.pic.replace('http:', 'https:');
    this.author = v.owner?.name ?? v.author ?? '';
    this.avatar = (v.owner?.face ?? '').replace('http:', 'https:');
    this.views = v.stat?.view ?? v.play ?? 0;
    this.comments = v.stat?.danmaku ?? 0;
    this.description = v.desc ?? '';
    this.duration = typeof v.duration === 'number' ? timeLabel(v.duration) : v.duration;
  }
}

async function get(path: string, binary: boolean = false): Promise<string | ArrayBuffer> {
  return (await requestApi(path, binary)).result as string | ArrayBuffer;
}

async function json<T = Payload>(path: string): Promise<T> {
  const body = await get(path) as string;
  if (!body.trim().startsWith('{')) { throw new Error('服务暂不可用，请稍后重试'); }
  const result = JSON.parse(body) as Reply<T>;
  if (result.code !== 0 || !result.data) { throw new Error('接口返回 ' + result.code + ' ' + result.message); }
  return result.data;
}

export enum FeedTab { Recommend, Popular, Ranking, Channel, Search }

export interface FeedPage {
  videos: VideoInfo[];
  hasMore: boolean;
  fallback: boolean;
}

const PAGE_SIZE: number = 20;

function videoPage(rows: Raw[], more: boolean, fallback: boolean = false): FeedPage {
  const videos = rows.filter((v: Raw) => !!v.bvid && !!v.pic && !!v.title).map((v: Raw) => new VideoInfo(v));
  return { videos: videos, hasMore: more && rows.length > 0, fallback: fallback };
}

export async function browse(section: FeedTab, query: string, rid: number, page: number,
  freshIndex: number, fallback: boolean, filters: Query = new Query()): Promise<FeedPage> {
  if (section === FeedTab.Search) {
    const data = await json(filters.path(query, page));
    return videoPage(data.result ?? [], data.numPages === undefined || page < data.numPages);
  }
  if (section === FeedTab.Ranking || section === FeedTab.Channel) {
    const data = await json('web-interface/ranking/v2?rid=' + (section === FeedTab.Ranking ? 0 : rid) + '&type=all');
    return videoPage(data.list ?? [], false);
  }
  if (section === FeedTab.Recommend && !fallback) {
    try {
      const result = await json('web-interface/index/top/feed/rcmd?ps=' + PAGE_SIZE + '&fresh_idx=' + freshIndex);
      const batch = videoPage(result.item ?? [], true);
      if (batch.videos.length || page > 1) { return batch; }
    } catch (err) {
      if (page > 1) { throw new Error((err as Error).message); }
      console.warn('Lili feed unavailable, using popular');
    }
  }
  const data = await json('web-interface/popular?ps=' + PAGE_SIZE + '&pn=' + page);
  const rows = data.list ?? [];
  return videoPage(rows, !(data.no_more ?? (rows.length < PAGE_SIZE)), section === FeedTab.Recommend);
}

export async function related(bvid: string): Promise<VideoInfo[]> {
  const path = 'web-interface/archive/related?bvid=' + encodeURIComponent(bvid);
  const rows = await json<Raw[]>(path);
  const seen = new Set<string>([bvid]);
  return videoPage(rows, false).videos.filter((v: VideoInfo) => {
    if (seen.has(v.bvid)) { return false; }
    seen.add(v.bvid);
    return true;
  });
}

export async function detail(bvid: string): Promise<VideoInfo> {
  const query = /^av[0-9]+$/.test(bvid) ? 'aid=' + bvid.substring(2) : 'bvid=' + encodeURIComponent(bvid);
  return new VideoInfo(await json('web-interface/view?' + query));
}
interface Representation { id: number; codecs: string; baseUrl: string }
interface Dash { video: Representation[] }
interface DashData { dash: Dash; is_preview?: number }
interface DashReply { data: DashData }
export interface Source { preview: boolean; url: string; quality: number; choices: number[] }

export function qualityLabel(id: number): string {
  switch (id) {
    case 16: return '360P';
    case 32: return '480P';
    case 64: return '720P';
    case 74: return '720P60';
    case 80: return '1080P';
    case 112: return '1080P+';
    case 116: return '1080P60';
    case 120: return '4K';
    default: return '自动';
  }
}

export async function stream(bvid: string, cid: number, dash: boolean, target: number, epId: number = 0): Promise<Source> {
  const path = 'player/playurl?bvid=' + encodeURIComponent(bvid) + '&cid=' + cid;
  const episode = 'player/web/playurl?ep_id=' + epId + '&cid=' + cid;
  if (dash) {
    const response: DashReply = epId ?
      { data: await pgc<DashData>(episode + '&qn=' + (target || 64) + '&fnval=16&fourk=1') } :
      JSON.parse(await get(path + '&qn=64&fnval=16&fourk=1') as string) as DashReply;
    const tracks = response.data.dash.video.filter((v: Representation) =>
      v.codecs.startsWith('avc1') && v.baseUrl.startsWith('https://'));
    const choices = Array.from(new Set<number>(tracks.map((v: Representation) => v.id))).sort((a: number, b: number) => b - a);
    if (!choices.length) { throw new Error('当前无 AVC 轨道'); }
    const quality = choices.includes(target) ? target : choices[0];
    response.data.dash.video = tracks.filter((v: Representation) => v.id === quality);
    const bytes = new util.TextEncoder().encodeInto(JSON.stringify(response));
    return { preview: !!response.data.is_preview, url: core.manifest(bytes.buffer as ArrayBuffer), quality: quality, choices: choices };
  }
  const options = '&qn=' + (target || 32) + '&fnval=1&platform=html5';
  const result = epId ? await pgc<Payload>(episode + options) : await json(path + options);
  if (epId && result.durl?.length !== 1) { throw new Error('暂无完整片源'); }
  const urls = result.durl;
  if (!urls?.length) { throw new Error('暂无可播放的游客片源'); }
  const link = urls[0];
  const mirror = link.backup_url?.find((s: string) => s.includes('.bilivideo.com/'));
  const actual = result.quality ?? 0;
  return { preview: !!result.is_preview, url: (mirror ?? link.url).replace('http:', 'https:'), quality: actual, choices: actual ? [actual] : [] };
}
export async function segment(cid: number, index: number): Promise<Line[]> {
  const bytes = await get('v2/dm/web/seg.so?type=1&oid=' + cid + '&segment_index=' + index, true) as ArrayBuffer;
  if (bytes.byteLength === 0) { return []; }
  return JSON.parse(core.decode(bytes)) as Line[];
}
