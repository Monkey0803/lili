import { call } from '../social/Api';
import { plain, Query } from './Query';
import { count } from '../data/Bili';

interface Item {
  mid?: number; id?: number; season_id?: number;
  uname?: string; upic?: string; title?: string; image_urls?: string[]; cover?: string; author?: string;
  fans?: number; videos?: number; view?: number; areas?: string; styles?: string;
}
interface Page { result?: Item[]; numPages?: number }
export interface Results { rows: Hit[]; more: boolean }

export class Hit {
  id: string;
  title: string;
  image: string;
  subtitle: string;
  season: boolean = false;
  link: string = '';
  constructor(row: Item, kind: number) {
    this.title = plain(row.title);
    let pic = row.cover || '';
    if (kind === 1) {
      this.id = String(row.mid || '');
      this.title = plain(row.uname);
      pic = row.upic || '';
      this.subtitle = count(row.fans ?? 0) + ' 粉丝  ·  ' + (row.videos ?? 0) + ' 投稿';
    } else if (kind === 2) {
      this.id = String(row.id || '');
      this.subtitle = plain(row.author) + '  ·  ' + count(row.view ?? 0) + ' 阅读';
      pic = row.image_urls?.[0] || '';
      this.link = 'https://www.bilibili.com/read/cv' + this.id;
    } else {
      this.season = true;
      this.id = String(row.season_id || '');
      this.subtitle = [row.areas, row.styles].filter((s: string | undefined) => !!s).join(' · ');
    }
    this.image = pic.startsWith('//') ? 'https:' + pic : pic.replace('http:', 'https:');
  }
}

export async function lookup(term: string, page: number, query: Query): Promise<Results> {
  const data = await call<Page>(query.path(term, page));
  if (!data) { throw new Error('搜索暂不可用'); }
  const rows = (data.result ?? []).map((v: Item) => new Hit(v, query.kind))
    .filter((v: Hit) => /^[1-9]\d*$/.test(v.id) && !!v.title);
  return { rows: rows, more: page < (data.numPages ?? page) };
}
