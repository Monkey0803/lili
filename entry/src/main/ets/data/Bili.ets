import { signedQuery } from './Wbi';
import { coverUrl } from './CoverUrl';
import { Credits } from '../series/Progress';
import { plain, Query } from '../search/Query';
import { StartupCache } from './StartupCache';
import { isMediaUrl, mediaPrefix, routeId } from './MediaPrefix';
import { AGENT, REFERER, sessionVersion, pgc, requestApi, requestRanking } from './Transport';
import { util } from '@kit.ArkTS';
import core from 'liblili.so';

interface Owner { mid: number; name: string; face: string }
interface Stats { aid?: number; view: number; danmaku: number; like: number; coin: number; favorite: number; reply: number }
export interface Part { episodeLabel?: string; episodeTitle?: string; episodeBadge?: string; skip?: Credits; epId?: number; bvid?: string; aid?: number; cid: number; page: number; part: string; duration: number }
interface EpisodeRef { bvid?: string; cid?: number; title?: string; arc?: EpisodeTitle }
interface EpisodeTitle { title?: string }
interface Section { title?: string; episodes?: EpisodeRef[] }
interface Collection { id?: number; title?: string; sections?: Section[] }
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
export interface DanmakuMotion {
  x: number; y: number; endX: number; endY: number; duration: number; movement: number;
  delay: number; rotation: number; from: number; to: number;
}
export interface Line {
  at: number; text: string; color: string; id?: string; level?: number; sender?: string; motion?: DanmakuMotion;
}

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
  collectionId: number = 0;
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
    this.collectionId = v.ugc_season?.id ?? 0;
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
    this.pic = coverUrl(v.pic);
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

export enum FeedTab { Recommend, Popular, Ranking, Weekly, Classics, Desktop, Channel, Search }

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

interface Issue { number: number }
interface Issues { list: Issue[] }

async function curated(section: FeedTab, page: number, fresh: number): Promise<FeedPage> {
  const fields: Record<string, string> = { 'web_location': '333.934' };
  if (section === FeedTab.Weekly) {
    const issues = await json<Issues>('web-interface/popular/series/list?' + await signedQuery(fields));
    const issue = issues.list?.[page - 1];
    if (!issue) { return videoPage([], false); }
    const query = await signedQuery({ 'number': String(issue.number), 'web_location': '333.934' });
    const data = await json('web-interface/popular/series/one?' + query);
    return videoPage(data.list ?? [], page < issues.list.length);
  }
  if (section === FeedTab.Classics) {
    fields['page'] = String(page);
    fields['page_size'] = String(PAGE_SIZE);
    const data = await json('web-interface/popular/precious?' + await signedQuery(fields));
    const rows = data.list ?? [];
    return videoPage(rows, rows.length >= PAGE_SIZE);
  }
  const query = await signedQuery({ 'plat': '1', 'feed_version': 'V1', 'ps': '30', 'x_num': '3', 'y_num': '4',
    'fresh_idx': String(fresh), 'fresh_type': page > 1 ? '4' : (fresh > 1 ? '3' : '0') });
  const data = await json('web-interface/wbi/index/top/feed/rcmd?' + query);
  return videoPage(data.item ?? [], true);
}

export async function browse(section: FeedTab, query: string, rid: number, page: number,
  freshIndex: number, fallback: boolean, filters: Query = new Query(), active: () => boolean = () => true): Promise<FeedPage> {
  if (section === FeedTab.Weekly || section === FeedTab.Classics || section === FeedTab.Desktop) {
    return curated(section, page, freshIndex);
  }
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

let details: StartupCache<VideoInfo> | undefined;
let sources: StartupCache<DashReply> | undefined;

export function clearStartup(): void {
  details?.clear();
  sources?.clear();
  mediaPrefix.clear();
}

export function detail(bvid: string, warm: boolean = false): Promise<VideoInfo> {
  if (!details) { details = new StartupCache<VideoInfo>('detail'); }
  return details.request(sessionVersion + ':' + bvid, warm, () => fetchDetail(bvid));
}

async function fetchDetail(bvid: string): Promise<VideoInfo> {
  const query = /^av[0-9]+$/.test(bvid) ? 'aid=' + bvid.substring(2) : 'bvid=' + encodeURIComponent(bvid);
  return new VideoInfo(await json('web-interface/view?' + query));
}
interface Representation { backupUrl?: string[]; bandwidth: number; id: number; codecs: string; baseUrl: string; width: number; height: number }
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
interface Dash { audio?: Representation[]; video: Representation[] }
interface Translation { lang: string; title?: string; production_type?: number }
interface Languages { support?: boolean; items?: Translation[] }
interface Volume { measured_i: number; target_i: number; measured_tp: number; target_tp: number }
interface DashData {
  dash: Dash;
  is_preview?: number;
  language?: Languages;
  cur_language?: string;
  volume?: Volume;
}
export interface StreamChoice {
  host: string;
  audio: number;
  language?: string;
  audioOnly: boolean;
}
export interface StreamOptions {
  hosts: string[];
  tracks: number[];
  trackLabels: string[];
  languages: string[];
  languageLabels: string[];
  gain?: number;
}

function volumeGain(v?: Volume): number | undefined {
  if (!v || !Number.isFinite(v.measured_i) || !Number.isFinite(v.target_i) ||
    !Number.isFinite(v.measured_tp) || !Number.isFinite(v.target_tp) || v.measured_i >= 0 || v.target_i >= 0) {
    return undefined;
  }
  const db = Math.min(v.target_i - v.measured_i, v.target_tp - v.measured_tp);
  return Math.pow(10, Math.max(-20, Math.min(12, db)) / 20);
}

function mediaHosts(track: Representation): string[] {
  return Array.from(new Set<string>([track.baseUrl].concat(track.backupUrl ?? [])
    .filter((url: string) => isMediaUrl(url)).map((url: string) => url.split('/')[2])));
}

function pinHost(track: Representation, host: string): boolean {
  const url = [track.baseUrl].concat(track.backupUrl ?? [])
    .find((item: string) => isMediaUrl(item) && item.split('/')[2] === host);
  if (!url) { return false; }
  track.baseUrl = url;
  track.backupUrl = [];
  return true;
}

function streamOptions(data: DashData, primary: Representation, tracks: Representation[]): StreamOptions {
  const languages: string[] = [''];
  const labels: string[] = ['原声'];
  if (data.language?.support !== false) {
    for (const item of data.language?.items ?? []) {
      if (!item.lang || languages.includes(item.lang)) { continue; }
      languages.push(item.lang);
      labels.push((item.title?.trim() || item.lang) + (item.production_type === 2 ? '（AI）' : ''));
    }
  }
  if (data.cur_language && !languages.includes(data.cur_language)) {
    languages.push(data.cur_language);
    labels.push(data.cur_language);
  }
  return { hosts: mediaHosts(primary), tracks: tracks.map((a: Representation) => a.id),
    trackLabels: tracks.map((a: Representation) => 'AAC · ' + Math.round(a.bandwidth / 1000) + ' kbps'),
    languages: languages, languageLabels: labels, gain: volumeGain(data.volume) };
}
interface DashReply { cacheDir?: string; route?: number; agent?: string; referer?: string; code?: number; message?: string; data: DashData; prefixSize?: number }
export interface Source {
  options?: StreamOptions;
  language?: string;
  reserve?: (position: number, target: number, low: boolean, offline: boolean, duration: number) => void;
  bandwidth?: number;
  audioBandwidth?: number;
  audioUrl?: string;
  identity?: (name: string) => string;
  stats?: () => string;
  cached?: boolean;
  close?: () => void;
  verifyUrl?: string;
  upgrade?: number;
  initial?: number;
  low?: number;
  codec: number;
  codecs: number[];
  preview: boolean;
  url: string;
  quality: number;
  choices: number[]
}

function reserveFor(port: number): (position: number, target: number, low: boolean, offline: boolean,
  duration: number) => void {
  return (position: number, target: number, low: boolean, offline: boolean, duration: number): void => {
    core.setWindow(port, position, target, (low ? 1 : 0) + (offline ? 2 : 0), duration);
  };
}

interface ProgressiveRequest {
  progressive: RepresentationUrl;
  cacheDir: string;
  route: number;
  agent: string;
  referer: string;
}
interface RepresentationUrl { baseUrl: string }

// Attach only after a backup has won selection. Unused MP4 lookups own no listener.
export function reserveProgressive(source: Source, dir: string): Source {
  if (source.preview || !dir || !isMediaUrl(source.url)) { return source; }
  const request: ProgressiveRequest = { progressive: { baseUrl: source.url }, cacheDir: dir,
    route: routeId(), agent: AGENT, referer: REFERER };
  try {
    const url = core.manifest(new util.TextEncoder().encodeInto(JSON.stringify(request)).buffer as ArrayBuffer);
    const port = Number(url.split('/')[2].split(':')[1]);
    return { url: url, quality: source.quality, choices: source.choices, codec: source.codec, codecs: source.codecs,
      preview: false, reserve: reserveFor(port), stats: (): string => core.manifestStats(port),
      close: (): void => { core.closeManifest(port); } };
  } catch (_) { return source; }
}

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

async function dashInfo(bvid: string, cid: number, epId: number, target: number, warm: boolean, fresh: boolean = false, language?: string): Promise<DashReply> {
  const path = epId ? 'player/web/playurl?ep_id=' + epId + '&cid=' + cid :
    'player/playurl?bvid=' + encodeURIComponent(bvid) + '&cid=' + cid;
  const query = path + '&qn=' + (target || 120) + '&fnval=4048&fourk=1';
  if (!sources) { sources = new StartupCache<DashReply>('dash'); }
  const key = sessionVersion + ':' + routeId() + ':' + query + ':' + (language ?? 'default');
  const resolve = async (): Promise<DashReply> => {
    let pathWithLanguage = query;
    if (language !== undefined) {
      const fields: Record<string, string> = { 'bvid': bvid, 'cid': String(cid), 'qn': String(target || 120),
        'fnval': '4048', 'fourk': '1', 'cur_language': language };
      pathWithLanguage = epId ? query + '&cur_language=' + encodeURIComponent(language) :
        'player/wbi/playurl?' + await signedQuery(fields);
    }
    const reply: DashReply = epId ? { data: await pgc<DashData>(pathWithLanguage) } :
      JSON.parse(await get(pathWithLanguage) as string) as DashReply;
    if (language !== undefined && language !== (reply.data?.cur_language ?? '')) { throw new Error('原声翻译不可用'); }
    if (!epId && reply.code) { checkVideoReply(reply.code, reply.message ?? ''); }
    if (!reply.data?.dash?.video?.length) { throw new Error('没有可播放的轨道'); }
    if (!reply.data.is_preview && !epId) {
      const videos = preferRelay(reply.data.dash.video);
      const audio = preferRelay(reply.data.dash.audio ?? []);
      console.info('Lili relay mirrors video=' + videos + ' audio=' + audio);
    }
    return reply;
  };
  if (fresh) { sources.remove(key); return resolve(); }
  return sources.request(key, warm, resolve);
}

// Pick a server-provided mirror before creating the MPD. Once a track starts,
// Rust only switches between validated blocks of the same resource.
function preferRelay(tracks: Representation[]): number {
  let replaced = 0;
  for (const track of tracks) {
    if (isMediaUrl(track.baseUrl)) { continue; }
    const mirrors = track.backupUrl?.filter((url: string) => isMediaUrl(url));
    if (!mirrors?.length) { continue; }
    track.baseUrl = mirrors[0];
    track.backupUrl = mirrors.slice(1);
    replaced++;
  }
  return replaced;
}

function trackKey(track?: Representation): string {
  if (!track) { return ''; }
  return JSON.stringify([track.baseUrl].concat(track.backupUrl?.slice(0, 2) ?? []).sort());
}

function startTrack(tracks: Representation[], selected: Selection): Representation {
  if (selected.quality < 64) { return selected.track; }
  return tracks.find((v: Representation) => v.id === 32 && codecId(v.codecs) === selected.codec &&
    v.bandwidth > 0 && v.bandwidth < selected.track.bandwidth && v.baseUrl.startsWith('https://') &&
    core.supportsVideo(selected.codec, v.width, v.height)) ?? selected.track;
}

export async function warmStream(bvid: string, cid: number, epId: number, target: number, preferred: number): Promise<string> {
  const reply = await dashInfo(bvid, cid, epId, target, true);
  if (reply.data.is_preview) { return ''; }
  const tracks = reply.data.dash.video;
  const selected = selectVideo(tracks, target, preferred, core.supportsVideo);
  // SD episodes frequently fall back to MP4 before DASH consumes a byte.
  if (epId && selected.quality <= 32) { return ''; }
  return startTrack(tracks, selected).baseUrl;
}

export async function stream(bvid: string, cid: number, dash: boolean, target: number, epId: number = 0,
  preferred: number = 0, excluded: number = 0, accelerate: boolean = false, fresh: boolean = false,
  mpv: boolean = false, cacheDir: string = '', choice?: StreamChoice): Promise<Source> {
  const path = 'player/playurl?bvid=' + encodeURIComponent(bvid) + '&cid=' + cid;
  const episode = 'player/web/playurl?ep_id=' + epId + '&cid=' + cid;
  if (dash) {
    const response = await dashInfo(bvid, cid, epId, target, false, fresh, choice?.language);
    const tracks = response.data.dash.video;
    const selected = selectVideo(tracks, target, preferred, core.supportsVideo, excluded);
    const fast = !choice?.host && !mpv && accelerate && !excluded && !response.data.is_preview;
    const startup = fast ? startTrack(tracks, selected) : selected.track;
    const first = !epId && isMediaUrl(selected.track.baseUrl) && !isMediaUrl(startup.baseUrl) ? selected.track : startup;
    const pair = first !== selected.track;
    const audioTracks = (response.data.dash.audio ?? []).filter((v: Representation) =>
      v.codecs.startsWith('mp4a') && v.id > 0 && v.bandwidth > 0 && v.baseUrl.startsWith('https://'))
      .sort((a: Representation, b: Representation) => b.bandwidth - a.bandwidth);
    const audio = choice?.audio ? audioTracks.find((v: Representation) => v.id === choice.audio) : audioTracks[0];
    if (!audio) { throw new Error('没有可用的音轨'); }
    const primary = choice?.audioOnly ? audio : selected.track;
    const options = streamOptions(response.data, primary, audioTracks);
    const language = response.data.cur_language || '';
    if (choice?.host) {
      if (!pinHost(primary, choice.host)) { throw new Error('所选线路不可用'); }
      if (!choice.audioOnly) { pinHost(audio, choice.host); }
    }
    if (choice?.audioOnly) {
      return { options: options, language: language, preview: !!response.data.is_preview, url: audio.baseUrl,
        audioBandwidth: audio.bandwidth, quality: 0, choices: [], codec: 0, codecs: [] };
    }
    response.data.dash.audio = [audio];
    if (mpv) {
      return { options: options, language: language, preview: !!response.data.is_preview, url: selected.track.baseUrl, audioUrl: audio.baseUrl,
        quality: selected.quality, choices: selected.choices, codec: selected.codec, codecs: selected.codecs };
    }
    const identity = (name: string): string => trackKey(name === 'a' ? audio : name === 'v' ? first : selected.track);
    response.data.dash.video = pair ? [first, selected.track] : [first];
    // AVPlayer does not reliably propagate the MPD headers to HD segments.
    const relay = (!epId || selected.quality >= 64) && !response.data.is_preview &&
      isMediaUrl(selected.track.baseUrl) && isMediaUrl(first.baseUrl);
    console.info('Lili DASH relay=' + relay + ' low=' + isMediaUrl(first.baseUrl) +
      ' target=' + isMediaUrl(selected.track.baseUrl) + ' audio=' + (!!audio && isMediaUrl(audio.baseUrl)));
    response.cacheDir = relay ? cacheDir : '';
    response.route = routeId();
    response.agent = relay ? AGENT : undefined;
    response.referer = relay ? REFERER : undefined;
    const prefix = fast ? mediaPrefix.take(first.baseUrl) : undefined;
    response.prefixSize = prefix?.total;
    const bytes = new util.TextEncoder().encodeInto(JSON.stringify(response));
    let input = bytes.buffer as ArrayBuffer;
    if (prefix) {
      const joined = new Uint8Array(bytes.length + 1 + prefix.data.byteLength);
      joined.set(bytes);
      joined.set(new Uint8Array(prefix.data), bytes.length + 1);
      input = joined.buffer as ArrayBuffer;
    }
    const url = core.manifest(input);
    const port = Number(url.split('/')[2].split(':')[1]);
    const cached = !!prefix;
    const close = (): void => {
      const served = core.closeManifest(port);
      if (cached) { console.info('Lili servedPrefixBytes=' + served); }
    };
    return { options: options, language: language, preview: !!response.data.is_preview, url: url,
      reserve: relay ? reserveFor(port) : undefined,
      bandwidth: selected.track.bandwidth, audioBandwidth: audio?.bandwidth,
      identity: identity, stats: relay ? (): string => core.manifestStats(port) : undefined,
      cached: cached, close: cached || relay ? close : undefined,
      verifyUrl: pair ? (relay ? url + '/hd' : selected.track.baseUrl) : undefined,
      upgrade: pair ? selected.track.bandwidth : undefined, initial: pair ? first.bandwidth : undefined,
      low: pair ? first.id : undefined,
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
