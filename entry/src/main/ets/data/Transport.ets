import { rcp } from '@kit.RemoteCommunicationKit';
import { authenticatedForm, csrfToken } from './Form';
import { http } from '@kit.NetworkKit';

export const REFERER: string = 'https://www.bilibili.com/';
export const AGENT: string = 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
const API: string = 'https://api.bilibili.com/x/';
const PASSPORT: string = 'https://passport.bilibili.com/x/passport-login/web/';
let session: string = '';
export let sessionVersion: number = 0;

let rejected: (() => void) | undefined = undefined;
export function useSession(cookie: string, onRejected?: () => void): void {
  if (session !== cookie) { sessionVersion++; }
  session = cookie;
  rejected = onRejected;
}

export function requestApi(path: string, binary: boolean = false, cookie: string = session): Promise<http.HttpResponse> {
  if (path.startsWith('relation/same/followings?')) {
    path += '&csrf=' + encodeURIComponent(csrfToken(cookie));
  }
  return request(API + path, binary, cookie);
}

// 排行榜响应较大，按原始字节一次解码，并区分临时网络错误与明确的 HTTP 拒绝。
export function requestRanking(rid: number): Promise<http.HttpResponse> {
  return request(API + 'web-interface/ranking/v2?rid=' + rid + '&type=all', true, session,
    undefined, false, undefined, true);
}

export async function coverBytes(url: string): Promise<ArrayBuffer> {
  if (!/^https:\/\/[a-z0-9.-]+\.hdslb\.com\//i.test(url)) { throw new Error('封面不可用'); }
  return (await request(url + '@360w_360h_1c.webp', true, '')).result as ArrayBuffer;
}

export function requestQr(key: string = ''): Promise<http.HttpResponse> {
  const suffix = key ? 'poll?qrcode_key=' + encodeURIComponent(key) : 'generate';
  return request(PASSPORT + 'qrcode/' + suffix, false, '');
}

export function postApi(path: string, fields: Record<string, string>): Promise<http.HttpResponse> {
  return request(API + path, false, session, authenticatedForm(session, fields));
}

export async function uploadComment(bytes: ArrayBuffer): Promise<http.HttpResponse> {
  const parts: http.MultiFormData[] = [
    { name: 'csrf', contentType: 'text/plain', data: csrfToken(session) },
    { name: 'biz', contentType: 'text/plain', data: 'new_dyn' },
    { name: 'category', contentType: 'text/plain', data: 'daily' },
    { name: 'file_up', contentType: 'image/jpeg', remoteFileName: 'comment.jpg', data: bytes }
  ];
  return request(API + 'dynamic/feed/draw/upload_bfs', false, session, undefined, false, parts);
}

export async function messageRequest(path: string, fields?: Record<string, string>): Promise<string> {
  if (!session) { throw new Error('请重新登录'); }
  let url = API + path;
  if (path.startsWith('sys-msg/')) { url = 'https://message.bilibili.com/x/' + path; }
  if (path.startsWith('session_svr/') || path.startsWith('svr_sync/') || path.startsWith('web_im/')) {
    url = 'https://api.vc.bilibili.com/' + path;
  }
  const response = await request(url, false, session, fields ? authenticatedForm(session, fields, true) : undefined, true);
  return response.result as string;
}

const SEGMENT_URL: string = 'https://bsb.prts.cc/api/';

export async function requestSegments(bvid: string, cid: number, categories: string[]): Promise<string> {
  const url = SEGMENT_URL + 'skipSegments?videoID=' + encodeURIComponent(bvid) + '&cid=' + cid +
    '&categories=' + encodeURIComponent(JSON.stringify(categories));
  const reply = await request(url, false, '', undefined, false, undefined, true);
  const body = String(reply.result);
  if (reply.responseCode === 404 && body.trim() === 'Not Found' &&
    String(reply.header['content-type']).toLowerCase().startsWith('text/plain')) { return '[]'; }
  if (reply.responseCode !== 200) { throw new Error('片段查询失败'); }
  return body;
}

export async function writeSegment(vote: boolean, body: string): Promise<number> {
  const route = vote ? 'voteOnSponsorTime' : 'skipSegments';
  const reply = await request(SEGMENT_URL + route, false, '', body, false, undefined, true);
  return reply.responseCode;
}

async function request(url: string, binary: boolean, cookie: string, body?: string, messaging: boolean = false, parts?: http.MultiFormData[], returnStatus: boolean = false): Promise<http.HttpResponse> {
  const client = http.createHttp();
  try {
    const anonymous = url.startsWith(SEGMENT_URL);
    const headers: Record<string, string> = anonymous ? { 'Accept': 'application/json' } : { 'User-Agent': AGENT, 'Referer': REFERER };
    if (url.startsWith(API + 'polymer/web-dynamic/v1/feed/space?')) {
      const mid = url.match(/[?&]host_mid=(\d+)/);
      if (mid) {
        headers['Origin'] = 'https://space.bilibili.com';
        headers['Referer'] = 'https://space.bilibili.com/' + mid[1] + '/dynamic';
      }
    }
    if (messaging) {
      headers['Referer'] = 'https://message.bilibili.com/';
      headers['Origin'] = 'https://message.bilibili.com';
      headers['Accept'] = 'application/json';
    }
    if (!anonymous && cookie) { headers['Cookie'] = cookie; }
    if (body) { headers['Content-Type'] = anonymous ? 'application/json' : 'application/x-www-form-urlencoded'; }
    if (parts) { headers['Content-Type'] = 'multipart/form-data'; }
    const response = await client.request(url, {
      multiFormDataList: parts, method: body || parts ? http.RequestMethod.POST : http.RequestMethod.GET, extraData: body,
      header: headers, maxRedirects: 0, usingCache: false,
      expectDataType: binary ? http.HttpDataType.ARRAY_BUFFER : http.HttpDataType.STRING,
      connectTimeout: anonymous ? 3000 : 8000, readTimeout: anonymous ? 3000 : 12000
    });
    if (cookie && cookie === session && !binary && !url.startsWith(PASSPORT) && !url.startsWith(REFERER) &&
      url !== API + 'web-interface/nav' && (response.responseCode === 401 ||
      /^\s*\{\s*"code"\s*:\s*(-101|-111)\s*[,}]/.test(response.result as string))) {
      rejected?.();
    }
    if (!returnStatus && response.responseCode !== 200) { throw new Error('HTTP ' + response.responseCode); }
    return response;
  } catch (_) {
    if (parts) { throw new Error('图片上传失败，请稍后再试'); }
    throw new Error(body ? '操作结果未确认，请刷新核对后再试' : '网络请求失败，请稍后重试');
  } finally { client.destroy(); }
}

export async function pgc<T>(path: string, fields?: Record<string, string>): Promise<T> {
  const response = await request('https://api.bilibili.com/pgc/' + path, false, session,
    fields ? authenticatedForm(session, fields) : undefined);
  const reply = JSON.parse(response.result as string) as PgcReply<T>;
  const value = reply.result ?? reply.data;
  if (reply.code !== 0 || !value) {
    throw new Error(reply.code === -101 ? '请重新登录' : reply.message || '剧集服务暂不可用');
  }
  return value;
}
interface PgcReply<T> { code: number; message?: string; data?: T; result?: T }

export async function subtitleText(path: string): Promise<string> {
  const url = path.startsWith('//') ? 'https:' + path : path.replace(/^http:/, 'https:');
  if (!/^https:\/\/[a-z0-9.-]+\.(hdslb|bilibili)\.com\//i.test(url)) { throw new Error('字幕地址无效'); }
  return (await request(url, false, '')).result as string;
}

export function passportRequest(path: string, cookie: string, fields?: Record<string, string>): Promise<http.HttpResponse> {
  const url = path.startsWith('correspond/1/') ? REFERER + path : PASSPORT + path;
  return request(url, false, cookie, fields ? authenticatedForm(cookie, fields) : undefined);
}

export async function storyboardIndex(url: string): Promise<ArrayBuffer> {
  if (!/^https:\/\/[a-z0-9.-]+\.hdslb\.com\//i.test(url)) { throw new Error('无效预览地址'); }
  return (await request(url, true, '')).result as ArrayBuffer;
}

export async function heatData(aid: number, cid: number, bvid: string): Promise<string> {
  const url = 'https://bvc.bilivideo.com/pbp/data?r=loader&aid=' + aid + '&cid=' + cid + '&bvid=' + encodeURIComponent(bvid);
  return String((await request(url, false, '')).result);
}

export async function shortTarget(url: string): Promise<string> {
  if (!/^https:\/\/(b23\.tv|bili2233\.cn)\/[a-zA-Z0-9_-]{1,64}$/i.test(url)) { throw new Error('无效短链接'); }
  // NetworkKit reports CURLE_TOO_MANY_REDIRECTS for a 302 with maxRedirects=0.
  // Inspect the first hop without sending account cookies. ContentLink validates the destination.
  const client = rcp.createSession({
    headers: { 'User-Agent': AGENT },
    requestConfiguration: { transfer: { autoRedirect: false, timeout: { connectMs: 8000, transferMs: 12000 } } }
  });
  try {
    const response = await client.get(url);
    const location = response.headers['location'] ?? response.headers['Location'];
    if (![301, 302, 303, 307, 308].includes(response.statusCode) || typeof location !== 'string' || !location) {
      throw new Error('无法解析短链接');
    }
    return location;
  } finally { client.close(); }
}
