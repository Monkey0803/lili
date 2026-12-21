import { Credits } from '../series/Progress';
import { plain, Query } from '../search/Query';
import { pgc, requestApi, requestRanking } from './Transport';
import { util } from '@kit.ArkTS';
import core from 'liblili.so';

interface Owner { mid: number; name: string; face: string }
interface Stats { aid?: number; view: number; danmaku: number; like: number; coin: number; favorite: number; reply: number }
export interface Part { episodeLabel?: string; episodeBadge?: string; skip?: Credits; epId?: number; bvid?: string; aid?: number; cid: number; page: number; part: string; duration: number }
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
  followLabel: string = '';
  followed: boolean = false;
  latestEpisode: number = 0;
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

export class VideoUnavailable extends Error {}

function checkVideoReply(code: number, message: string): void {
  if (code === -404 || /视频已删除|稿件已删除|视频不存在|稿件不存在|无权观看|没有观看权限|视频已失效|视频已下架/.test(message)) {
    throw new VideoUnavailable(message || '视频不可用');
  }
}

async function json<T = Payload>(path: string): Promise<T> {
  const body = await get(path) as string;
  if (!body.trim().startsWith('{')) { throw new Error('服务暂不可用，请稍后重试'); }
  const result = JSON.parse(body) as Reply<T>;
  if (result.code !== 0 && (path.startsWith('web-interface/view?') || path.startsWith('player/playurl?'))) {
    checkVideoReply(result.code, result.message);
  }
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

export const RANK_RESTRICTED: string = '榜单请求受限，请稍后重试';

interface RankSnapshot { rid: number; saved: number; rows: Raw[] }

// Only public card fields are cached, never the response, session, playback URLs or account data.
export function encodeRank(rid: number, items: VideoInfo[]): string {
  const rows = items.slice(0, 100).map((item: VideoInfo): Raw => {
    return { bvid: item.bvid, pic: item.pic, title: item.title, author: item.author,
      duration: item.duration, play: item.views };
  });
  const snapshot: RankSnapshot = { rid: rid, saved: Date.now(), rows: rows };
  return JSON.stringify(snapshot);
}

export function decodeRank(rid: number, value: string): VideoInfo[] {
  if (!value) { return []; }
  try {
    const snapshot = JSON.parse(value) as RankSnapshot;
    const age = Date.now() - snapshot.saved;
    if (snapshot.rid !== rid || !Number.isFinite(age) || age < 0 || age > 6 * 60 * 60 * 1000 ||
      !Array.isArray(snapshot.rows) || snapshot.rows.length > 100) { return []; }
    return videoPage(snapshot.rows, false).videos;
  } catch (_) { return []; }
}

async function rankingPage(rid: number, active: () => boolean): Promise<FeedPage> {
  for (let attempt = 0; attempt < 2; attempt++) {
    let status = 0;
    let reason = 'network';
    let reply: Reply<Payload> | undefined = undefined;
    try {
      const response = await requestRanking(rid);
      status = response.responseCode;
      if (status === 200) {
        reason = 'invalid-json';
        const bytes = new Uint8Array(response.result as ArrayBuffer);
        const body = util.TextDecoder.create('utf-8').decodeToString(bytes);
        reply = JSON.parse(body) as Reply<Payload>;
      } else { reason = 'http-' + status; }
    } catch (_) {
      // 请求失败或响应不完整时，只重试一次当前页面的只读请求。
    }
    if (!active()) { throw new Error('榜单已切换'); }
    if (reply && reply.code !== 0) {
      console.warn('Lili rank rid=' + rid + ' code=' + reply.code);
      throw new Error(reply.code === -352 ? RANK_RESTRICTED : '榜单服务暂不可用');
    }
    if (reply && Array.isArray(reply.data?.list)) {
      const result = videoPage(reply.data.list, false);
      if (result.videos.length) { return result; }
      reason = 'empty';
    }
    console.warn('Lili rank rid=' + rid + ' attempt=' + (attempt + 1) + ' reason=' + reason);
    if (status === 403 || status === 412 || status === 429) { throw new Error(RANK_RESTRICTED); }
    if (attempt > 0 || (status !== 0 && status !== 200 && status < 500)) { break; }
    await new Promise<void>((resolve) => { setTimeout(resolve, 500); });
    if (!active()) { throw new Error('榜单已切换'); }
  }
  throw new Error('榜单加载失败');
}

export async function browse(section: FeedTab, query: string, rid: number, page: number,
  freshIndex: number, fallback: boolean, filters: Query = new Query(), active: () => boolean = () => true): Promise<FeedPage> {
  if (section === FeedTab.Search) {
    const data = await json(filters.path(query, page));
    return videoPage(data.result ?? [], data.numPages === undefined || page < data.numPages);
  }
  if (section === FeedTab.Ranking || section === FeedTab.Channel) {
    return rankingPage(section === FeedTab.Ranking ? 0 : rid, active);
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
interface Representation { id: number; codecs: string; baseUrl: string; width: number; height: number }
export const CODECS: string[] = ['自动', 'AVC', 'HEVC', 'AV1'];

export function codecId(value: string): number {
  if (value.startsWith('avc1') || value.startsWith('avc3')) { return 1; }
  if (value.startsWith('hvc1') || value.startsWith('hev1')) { return 2; }
  return value.startsWith('av01') ? 3 : 0;
}

interface Selection { choices: number[]; quality: number; codecs: number[]; codec: number; track: Representation }

export function selectVideo(tracks: Representation[], target: number, preferred: number,
  supported: (id: number, width: number, height: number) => boolean, excluded: number = 0): Selection {
  const usable = tracks.filter((v: Representation) => {
    const id = codecId(v.codecs);
    return !!id && id !== excluded && !!v.id && QUALITIES.includes(v.id) && v.baseUrl.startsWith('https://') && supported(id, v.width, v.height);
  });
  const choices = Array.from(new Set<number>(usable.map((v: Representation) => v.id))).sort((a: number, b: number) => b - a);
  if (!choices.length) { throw new Error('没有可解码的视频轨道'); }
  const quality = choices.find((id: number) => !target || id <= target) ?? choices[choices.length - 1];
  const tier = usable.filter((v: Representation) => v.id === quality);
  const codecs = Array.from(new Set<number>(tier.map((v: Representation) => codecId(v.codecs)))).sort((a: number, b: number) => a - b);
  const codec = codecs.includes(preferred) ? preferred : codecs[0];
  const track = tier.find((v: Representation) => codecId(v.codecs) === codec) ?? tier[0];
  return { choices: choices, quality: quality, codecs: codecs, codec: codec, track: track };
}
interface Dash { video: Representation[] }
interface DashData { dash: Dash; is_preview?: number }
interface DashReply { code?: number; message?: string; data: DashData }
export interface Source { codec: number; codecs: number[]; preview: boolean; url: string; quality: number; choices: number[] }

export const QUALITIES: number[] = [0, 16, 32, 64, 74, 80, 112, 116, 120];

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

export async function stream(bvid: string, cid: number, dash: boolean, target: number, epId: number = 0,
  preferred: number = 0, excluded: number = 0): Promise<Source> {
  const path = 'player/playurl?bvid=' + encodeURIComponent(bvid) + '&cid=' + cid;
  const episode = 'player/web/playurl?ep_id=' + epId + '&cid=' + cid;
  if (dash) {
    const flags = '&qn=' + (target || 120) + '&fnval=4048&fourk=1';
    const response: DashReply = epId ?
      { data: await pgc<DashData>(episode + flags) } :
      JSON.parse(await get(path + flags) as string) as DashReply;
    if (!epId && response.code) { checkVideoReply(response.code, response.message ?? ''); }
    const selected = selectVideo(response.data.dash.video, target, preferred, core.supportsVideo, excluded);
    response.data.dash.video = [selected.track];
    const bytes = new util.TextEncoder().encodeInto(JSON.stringify(response));
    return { preview: !!response.data.is_preview, url: core.manifest(bytes.buffer as ArrayBuffer),
      quality: selected.quality, choices: selected.choices, codec: selected.codec, codecs: selected.codecs };
  }
  const options = '&qn=' + (target || 32) + '&fnval=1&platform=html5';
  const result = epId ? await pgc<Payload>(episode + options) : await json(path + options);
  if (epId && result.durl?.length !== 1) { throw new Error('暂无完整片源'); }
  const urls = result.durl;
  if (!urls?.length) { throw new Error('暂无可播放的游客片源'); }
  const link = urls[0];
  const mirror = link.backup_url?.find((s: string) => s.includes('.bilivideo.com/'));
  const actual = result.quality ?? 0;
  return { codec: 1, codecs: [1], preview: !!result.is_preview, url: (mirror ?? link.url).replace('http:', 'https:'), quality: actual, choices: actual ? [actual] : [] };
}
export async function segment(cid: number, index: number): Promise<Line[]> {
  const bytes = await get('v2/dm/web/seg.so?type=1&oid=' + cid + '&segment_index=' + index, true) as ArrayBuffer;
  if (bytes.byteLength === 0) { return []; }
  return JSON.parse(core.decode(bytes)) as Line[];
}
