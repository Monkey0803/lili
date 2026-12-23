import { Pagination } from '../ui/Pagination';
import { badges, CATEGORIES, Message, messages, sendText } from './Service';

@Observed
export class Inbox {
  entrance: number = 0;
  readonly pagination: Pagination = new Pagination();
  uid: string = '';
  kind: number = -1;
  counts: number[] = CATEGORIES.map(() => 0);
  rows: Message[] = [];
  peer: string = '';
  name: string = '';
  draft: string = '';
  next: string = '';
  busy: boolean = false;
  sending: boolean = false;
  failedMore: boolean = false;
  error: string = '';
  sentError: string = '';
  scroll: (bottom: boolean) => void = () => {};
  private token: number = 0;

  title(): string { return this.name || CATEGORIES[this.kind] || '消息中心'; }

  reset(uid: string = ''): void {
    this.uid = uid;
    this.counts = CATEGORIES.map(() => 0);
    this.sending = false;
    this.enter(-1);
  }

  enter(kind: number, session?: Message): void {
    if (this.sending) { return; }
    this.token++;
    this.pagination.reset();
    this.kind = kind;
    this.rows = [];
    this.peer = session?.uid || '';
    this.name = session?.title || '';
    this.draft = '';
    this.next = '';
    this.error = '';
    this.sentError = '';
    this.busy = false;
    if (this.uid) { this.load(); }
  }

  async load(more: boolean = false): Promise<void> {
    if (!this.uid || this.busy || this.sending || (more && !this.next)) { return; }
    if (!more) { this.pagination.reset(); }
    const stamp = ++this.token;
    this.busy = true;
    this.error = '';
    const cursor = more ? this.next : '';
    try {
      if (this.kind < 0) {
        const counts = await badges();
        if (stamp === this.token) { this.counts = counts; }
        return;
      }
      const page = await messages(this.kind, this.peer, cursor);
      if (stamp !== this.token) { return; }
      const existing: Message[] = more ? this.rows : [];
      const seen = new Set<string>(existing.map((v: Message) => v.id));
      const incoming = page.rows.filter((v: Message) => {
        if (!v.id || seen.has(v.id)) { return false; }
        seen.add(v.id);
        return true;
      });
      this.rows = this.peer ? incoming.concat(existing) : existing.concat(incoming);
      if (!more && !this.peer && this.rows.length) { this.entrance++; }
      this.next = page.next === cursor ? '' : page.next;
      this.sentError = '';
      if (!more) { this.scroll(!!this.peer); }
      console.info('Lili inbox kind=' + this.kind + ' chat=' + !!this.peer + ' count=' + this.rows.length);
    } catch (e) {
      if (stamp === this.token) { this.failedMore = more; this.error = (e as Error).message === '请重新登录' ? '请重新登录' : '加载失败'; }
    } finally { if (stamp === this.token) { this.busy = false; } }
  }

  async send(): Promise<void> {
    const text = this.draft.trim();
    if (!this.uid || !this.peer || !text || this.busy || this.sending || this.sentError) { return; }
    const stamp = this.token;
    const target = this.peer;
    const owner = this.uid;
    const valid = (): boolean => this.token === stamp && owner === this.uid && target === this.peer;
    this.sending = true;
    try {
      const sent = await sendText(owner, target, text, valid);
      if (!valid()) { return; }
      this.rows = this.rows.concat([sent]);
      this.draft = '';
      this.scroll(true);
    } catch (_) {
      if (valid()) { this.sentError = '发送未确认，请刷新核对后再试'; }
    } finally { if (valid()) { this.sending = false; } }
  }
}
