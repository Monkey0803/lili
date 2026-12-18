import { requestApi, requestQr } from '../data/Transport';

interface NavInfo { isLogin: boolean; mid: number; uname: string; face: string }
interface NavResponse { code: number; data?: NavInfo }
interface Challenge { url: string; qrcode_key: string }
interface QrReply { code: number; data?: Challenge }
interface Status { refresh_token?: string; code: number; url?: string }
interface PollReply { code: number; data?: Status }
export interface Identity { uid: string; name: string; avatar: string }
export interface Session { refreshToken?: string; pending?: string; checkedAt?: number; profile: Identity; cookie: string }
export interface Poll { refreshToken?: string; code: number; cookie: string }

// Accept only the web session fields. Do not navigate to the callback URL or persist QR keys.
export function loginCookie(raw: string, callback: string): string {
  const fields = ['SESSDATA', 'bili_jct', 'DedeUserID', 'DedeUserID__ckMd5'];
  const result: string[] = [];
  const query = callback.split('#')[0].split(/[?&]/).slice(1);
  const parts = raw.split(/[;\r\n]|,(?=\s*[\w.-]+=)/).concat(query);
  for (const key of fields) {
    for (const pair of parts) {
      const field = pair.trim().replace(/^set-cookie:\s*/i, '');
      if (!field.startsWith(key + '=')) { continue; }
      const value = field.substring(key.length + 1).replace(/,/g, '%2C');
      // Preserve already escaped bytes, and reject quotes, separators and controls.
      if (!/^[\x21\x23-\x2B\x2D-\x3A\x3C-\x5B\x5D-\x7E]+$/.test(value)) { continue; }
      result.push(key + '=' + value);
      break;
    }
  }
  if (!result.length || !result[0].startsWith('SESSDATA=')) { throw new Error('未收到登录会话'); }
  return result.join('; ');
}

export async function generate(): Promise<Challenge> {
  const response = await requestQr();
  const reply = JSON.parse(response.result as string) as QrReply;
  if (reply.code !== 0 || !reply.data?.qrcode_key ||
    !/^https:\/\/(account|passport)\.bilibili\.com\//.test(reply.data.url)) {
    throw new Error('二维码不可用');
  }
  return reply.data;
}

export function responseCookies(cookies: string, header?: Object): string {
  const headers = (header ?? {}) as Record<string, string | string[]>;
  const setCookie = headers['set-cookie'] ?? headers['Set-Cookie'] ?? '';
  return String(cookies ?? '') + '\n' + (Array.isArray(setCookie) ? setCookie.join('\n') : setCookie);
}

export async function poll(key: string): Promise<Poll> {
  const response = await requestQr(key);
  const reply = JSON.parse(response.result as string) as PollReply;
  if (reply.code !== 0 || !reply.data) { throw new Error('查询失败'); }
  const code = reply.data.code;
  if (code !== 0) { return { code: code, cookie: '' }; }
  // A successful poll consumes the QR challenge. Do not retry it on a parsing error.
  const raw = responseCookies(response.cookies, response.header);
  const callback = reply.data.url ?? '';
  try {
    return { code: code, cookie: loginCookie(raw, callback), refreshToken: reply.data.refresh_token };
  } catch (_) {
    console.warn('Lili QR missing session header=' + raw.includes('SESSDATA=') +
      ' callback=' + callback.includes('SESSDATA='));
    return { code: code, cookie: '' };
  }
}

export async function identify(cookie: string): Promise<Identity | undefined> {
  const response = await requestApi('web-interface/nav', false, cookie);
  const reply = JSON.parse(response.result as string) as NavResponse;
  if (reply.code === -101 || (reply.code === 0 && reply.data?.isLogin === false)) { return undefined; }
  const data = reply.data;
  if (reply.code !== 0 || !data?.isLogin || !Number.isSafeInteger(data.mid) || data.mid <= 0 || !data.uname) {
    throw new Error('账号验证失败');
  }
  return { uid: String(data.mid), name: data.uname, avatar: (data.face ?? '').replace('http:', 'https:') };
}
