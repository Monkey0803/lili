import { shortTarget } from '../data/Transport';

export interface ContentLink { kind: string; id: string; part?: number; seconds?: number }

export function contentLink(value: string): ContentLink | undefined {
  let input = value.trim();
  const direct = /^(av|uid|ss|ep|cv)\s*[:：]?\s*([1-9]\d{0,18})$/i.exec(input);
  if (direct) { return { kind: direct[1].toLowerCase(), id: direct[2] }; }
  if (/^BV[a-zA-Z0-9]{10}$/i.test(input)) { return { kind: 'bv', id: 'BV' + input.slice(2) }; }
  const embedded = /https?:\/\/[^\s，。】]+/i.exec(input);
  if (embedded) { input = embedded[0]; }
  const short = /^https?:\/\/(b23\.tv|bili2233\.cn)\/([a-zA-Z0-9_-]{1,64})(?:[?#/]|$)/i.exec(input);
  if (short) { return { kind: 'short', id: 'https://' + short[1] + '/' + short[2] }; }
  const page = /^https?:\/\/(?:(www|m|t|space)\.)?bilibili\.com\/([^?#]*)(?:[?#].*)?$/i.exec(input);
  if (!page) { return undefined; }
  const host = page[1]?.toLowerCase();
  const path = page[2].replace(/\/$/, '');
  if (/^\d{1,19}$/.test(path) && (host === 'space' || host === 't')) {
    return { kind: host === 'space' ? 'uid' : 'dynamic', id: path };
  }
  const volume = /^read\/readlist\/rl(\d{1,18})$/.exec(path);
  if (volume) { return { kind: 'volume', id: volume[1] }; }
  const post = /^(?:opus|dynamic)\/(\d{1,19})$/.exec(path);
  if (post) { return { kind: 'dynamic', id: post[1] }; }
  const item = /^(?:video|bangumi\/play|read)\/(BV[a-zA-Z0-9]{10}|(?:av|ss|ep|cv)\d{1,18})$/i.exec(path);
  if (!item) { return undefined; }
  const result = contentLink(item[1]);
  if (result) {
    result.part = Number(/[?&]p=(\d+)/.exec(input)?.[1] ?? 0);
    const time = /[?&]t=(\d{1,7})\b/.exec(input);
    if (time) { result.seconds = Number(time[1]); }
  }
  return result;
}

export async function resolveLink(link: ContentLink): Promise<ContentLink> {
  if (link.kind !== 'short') { return link; }
  const target = (await shortTarget(link.id)).trim();
  if (!/^https?:\/\/[^\s]+$/i.test(target)) { throw new Error('无法解析短链接'); }
  const next = contentLink(target);
  if (!next || next.kind === 'short') { throw new Error('无法解析短链接'); }
  return next;
}

class LinkInbox {
  private pending: string = '';
  listener?: (value: string) => void;
  acceptShare(values: string[]): void {
    const input = values.find((value: string) => !!contentLink(value));
    if (input) { this.accept(input); }
  }
  accept(input: string): void {
    if (!input || !contentLink(input)) { return; }
    this.pending = input;
    this.consume();
  }
  consume(): void {
    if (this.pending && this.listener) {
      const value = this.pending;
      this.pending = '';
      this.listener(value);
    }
  }
}

export const linkInbox = new LinkInbox();
