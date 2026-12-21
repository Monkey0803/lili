import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';
import { passportRequest } from '../data/Transport';
import { Session, identify, loginCookie, responseCookies } from './Passport';

interface Result { code: number; data?: Payload }
interface Payload { refresh?: boolean; timestamp?: number; refresh_token?: string }

// Public encryption key used by the web passport correspondence endpoint.
const PUBLIC_KEY = 'MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQDLgd2OAkcGVtoE3ThUREbio0Eg' +
  'Uc/prcajMKXvkCKFCWhJYJcLkcM2DKKcSeFpD/j6Boy538YXnR6VhcuUJOhH2x71' +
  'nzPjfdTcqMz7djHum0qSZA0AyCBDABUqCrfNgCiJ00Ra7GmRj+YCK1NJEuewlb40' +
  'JNrRuoEUXpabUzGB8QIDAQAB';

async function correspondence(timestamp: number): Promise<string> {
  if (canIUse('SystemCapability.Security.CryptoFramework.Key.AsymKey')) {
    if (canIUse('SystemCapability.Security.CryptoFramework.Cipher')) {
      try {
        // @SuppressWarnings syscap
        const key = await cryptoFramework.createAsyKeyGenerator('RSA1024').convertKey({
          data: new util.Base64Helper().decodeSync(PUBLIC_KEY)
        }, null);
        // @SuppressWarnings syscap
        const cipher = cryptoFramework.createCipher('RSA1024|PKCS1_OAEP|SHA256|MGF1_SHA256');
        // @SuppressWarnings syscap
        await cipher.init(cryptoFramework.CryptoMode.ENCRYPT_MODE, key.pubKey, null);
        // @SuppressWarnings syscap
        const encrypted = await cipher.doFinal({ data: new util.TextEncoder().encodeInto('refresh_' + timestamp) });
        let path = 'correspond/1/';
        for (const byte of encrypted.data) { path += byte.toString(16).padStart(2, '0'); }
        return path;
      } catch (error) {
        console.error('Renewal.correspondence failed');
        throw error as Error;
      }
    }
  }
  throw new Error('Required system capability unavailable for correspondence');
}

// Only confirm with the new cookie after the replacement is verified and durably saved.
export async function renew(record: Session, save: (next: Session) => Promise<void>): Promise<Session> {
  if (!record.refreshToken) { return record; }
  const elapsed = Date.now() - (record.checkedAt ?? 0);
  const due = elapsed < 0 || elapsed >= 86400000;
  if (!record.pending && !due) { return record; }
  let next = record;
  // A lost confirmation response must not suppress future daily checks indefinitely.
  if (due) {
    const info = JSON.parse((await passportRequest('cookie/info', record.cookie)).result as string) as Result;
    if (info.code !== 0 || typeof info.data?.refresh !== 'boolean') { throw new Error('续期检查失败'); }
    if (!info.data.refresh) {
      record.checkedAt = Date.now();
      await save(record);
      console.info('Lili renewal current');
      if (!record.pending) { return record; }
    } else {
      const path = await correspondence(info.data.timestamp || Date.now());
      const html = (await passportRequest(path, record.cookie)).result as string;
      const csrf = html.match(/<div\s+id=["']1-name["']>\s*([\w-]+)\s*<\/div>/)?.[1];
      if (!csrf) { throw new Error('续期校验失败'); }
      const response = await passportRequest('cookie/refresh', record.cookie, {
        'refresh_csrf': csrf, 'refresh_token': record.refreshToken, 'source': 'main_web'
      });
      const result = JSON.parse(response.result as string) as Result;
      if (result.code !== 0 || !result.data?.refresh_token) { throw new Error('续期被拒绝'); }
      const cookie = loginCookie(responseCookies(response.cookies, response.header), '');
      const profile = await identify(cookie);
      if (!profile || profile.uid !== record.profile.uid || !cookie.includes('; bili_jct=')) {
        throw new Error('续期身份不匹配');
      }
      next = { profile: profile, cookie: cookie, refreshToken: result.data.refresh_token,
        pending: record.refreshToken, checkedAt: Date.now() };
      await save(next);
    }
  }
  if (next.pending) {
    try {
      const reply = await passportRequest('confirm/refresh', next.cookie, { 'refresh_token': next.pending });
      const result = JSON.parse(reply.result as string) as Result;
      if (result.code !== 0) { return next; }
      next.pending = undefined;
      await save(next);
      console.info('Lili renewal confirmed');
    } catch (_) { console.warn('Lili renewal confirmation deferred'); }
  }
  return next;
}
