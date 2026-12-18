export const TYPES: string[] = ['视频', '用户', '专栏', '番剧', '影视'];
const KEYS: string[] = ['video', 'bili_user', 'article', 'media_bangumi', 'media_ft'];
export const VIDEO_ORDER: string[] = ['综合', '最多播放', '最新发布', '最多弹幕', '最多收藏', '最多评论'];
export const USER_ORDER: string[] = ['综合', '粉丝从高到低', '粉丝从低到高', '等级从高到低', '等级从低到高'];
export const ARTICLE_ORDER: string[] = ['综合', '最多阅读', '最新发布', '最多点赞', '最多评论'];
export const LENGTH: string[] = ['不限时长', '10 分钟内', '10–30 分钟', '30–60 分钟', '60 分钟以上'];
export const USERS: string[] = ['全部用户', 'UP 主', '普通用户', '认证用户'];
export const REGIONS: string[] = ['全部分区', '动画', '音乐', '舞蹈', '游戏', '知识', '科技', '运动', '汽车', '生活', '美食', '动物'];
const IDS: number[] = [0, 1, 3, 129, 4, 36, 188, 234, 223, 160, 211, 217];

export class Query {
  kind: number;
  order: number;
  limit: number;
  region: number;
  constructor(kind: number = 0, order: number = 0, limit: number = 0, region: number = 0) {
    this.kind = kind;
    this.order = order;
    this.limit = limit;
    this.region = region;
  }
  hasFilters(): boolean {
    return this.order !== 0 || this.limit !== 0 || this.region !== 0;
  }
  orders(): string[] {
    if (this.kind === 0) { return VIDEO_ORDER; }
    if (this.kind === 1) { return USER_ORDER; }
    return this.kind === 2 ? ARTICLE_ORDER : [];
  }
  path(term: string, page: number): string {
    let path = 'web-interface/wbi/search/type?search_type=' + KEYS[this.kind] +
      '&keyword=' + encodeURIComponent(term) + '&page=' + page;
    if (this.kind === 0) {
      if (this.order) { path += '&order=' + ['', 'click', 'pubdate', 'dm', 'stow', 'scores'][this.order]; }
      if (this.limit) { path += '&duration=' + this.limit; }
      if (this.region) { path += '&tids=' + IDS[this.region]; }
    } else if (this.kind === 1) {
      if (this.order) { path += '&order=' + (this.order <= 2 ? 'fans' : 'level') + '&order_sort=' + ((this.order - 1) % 2); }
      if (this.limit) { path += '&user_type=' + this.limit; }
    } else if (this.kind === 2 && this.order) {
      path += '&order=' + ['', 'click', 'pubdate', 'attention', 'scores'][this.order];
    }
    return path;
  }
}

export function plain(text: string = ''): string {
  return text.replace(/<[^>]+>/g, '').replace(/&amp;/g, '&').replace(/&quot;/g, '"')
    .replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&#39;/g, "'");
}
