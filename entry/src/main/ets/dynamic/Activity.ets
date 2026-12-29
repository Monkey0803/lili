import { browse, FeedTab, VideoInfo } from '../data/Bili';
import { signedQuery } from '../data/Wbi';
import { call } from '../social/Api';

interface Card { mid: string; name: string; face: string; sign: string; fans: number }
export interface Space { card: Card; archive_count: number; follower: number; following: boolean }
interface Author { mid: number; name: string; face: string; pub_time: string; pub_ts?: number }
interface TextBlock { text?: string }
interface Picture { url?: string; src?: string }
interface Opus { title?: string; summary?: TextBlock; pics?: Picture[] }
interface Draw { items?: Picture[] }
interface Archive { bvid: string; cover: string; title: string; duration_text?: string }
interface Major { opus?: Opus; draw?: Draw; archive?: Archive; article?: Opus }
interface Content { desc?: TextBlock; major?: Major }
interface Metric { count: number }
interface Stats { like?: Metric; comment?: Metric; forward?: Metric }
interface Modules { module_author?: Author; module_dynamic?: Content; module_stat?: Stats }
export interface RawPost { id_str: string; modules?: Modules; orig?: RawPost }
interface Stream { items?: RawPost[]; has_more?: boolean; offset?: string }
interface Detail { item?: RawPost }
interface Video { bvid: string; title: string; pic: string; length: string; mid: number }
interface ListData { vlist?: Video[] }
interface Pagination { count: number }
interface Uploads { list?: ListData; page?: Pagination }
export interface Batch { rows: Post[]; next: string; partial: boolean }

const ROOT: string = 'polymer/web-dynamic/v1/';
const FEATURES: string = 'itemOpusStyle,opusBigCover';
function url(value: string = ''): string {
  if (value.startsWith('//')) { return 'https:' + value; }
  return value.replace(/^http:/, 'https:');
}

export class Post {
  id: string = '';
  uid: string = '';
  name: string = '';
  avatar: string = '';
  time: string = '';
  title: string = '';
  text: string = '';
  pictures: string[] = [];
  bvid: string = '';
  cover: string = '';
  duration: string = '';
  likes: number = 0;
  replies: number = 0;
  shares: number = 0;
  original?: Post;

  constructor(raw?: RawPost, nested: boolean = false) {
    if (!raw) { return; }
    this.id = raw.id_str;
    const author = raw.modules?.module_author;
    this.uid = String(author?.mid || '');
    this.name = author?.name || '未知用户';
    this.avatar = url(author?.face);
    this.time = author?.pub_time || (author?.pub_ts ? new Date(author.pub_ts * 1000).toLocaleDateString() : '');
    const content = raw.modules?.module_dynamic;
    const major = content?.major;
    const opus = major?.opus ?? major?.article;
    this.title = major?.archive?.title || opus?.title || '';
    this.text = opus?.summary?.text || content?.desc?.text || '';
    this.pictures = (opus?.pics ?? major?.draw?.items ?? []).map((pic: Picture) => url(pic.url || pic.src))
      .filter((pic: string) => pic.startsWith('https://'));
    this.bvid = major?.archive?.bvid || '';
    this.cover = url(major?.archive?.cover);
    this.duration = major?.archive?.duration_text || '';
    const stats = raw.modules?.module_stat;
    this.likes = stats?.like?.count ?? 0;
    this.replies = stats?.comment?.count ?? 0;
    this.shares = stats?.forward?.count ?? 0;
    if (!nested && raw.orig?.modules) { this.original = new Post(raw.orig, true); }
    if (!this.title && !this.text && !this.pictures.length && !this.original) { this.text = '该内容暂不可用'; }
  }
}

function video(id: string, title: string, cover: string, duration: string): Post {
  const result = new Post();
  result.id = result.bvid = id;
  result.title = title;
  result.cover = url(cover);
  result.duration = duration;
  return result;
}

export async function space(uid: string): Promise<Space> {
  const data = await call<Space>('web-interface/card?mid=' + uid + '&photo=true');
  if (!data?.card || String(data.card.mid) !== uid) { throw new Error('UP 主资料不可用'); }
  data.card.face = url(data.card.face);
  return data;
}

export async function posts(uid: string, offset: string): Promise<Batch> {
  const path = uid ? 'feed/space?' + await signedQuery({
    'host_mid': uid, 'offset': offset, 'platform': 'web', 'web_location': '333.1387', 'features': FEATURES, 'timezone_offset': '-480'
  }) : 'feed/all?type=all&features=' + encodeURIComponent(FEATURES) + '&offset=' + encodeURIComponent(offset);
  const data = await call<Stream>(ROOT + path);
  if (!data?.items) { throw new Error('动态暂不可用'); }
  const next = data.offset || '';
  return { rows: data.items.filter((row: RawPost) => !!row.id_str).map((row: RawPost) => new Post(row)),
    next: data.has_more && next !== offset && next !== '-1' ? next : '', partial: false };
}

export async function detail(id: string): Promise<Post> {
  const data = await call<Detail>(ROOT + 'detail?id=' + encodeURIComponent(id) + '&features=' + encodeURIComponent(FEATURES));
  if (!data?.item?.modules || data.item.id_str !== id) { throw new Error('动态不可用或已删除'); }
  return new Post(data.item);
}

export async function uploads(uid: string, name: string, cursor: string, partial: boolean, keyword: string = ''): Promise<Batch> {
  const page = Number(cursor || '1');
  if (!partial) {
    try {
      const query = await signedQuery({ 'mid': uid, 'ps': '30', 'pn': String(page), 'order': 'pubdate', 'keyword': keyword });
      const data = await call<Uploads>('space/wbi/arc/search?' + query);
      const list = data?.list?.vlist;
      if (!list) { throw new Error('投稿暂不可用'); }
      const rows = list.filter((v: Video) => !!v.bvid && String(v.mid) === uid)
        .map((v: Video) => video(v.bvid, v.title, v.pic, v.length));
      const more = data?.page ? data.page.count > page * 30 : list.length === 30;
      return { rows: rows, next: more && list.length ? String(page + 1) : '', partial: false };
    } catch (e) {
      if (cursor || !name) { throw e as Error; }
    }
  }
  const result = await browse(FeedTab.Search, keyword ? name + ' ' + keyword : name, 0, page, 0, false);
  const rows = result.videos.filter((v: VideoInfo) => String(v.creator) === uid &&
    (!keyword || v.title.toLowerCase().includes(keyword.toLowerCase())))
    .map((v: VideoInfo) => video(v.bvid, v.title, v.pic, v.duration));
  return { rows: rows, next: result.hasMore ? String(page + 1) : '', partial: true };
}
