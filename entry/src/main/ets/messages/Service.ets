import { JSON as json, util } from '@kit.ArkTS';
import { messageRequest } from '../data/Transport';
import { signedQuery } from '../data/Wbi';

export const CATEGORIES: string[] = ['回复我的', '@我的', '收到的赞', '系统通知', '私信'];
export const DIRECT: number = 4;
const WEB: string = 'build=0&mobi_app=web';
const SESSIONS: string = 'session_svr/v1/session_svr/';
type Id = string | number | bigint;
interface Response<T> { code: number; data?: T }
interface Actor { nickname?: string; avatar?: string; mid?: Id }
interface Subject {
  title?: string; source_content?: string; target_reply_content?: string; root_reply_content?: string;
  uri?: string; native_uri?: string; business?: string;
}
interface Notice {
  id: Id; item?: Subject; user?: Actor; users?: Actor[]; counts?: number;
  reply_time?: number; at_time?: number; like_time?: number;
}
interface Cursor { id: Id; time: number; is_end: boolean }
interface Feed { items?: Notice[]; cursor?: Cursor }
interface Likes { latest?: Feed; total?: Feed }
interface SystemRow { id: Id; cursor?: Id; title: string; content: string; time_at: string }
interface Counts { reply?: number; at?: number; like?: number; sys_msg?: number }
interface Unread {
  follow_unread?: number; unfollow_unread?: number; unfollow_push_msg?: number;
  biz_msg_follow_unread?: number; biz_msg_unfollow_unread?: number; custom_unread?: number;
}
interface Card { name?: string; face?: string; pic_url?: string }
interface Session {
  talker_id: Id; session_type: number; session_ts: Id; unread_count?: number; biz_msg_unread_count?: number;
  account_info?: Card; last_msg?: Chat; is_intercept?: number; is_trust?: number;
}
interface Sessions { session_list?: Session[]; has_more?: boolean | number }
interface Chat { msg_key?: Id; msg_seqno?: Id; msg_type: number; sender_uid: Id; content: string; timestamp: number }
interface History { messages?: Chat[]; has_more?: boolean | number }
interface Body { content?: string; web?: string; title?: string; url?: string }
interface Sent { msg_key: Id }
let serial: number = 0;
export class Message {
  key: string = String(++serial);
  id: string = '';
  uid: string = '';
  title: string = '';
  avatar: string = '';
  text: string = '';
  quote: string = '';
  date: string = '';
  video: string = '';
  dynamic: string = '';
  unread: number = 0;
  image: string = '';
}
export interface Batch { rows: Message[]; next: string }

async function read<T>(path: string, fields?: Record<string, string>): Promise<T | undefined> {
  const raw = await messageRequest(path, fields);
  if (!raw.trim().startsWith('{')) { throw new Error('消息服务暂不可用'); }
  const result = json.parse(raw, undefined, { bigIntMode: json.BigIntMode.PARSE_AS_BIGINT }) as Response<T>;
  if (result.code === -101 || result.code === -111) { throw new Error('请重新扫码登录'); }
  if (result.code !== 0) { throw new Error('请求未成功，请稍后重试'); }
  return result.data;
}

function digits(id?: Id): string {
  return id && /^[1-9]\d*$/.test(String(id)) ? String(id) : '';
}
function time(seconds?: number): string {
  if (!seconds) { return ''; }
  const d = new Date(seconds * 1000);
  return (d.getMonth() + 1) + '/' + d.getDate() + ' ' + String(d.getHours()).padStart(2, '0') + ':' +
    String(d.getMinutes()).padStart(2, '0');
}
function imageUrl(value: string = ''): string {
  return /^https?:\/\/([a-z0-9-]+\.)*(hdslb\.com|biliimg\.com|bilibili\.com)\//i.test(value) ?
    value.replace(/^http:/, 'https:') : '';
}
function body(raw: string): Body {
  try {
    const parsed = JSON.parse(raw) as Body;
    if (parsed && typeof parsed === 'object') { return parsed; }
  } catch (_) {}
  return { content: raw };
}
export async function badges(): Promise<number[]> {
  const values = await Promise.all([
    read<Counts>('msgfeed/unread?' + WEB + '&web_location=333.1365').catch(() => undefined),
    read<Unread>(SESSIONS + 'single_unread?' + WEB + '&unread_type=0&web_location=333.1365').catch(() => undefined)
  ]);
  const a = values[0] as Counts | undefined;
  const b = values[1] as Unread | undefined;
  return [a?.reply ?? 0, a?.at ?? 0, a?.like ?? 0, a?.sys_msg ?? 0, (b?.follow_unread ?? 0) +
    (b?.unfollow_unread ?? 0) + (b?.unfollow_push_msg ?? 0) + (b?.biz_msg_follow_unread ?? 0) +
    (b?.biz_msg_unfollow_unread ?? 0) + (b?.custom_unread ?? 0)];
}

function notice(v: Notice, kind: number): Message {
  const m = new Message();
  const actor = v.user ?? v.users?.[0];
  const subject = v.item;
  m.id = digits(v.id);
  m.uid = digits(actor?.mid);
  m.avatar = imageUrl(actor?.avatar);
  m.title = actor?.nickname || '哔哩哔哩用户';
  if (kind === 2 && (v.counts ?? 0) > 1) { m.title += ' 等 ' + v.counts + ' 人'; }
  m.date = time(v.reply_time || v.at_time || v.like_time);
  m.text = subject?.source_content || subject?.title || subject?.business || CATEGORIES[kind];
  m.quote = [subject?.target_reply_content, subject?.root_reply_content, subject?.title]
    .find((s: string | undefined) => !!s && s !== m.text) ?? '';
  const links = [subject?.uri || '', subject?.native_uri || ''];
  for (const link of links) {
    m.video = link.match(/(?:\/video\/|\/)(BV[a-zA-Z0-9]{10}|av[0-9]+)(?:[?#/]|$)/)?.[1] ?? '';
    m.dynamic = link.match(/(?:t\.bilibili\.com\/|\/opus\/|bilibili:\/\/dynamic\/)(\d+)/)?.[1] ?? '';
    if (m.video || m.dynamic) { break; }
  }
  return m;
}

async function notices(kind: number, cursor: string): Promise<Batch> {
  if (kind === 3) {
    const list = await read<SystemRow[]>('sys-msg/query_notify_list?' + WEB +
      '&web_location=333.40164&page_size=20' + (cursor ? '&cursor=' + cursor : '')) ?? [];
    const items = list.map((v: SystemRow) => {
      const m = new Message();
      m.id = digits(v.id) || digits(v.cursor);
      m.title = v.title || '系统通知';
      m.date = v.time_at || '';
      const data = body(v.content || '');
      m.text = data.web || data.content || v.content || '';
      return m;
    });
    return { rows: items, next: list.length >= 20 ? digits(list[list.length - 1].cursor) : '' };
  }
  const key = ['reply', 'at', 'like'][kind];
  const path = 'msgfeed/' + key + '?' + WEB + '&platform=web&web_location=333.40164' + cursor;
  let page: Feed | undefined;
  let rows: Notice[] = [];
  if (kind === 2) {
    const likes = await read<Likes>(path);
    page = likes?.total;
    if (!cursor) { rows = likes?.latest?.items ?? []; }
  } else { page = await read<Feed>(path); }
  const c = page?.cursor;
  const next = c && !c.is_end && digits(c.id) ? '&id=' + digits(c.id) + (c.time ? '&' + key + '_time=' + c.time : '') : '';
  return { rows: rows.concat(page?.items ?? []).map((v: Notice) => notice(v, kind)), next: next };
}

function chat(v: Chat): Message {
  const m = new Message();
  m.id = digits(v.msg_key) || digits(v.msg_seqno);
  m.uid = digits(v.sender_uid);
  m.date = time(v.timestamp);
  const data = body(v.content || '');
  if (v.msg_type === 1) { m.text = data.content || '[文字消息]'; }
  else if (v.msg_type === 2) { m.image = imageUrl(data.url); m.text = '[图片]'; }
  else if (v.msg_type === 5) { m.text = '[消息已撤回]'; }
  else { m.text = data.title || '[暂不支持的消息类型]'; }
  return m;
}

function oldest(values: string[]): string {
  return values.filter((s: string) => !!s).sort((a: string, b: string) => a.length - b.length || a.localeCompare(b))[0] || '';
}
async function conversations(cursor: string): Promise<Batch> {
  const params: Record<string, string> = { 'session_type': '1', 'group_fold': '1', 'unfollow_fold': '0',
    'sort_rule': '2', 'size': '20', 'build': '0', 'mobi_app': 'web' };
  if (cursor) { params['end_ts'] = cursor; }
  const data = await read<Sessions>(SESSIONS + 'get_sessions?' + await signedQuery(params));
  const list = data?.session_list ?? [];
  const users = list.filter((v: Session) => v.session_type === 1 && !!digits(v.talker_id) && (!v.is_intercept || !!v.is_trust));
  const ids = users.filter((v: Session) => !v.account_info).map((v: Session) => digits(v.talker_id));
  const cards = ids.length ? await read<Record<string, Card>>('polymer/pc-electron/v1/user/cards?' + WEB +
    '&uids=' + ids.join(',')).catch(() => undefined) : undefined;
  const rows = users.map((v: Session) => {
    const m = new Message();
    m.uid = m.id = digits(v.talker_id);
    const card = v.account_info ?? cards?.[m.uid];
    m.title = card?.name || 'UID ' + m.uid;
    m.avatar = imageUrl(card?.face || card?.pic_url);
    m.unread = (v.unread_count ?? 0) + (v.biz_msg_unread_count ?? 0);
    if (v.last_msg) {
      const last = chat(v.last_msg);
      m.text = last.text;
      m.date = last.date;
    }
    return m;
  });
  return { rows: rows, next: data?.has_more ? oldest(list.map((v: Session) => digits(v.session_ts))) : '' };
}

export async function messages(kind: number, peer: string, cursor: string): Promise<Batch> {
  if (kind !== DIRECT) { return notices(kind, cursor); }
  if (!peer) { return conversations(cursor); }
  const params: Record<string, string> = { 'talker_id': peer, 'session_type': '1', 'size': '20',
    'sender_device_id': '1', 'web_location': '333.1296', 'build': '0', 'mobi_app': 'web' };
  if (cursor) { params['end_seqno'] = cursor; }
  const data = await read<History>('svr_sync/v1/svr_sync/fetch_session_msgs?' + await signedQuery(params));
  const list = data?.messages ?? [];
  return { rows: list.map(chat).reverse(),
    next: data?.has_more ? oldest(list.map((v: Chat) => digits(v.msg_seqno))) : '' };
}

export async function sendText(uid: string, peer: string, text: string, valid: () => boolean): Promise<Message> {
  if (!digits(uid) || !digits(peer) || uid === peer || !text.trim()) { throw new Error('私信参数无效'); }
  const device = util.generateRandomUUID();
  const query = await signedQuery({ 'w_sender_uid': uid, 'w_receiver_id': peer, 'w_dev_id': device,
    'statistics': '{"appId":100}' });
  if (!valid()) { throw new Error('会话已切换'); }
  const content: Body = { content: text };
  const stamp = Math.floor(Date.now() / 1000);
  const data = await read<Sent>('web_im/v1/web_im/send_msg?' + query, {
    'build': '0', 'mobi_app': 'web', 'msg[sender_uid]': uid, 'msg[receiver_id]': peer, 'msg[receiver_type]': '1',
    'msg[msg_type]': '1', 'msg[msg_status]': '0', 'msg[dev_id]': device, 'msg[timestamp]': String(stamp),
    'msg[new_face_version]': '1', 'msg[content]': JSON.stringify(content), 'from_firework': '0'
  });
  if (!digits(data?.msg_key)) { throw new Error('发送结果未确认，请刷新核对'); }
  const m = new Message();
  m.id = digits(data?.msg_key);
  m.uid = uid;
  m.text = text;
  m.date = time(stamp);
  return m;
}
