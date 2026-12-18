import { requestApi, requestQr } from '../data/Transport';

interface NavInfo { isLogin: boolean; mid: number; uname: string; face: string }
interface NavResponse { code: number; data?: NavInfo }
interface Challenge { url: string; qrcode_key: string }
interface QrReply { code: number; data?: Challenge }
interface Status { code: number; url?: string }
interface PollReply { code: number; data?: Status }
export interface Identity { uid: string; name: string; avatar: string }
export interface Session { profile: Identity; cookie: string }
export interface Poll { code: number; cookie: string }

// Accept only the web session fields. Do not navigate to the callback URL or persist QR/refresh tokens.
export function loginCookie(raw: string, callback: string): string {
  const fields = ['SESSDATA', 'bili_jct', 'DedeUserID', 'DedeUserID__ckMd5'];
  const result: string[] = [];
  const parts = raw.split(/[,;\r\n]/).concat(callback.split(/[?&]/).slice(1));
  for (const key of fields) {
    for (const pair of parts) {
      const field = pair.trim();
      if (!field.startsWith(key + '=')) { continue; }
      const value = field.substring(key.length + 1);
      if (!/^[A-Za-z0-9%._~+=\/-]+$/.test(value)) { continue; }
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

export async function poll(key: string): Promise<Poll> {
  const response = await requestQr(key);
  const reply = JSON.parse(response.result as string) as PollReply;
  if (reply.code !== 0 || !reply.data) { throw new Error('查询失败'); }
  const code = reply.data.code;
  return { code: code, cookie: code === 0 ? loginCookie(response.cookies ?? '', reply.data.url ?? '') : '' };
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
