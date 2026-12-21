import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';
import { requestApi } from './Transport';

interface Keys { img_url: string; sub_url: string }
interface Navigation { wbi_img?: Keys }
interface Response { data?: Navigation }

// WBI uses the filenames from nav, including the guest response with code -101.
const ORDER: number[] = [46, 47, 18, 2, 53, 8, 23, 32, 15, 50, 10, 31, 58, 3, 45, 35,
  27, 43, 5, 49, 33, 9, 42, 19, 29, 28, 14, 39, 12, 38, 41, 13];

function filename(url: string): string {
  return url.substring(url.lastIndexOf('/') + 1).split('.')[0];
}

export async function signedQuery(fields: Record<string, string>): Promise<string> {
  if (canIUse('SystemCapability.Security.CryptoFramework.MessageDigest')) {
    const nav = await requestApi('web-interface/nav');
    const images = (JSON.parse(nav.result as string) as Response).data?.wbi_img;
    if (!images) { throw new Error('暂时无法获取空间信息'); }
    const keys = filename(images.img_url) + filename(images.sub_url);
    const mix = ORDER.map((i: number) => keys.charAt(i)).join('');
    fields['wts'] = String(Math.floor(Date.now() / 1000));
    const query = Object.keys(fields).sort().map((key: string) =>
      key + '=' + encodeURIComponent(fields[key].replace(/[!'()*]/g, ''))).join('&');
    if (!canIUse('SystemCapability.Security.CryptoFramework')) { throw new Error('当前设备不支持空间请求'); }
    try {
      // @SuppressWarnings syscap
      const md = cryptoFramework.createMd('MD5');
      md.updateSync({ data: new util.TextEncoder().encodeInto(query + mix) });
      const hash = Array.from(md.digestSync().data).map((n: number) => n.toString(16).padStart(2, '0')).join('');
      return query + '&w_rid=' + hash;
    } catch (_) { throw new Error('空间请求处理失败'); }
  }
  throw new Error('Required system capability unavailable for signedQuery');
}
