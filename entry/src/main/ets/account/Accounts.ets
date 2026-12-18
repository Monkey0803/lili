import { Identity, Session, identify, generate, poll, loginCookie } from './Passport';
import { Vault } from './Vault';
import { renew } from './Renewal';
import { useSession } from '../data/Transport';

interface AccountIndex { uids: string[]; current: string }

@Observed
export class Accounts {
  profiles: Identity[] = [];
  current: string = '';
  message: string = '';
  expired: boolean = false;
  renewal: string = '';
  private retryUid: string = '';
  busy: boolean = false;
  available: boolean = false;
  scanning: boolean = false;
  sms: boolean = false;
  qr: string = '';
  status: string = '';
  remaining: number = 0;
  removed: (uid: string) => void = () => {};
  changed: () => void = () => {};
  private vault: Vault = new Vault();
  private epoch: number = 0;
  private countdown: number = -1;
  private timer: number = -1;
  private verifiedAt: number = 0;

  private activate(session?: Session): void {
    this.retryUid = '';
    this.expired = false;
    this.renewal = '';
    this.current = session?.profile.uid ?? '';
    this.verifiedAt = Date.now();
    useSession(session?.cookie ?? '', () => this.resume(true));
    this.changed();
  }

  private async writeIndex(list: Identity[], uid: string): Promise<void> {
    const index: AccountIndex = { uids: list.map((item: Identity) => item.uid), current: uid };
    await this.vault.save('index', JSON.stringify(index));
  }

  private async read(uid: string): Promise<Session | undefined> {
    if (!/^\d+$/.test(uid)) { return undefined; }
    const raw = await this.vault.read('account.' + uid);
    if (!raw) { return undefined; }
    const session = JSON.parse(raw) as Session;
    if (session.profile.uid !== uid || !session.cookie.startsWith('SESSDATA=')) {
      throw new Error('账号记录无效');
    }
    return session;
  }

  async restore(): Promise<void> {
    if (this.busy) { return; }
    this.busy = true;
    this.message = '';
    try {
      const raw = await this.vault.read('index');
      const list: Identity[] = [];
      let active: Session | undefined = undefined;
      if (raw) {
        const index = JSON.parse(raw) as AccountIndex;
        for (const uid of index.uids) {
          const session = await this.read(uid);
          if (session) {
            list.push(session.profile);
            if (uid === index.current) { active = session; }
          }
        }
      }
      this.profiles = list;
      this.available = true;
      if (active) {
        let checked: Identity | undefined;
        try { checked = await identify(active.cookie); }
        catch (_) {
          this.message = '暂时无法验证登录，已保留账号，联网后将重试';
          this.activate();
          this.retryUid = active.profile.uid;
          return;
        }
        if (!checked || checked.uid !== active.profile.uid) {
          await this.expire(active.profile.uid);
          return;
        }
        const profile: Identity = checked;
        active.profile = profile;
        this.profiles = list.map((item: Identity) => item.uid === profile.uid ? profile : item);
      }
      this.activate(active);
      if (active) { await this.refresh(active); }
      console.info('Lili accounts restored count=' + list.length + ' active=' + !!active);
    } catch (_) {
      this.available = false;
      this.message = '安全存储不可用，请解锁设备后重试';
      this.activate();
    } finally { this.busy = false; }
  }

  private async expire(uid: string): Promise<void> {
    if (uid === this.current || !this.current) {
      this.activate();
      this.expired = true;
    }
    this.message = '账号登录已过期，请重新登录';
    console.info('Lili session expired');
    await this.vault.remove('account.' + uid);
    this.profiles = this.profiles.filter((item: Identity) => item.uid !== uid);
    await this.writeIndex(this.profiles, this.current);
  }

  async choose(uid: string): Promise<void> {
    if (this.busy || this.scanning || this.sms || !this.available) { return; }
    this.busy = true;
    this.message = '';
    try {
      if (!uid) {
        await this.writeIndex(this.profiles, '');
        this.activate();
        return;
      }
      const record = await this.read(uid);
      const profile = record ? await identify(record.cookie) : undefined;
      if (!profile || !record || profile.uid !== uid) {
        await this.expire(uid);
        return;
      }
      record.profile = profile;
      await this.writeIndex(this.profiles, uid);
      this.profiles = this.profiles.map((item: Identity) => item.uid === uid ? profile : item);
      this.activate(record);
      await this.refresh(record);
      this.message = '已切换至 ' + profile.name;
    } catch (_) {
      this.message = '账号验证或切换失败，请重试';
    } finally { this.busy = false; }
  }

  async remove(uid: string): Promise<void> {
    if (this.busy || this.scanning || this.sms || !this.available) { return; }
    this.busy = true;
    this.message = '';
    try {
      await this.vault.remove('account.' + uid);
      this.removed(uid);
      if (this.current === uid) { this.activate(); }
      this.profiles = this.profiles.filter((item: Identity) => item.uid !== uid);
      await this.writeIndex(this.profiles, this.current);
      this.message = '已从本机移除';
    } catch (_) { this.message = '移除未完成，请重试'; }
    finally { this.busy = false; }
  }

  async resume(force: boolean = false): Promise<void> {
    if (this.busy || this.sms || this.scanning || !this.available) { return; }
    if (!this.current && this.retryUid) { await this.choose(this.retryUid); return; }
    const uid = this.current;
    if (!uid || (!force && Date.now() - this.verifiedAt < 300000)) { return; }
    this.busy = true;
    try {
      const record = await this.read(uid);
      if (!record) { await this.expire(uid); return; }
      const identity = await identify(record.cookie);
      if (identity?.uid !== uid) { await this.expire(uid); return; }
      this.verifiedAt = Date.now();
      await this.refresh(record);
    } catch (_) {
      this.renewal = '暂时无法验证账号，稍后重试';
    } finally { this.busy = false; }
  }

  private async refresh(record: Session): Promise<void> {
    const uid = record.profile.uid;
    try {
      const next = await renew(record, async (updated: Session) => {
        await this.vault.save('account.' + uid, JSON.stringify(updated));
      });
      if (next.cookie !== record.cookie) { useSession(next.cookie, () => this.resume(true)); }
      this.renewal = next.pending ? '已更新登录，稍后确认' :
        (next.refreshToken ? '已启用自动续期' : '此会话无续期凭据，到期前请重新扫码登录');
    } catch (_) {
      this.renewal = '暂时无法检查续期，已保留登录，稍后重试';
    }
  }

  cancel(): void {
    this.epoch++;
    clearTimeout(this.timer);
    clearInterval(this.countdown);
    this.scanning = false;
    this.sms = false;
    this.qr = '';
    this.remaining = 0;
  }

  private failed(message: string): void {
    this.cancel();
    this.message = message;
  }

  startSms(): void {
    if (this.busy || !this.available) { return; }
    this.cancel();
    this.message = '';
    this.sms = true;
  }

  async finishSms(raw: string, refreshToken: string = ''): Promise<void> {
    if (!this.sms || this.busy) { return; }
    const cookie = loginCookie(raw, '');
    if (!cookie.includes('; bili_jct=')) { return; }
    this.busy = true;
    try { await this.accept(cookie, this.epoch, refreshToken); }
    finally { this.busy = false; }
  }

  async scan(): Promise<void> {
    if (this.busy || !this.available) { return; }
    this.cancel();
    const token = this.epoch;
    this.message = '';
    this.status = '正在获取二维码';
    this.scanning = true;
    try {
      const challenge = await generate();
      if (token !== this.epoch) { return; }
      this.qr = challenge.url;
      this.status = '等待扫码';
      this.remaining = 180;
      const expiry = Date.now() + 180000;
      this.countdown = setInterval(() => {
        this.remaining = Math.max(0, Math.ceil((expiry - Date.now()) / 1000));
        if (!this.remaining) { this.failed('二维码已过期，请重新获取'); }
      }, 1000);
      this.check(challenge.qrcode_key, token, 0);
    } catch (_) {
      if (token === this.epoch) { this.failed('获取二维码失败，请重试'); }
    }
  }

  private async check(key: string, token: number, errors: number): Promise<void> {
    if (token !== this.epoch) { return; }
    try {
      const reply = await poll(key);
      if (token !== this.epoch) { return; }
      if (reply.code === 0) {
        if (!reply.cookie) { this.failed('已确认登录，但未收到有效会话，请重新登录'); return; }
        clearInterval(this.countdown);
        this.qr = '';
        this.status = '正在验证账号';
        await this.accept(reply.cookie, token, reply.refreshToken);
        return;
      }
      if (reply.code === 86038) { this.failed('二维码已过期，请重新获取'); return; }
      if (reply.code !== 86101 && reply.code !== 86090) { this.failed('登录未完成，请重新登录'); return; }
      const next = reply.code === 86090 ? '已扫码，请在手机上确认' : '等待扫码';
      if (this.status !== next || this.remaining === 180) { console.info('Lili QR state=' + reply.code); }
      this.status = next;
      this.timer = setTimeout(() => this.check(key, token, 0), 2500);
    } catch (_) {
      if (token !== this.epoch) { return; }
      if (errors >= 2) { this.failed('无法确认登录，请稍后重试'); return; }
      this.status = '连接中断，正在重试';
      this.timer = setTimeout(() => this.check(key, token, errors + 1), 3000);
    }
  }

  private async accept(cookie: string, token: number, refreshToken: string = ''): Promise<void> {
    const method = this.sms ? 'SMS' : 'QR';
    let saving = false;
    try {
      const profile = await identify(cookie);
      if (token !== this.epoch) { return; }
      if (!profile) { this.failed('登录未生效，请重新登录'); return; }
      saving = true;
      this.busy = true;
      const session: Session = { profile: profile, cookie: cookie, refreshToken: refreshToken };
      const existing = this.profiles.some((item: Identity) => item.uid === profile.uid);
      const list = this.profiles.filter((item: Identity) => item.uid !== profile.uid);
      list.unshift(profile);
      await this.vault.save('account.' + profile.uid, JSON.stringify(session));
      try { await this.writeIndex(list, profile.uid); }
      catch (_) {
        if (!existing) { await this.vault.remove('account.' + profile.uid); }
        this.failed('保存账号失败，请重试');
        return;
      }
      this.profiles = list;
      this.cancel();
      this.activate(session);
      await this.refresh(session);
      this.message = '登录成功';
      console.info('Lili ' + method + ' login verified');
    } catch (_) {
      if (token === this.epoch) { this.failed('账号验证或安全保存失败，请重新登录'); }
    } finally { if (saving) { this.busy = false; } }
  }
}
