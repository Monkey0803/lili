import { signedQuery } from '../data/Wbi';
import { call } from '../social/Api';
import { plain } from '../search/Query';
import { coverUrl } from '../data/CoverUrl';

interface Word { words?: string }
interface Rich { text?: string; orig_text?: string }
interface SpanData { word?: Word; rich?: Rich }
interface Body { nodes?: SpanData[] }
interface Photo { src?: string; url?: string; live_url?: string }
interface Gallery { pics?: Photo[] }
interface Paragraph { text?: Body; heading?: Body; pic?: Gallery; code?: CodeBlock; blockquote?: Children }
interface CodeBlock { content: string }
interface Children { children?: Paragraph[] }
interface Content { paragraphs?: Paragraph[] }
interface Opus { content?: Content }
interface Collection { id?: number; name?: string }
interface Document { id: number; title: string; content?: string; type?: number; opus?: Opus; list?: Collection }
interface Op { insert?: string | Record<string, Photo> }
interface Delta { ops: Op[] }
export interface ArticleRef { id: number; title: string }
interface Volume { articles?: ArticleRef[]; list?: Collection }
export interface Block { text?: string; image?: string; motion?: string; heading?: boolean }

function asset(value?: string): string {
  const url = coverUrl(value ?? '');
  return /^https:\/\/[a-z0-9.-]+\.(hdslb\.com|bilivideo\.com|biliimg\.com)\//i.test(url) ? url : '';
}

export class Article {
  title: string = '';
  blocks: Block[] = [];
  volume: number = 0;

  private photo(pic: Photo): void {
    const url = asset(pic.url || pic.src);
    if (url) { this.blocks.push({ image: url, motion: asset(pic.live_url) }); }
  }

  private paragraph(row: Paragraph): void {
    const text = (row.heading?.nodes ?? row.text?.nodes ?? []).map((span: SpanData) =>
      span.word?.words || span.rich?.text || span.rich?.orig_text || '').join('') || row.code?.content;
    if (text?.trim()) { this.blocks.push({ text: text, heading: !!row.heading }); }
    row.pic?.pics?.forEach((pic: Photo) => this.photo(pic));
    row.blockquote?.children?.forEach((child: Paragraph) => this.paragraph(child));
  }

  private html(raw: string): void {
    const html = raw.replace(/<(script|style)\b[^>]*>[\s\S]*?<\/\1>/gi, '')
      .replace(/<br\s*\/?>|<\/(p|h[1-6]|div|li)>/gi, '\n');
    html.split(/(<img\b[^>]*>)/i).forEach((part: string) => {
      if (/^<img\b/i.test(part)) {
        this.photo({ src: /\sdata-src=["']([^"']+)/i.exec(part)?.[1] || /\ssrc=["']([^"']+)/i.exec(part)?.[1],
          live_url: /\sdata-live-url=["']([^"']+)/i.exec(part)?.[1] });
      } else {
        const text = plain(part).replace(/&nbsp;/gi, ' ').trim();
        if (text) { this.blocks.push({ text: text }); }
      }
    });
  }

  parse(data: Document): void {
    this.title = plain(data.title);
    this.volume = data.list?.id ?? 0;
    data.opus?.content?.paragraphs?.forEach((row: Paragraph) => this.paragraph(row));
    if (this.blocks.length || !data.content) { return; }
    if (data.type !== 3) { this.html(data.content); return; }
    const delta = JSON.parse(data.content) as Delta;
    delta.ops.forEach((op: Op) => {
      const item = op.insert;
      if (typeof item === 'string') {
        if (item.trim()) { this.blocks.push({ text: item }); }
      } else if (item) {
        Object.keys(item).forEach((key: string) => this.photo(item[key]));
      }
    });
  }

  async load(id: string): Promise<Article> {
    const fields: Record<string, string> = { 'id': id, 'gaia_source': 'main_web', 'web_location': '333.976' };
    const data = await call<Document>('article/view?' + await signedQuery(fields));
    if (!data || String(data.id) !== id) { throw new Error('专栏暂不可用'); }
    this.parse(data);
    if (!this.blocks.length) { throw new Error('暂不支持此格式'); }
    return this;
  }
}

export async function volume(id: string): Promise<ArticleRef[]> {
  const data = await call<Volume>('article/list/articles?id=' + id);
  const rows = data?.articles?.filter((row: ArticleRef) => row.id > 0 && !!row.title) ?? [];
  if (!rows.length) { throw new Error('文集暂不可用'); }
  return rows;
}
