import { requestApi, postApi, uploadComment } from '../data/Transport';

interface WireReply {
  replies?: WireReply[];
  rpid: number;
  rpid_str?: string;
  member: Member;
  content: Content;
  like: number;
  action: number;
  rcount: number;
  ctime: number;
}
interface Member { uname: string; avatar: string; mid: string }
interface Emote { url: string }
export interface Picture { img_src: string; img_width: number; img_height: number; img_size: number }
interface Upload { image_url: string; image_width: number; image_height: number; img_size: number }
interface Content { message: string; pictures?: Picture[]; emote?: Record<string, Emote> }
export interface Fragment { text: string; url: string }

function mediaUrl(value: string = ''): string {
  const url = value.replace(/^(http:)?\/\//, 'https://');
  return /^https:\/\/[a-z0-9.-]+\.hdslb\.com\//i.test(url) ? url : '';
}

function fragments(text: string, icons?: Record<string, Emote>): Fragment[] {
  return text.split(/(\[[^\[\]\n]{1,80}\])/).filter((s: string) => s.length > 0)
    .map((s: string): Fragment => ({ text: s, url: mediaUrl(icons?.[s]?.url) }));
}
interface Cursor { next: number; is_end: boolean; all_count: number }
interface Page { count: number }
interface Envelope<T> { code: number; message: string; data?: T }
interface ReplyData { cursor?: Cursor; page?: Page; replies?: WireReply[] }
interface Published { reply?: WireReply }
interface FolderList { list?: Folder[] }
export interface Folder { attr?: number; media_count?: number; id: number; title: string; fav_state: number }
export interface Relation { like: boolean | number; favorite: boolean | number; coin: number; attention?: boolean | number }
interface Following { attribute: number }
export interface Batch { rows: CommentItem[]; next: number; total: number }

@Observed
export class CommentItem {
  id: string;
  author: string;
  avatar: string;
  text: string;
  pictures: string[];
  spans: Fragment[];
  preview: string[];
  likes: number;
  liked: boolean;
  children: number;
  date: string;
  constructor(row: WireReply) {
    this.id = row.rpid_str || String(row.rpid);
    this.author = row.member.uname;
    this.avatar = (row.member.avatar ?? '').replace('http:', 'https:');
    this.pictures = (row.content.pictures ?? []).map((pic: Picture) => mediaUrl(pic.img_src)).filter((s: string) => !!s);
    this.text = row.content.message || (this.pictures.length ? '' : '[其他内容]');
    this.spans = fragments(this.text, row.content.emote);
    this.preview = (row.replies ?? []).filter((r: WireReply) => !!r.member && !!r.content).slice(0, 2)
      .map((r: WireReply) => r.member.uname + '：' + (r.content.message || '[图片]'));
    this.likes = row.like ?? 0;
    this.liked = row.action === 1;
    this.children = row.rcount ?? 0;
    const date = new Date(row.ctime * 1000);
    this.date = date.getFullYear() + '-' + (date.getMonth() + 1) + '-' + date.getDate();
  }
}

export async function call<T>(path: string, fields?: Record<string, string>): Promise<T | undefined> {
  const response = fields ? await postApi(path, fields) : await requestApi(path);
  return decoded<T>(response.result as string);
}

function decoded<T>(body: string): T | undefined {
  if (!body.trim().startsWith('{')) { throw new Error('服务暂不可用，请稍后刷新'); }
  const result = JSON.parse(body) as Envelope<T>;
  if (result.code === -101 || result.code === -111) { throw new Error('请重新登录'); }
  if (result.code === 22115) { throw new Error('该用户已隐藏关注列表'); }
  if (result.code === -104) { throw new Error('硬币余额不足'); }
  if (result.code === 34005) { throw new Error('已达到该视频的投币上限'); }
  if (result.code !== 0) { throw new Error(result.message || '操作失败，请稍后重试'); }
  return result.data;
}

export async function comments(aid: number, next: number, root: string, newest: boolean): Promise<Batch> {
  const query = 'type=1&oid=' + aid;
  const path = root ? 'v2/reply/reply?' + query + '&root=' + root + '&pn=' + next + '&ps=20' :
    'v2/reply/main?' + query + '&mode=' + (newest ? 2 : 3) + '&next=' + next;
  const data = await call<ReplyData>(path);
  if (!data) { throw new Error('评论暂不可用'); }
  const rows = (data.replies ?? []).filter((v: WireReply) => !!v.member && !!v.content)
    .map((v: WireReply) => new CommentItem(v));
  const total = root ? (data.page?.count ?? rows.length) : (data.cursor?.all_count ?? rows.length);
  const cursor = root ? (next * 20 < total ? next + 1 : 0) :
    (data.cursor?.is_end ? 0 : data.cursor?.next ?? 0);
  return { rows: rows, total: total, next: rows.length && cursor !== next ? cursor : 0 };
}

export async function relation(aid: number, bvid: string): Promise<Relation> {
  const data = await call<Relation>('web-interface/archive/relation?aid=' + aid + '&bvid=' + encodeURIComponent(bvid));
  if (!data) { throw new Error('互动状态不可用'); }
  return data;
}

export async function following(mid: number): Promise<boolean> {
  const data = await call<Following>('relation?fid=' + mid);
  if (!data) { throw new Error('关注状态不可用'); }
  return [1, 2, 6].includes(data.attribute);
}

export async function folders(uid: string, aid: number = 0): Promise<Folder[]> {
  const data = await call<FolderList>('v3/fav/folder/created/list-all?up_mid=' + uid + (aid ? '&type=2&rid=' + aid : ''));
  return data?.list ?? [];
}

export async function saveFolders(aid: number, add: number[], remove: number[]): Promise<void> {
  await call<Object>('v3/fav/resource/batch-deal', {
    'resources': aid + ':2', 'add_media_ids': add.join(','), 'del_media_ids': remove.join(',')
  });
}

export async function like(aid: number, on: boolean): Promise<void> {
  await call<Object>('web-interface/archive/like', { 'aid': String(aid), 'like': on ? '1' : '2' });
}

export async function coin(aid: number, amount: number): Promise<void> {
  await call<Object>('web-interface/coin/add', { 'aid': String(aid), 'multiply': String(amount), 'select_like': '0' });
}

let followRevision: number = 0;

export function followingRevision(): number { return followRevision; }

export async function follow(mid: number, on: boolean): Promise<void> {
  await call<Object>('relation/modify', { 'fid': String(mid), 'act': on ? '1' : '2', 're_src': '11', 'gaia_source': 'web_main' });
  followRevision++;
}

export async function vote(aid: number, id: string, on: boolean): Promise<void> {
  await call<Object>('v2/reply/action', { 'type': '1', 'oid': String(aid), 'rpid': id, 'action': on ? '1' : '0' });
}

export async function uploadPicture(bytes: ArrayBuffer): Promise<Picture> {
  const result = await uploadComment(bytes);
  const file = decoded<Upload>(result.result as string);
  if (!file || !mediaUrl(file.image_url) || !(file.image_width > 0 && file.image_height > 0)) {
    throw new Error('图片上传结果无效');
  }
  return { img_src: file.image_url, img_width: file.image_width, img_height: file.image_height,
    img_size: file.img_size || bytes.byteLength / 1024 };
}

export async function publish(aid: number, text: string, root: string, parent: string, pictures: Picture[] = []): Promise<CommentItem | undefined> {
  const fields: Record<string, string> = { 'type': '1', 'oid': String(aid), 'message': text, 'plat': '1' };
  if (pictures.length) { fields['pictures'] = JSON.stringify(pictures); }
  if (root && parent) { fields['root'] = root; fields['parent'] = parent; }
  const data = await call<Published>('v2/reply/add', fields);
  return data?.reply?.member && data.reply.content ? new CommentItem(data.reply) : undefined;
}
