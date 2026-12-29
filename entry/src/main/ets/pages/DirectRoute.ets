import { ContentLink, resolveLink } from '../search/ContentLink';
import { Part, detail, VideoInfo } from '../data/Bili';
import { VideoTarget } from '../player/VideoRoute';
import { detail as postDetail, Post } from '../dynamic/Activity';
import { pgc } from '../data/Transport';
import { Season, toVideo } from '../series/Series';

export class DirectRoute {
  target?: VideoTarget;
  info?: VideoInfo;
  collection: boolean = false;
  post?: Post;
  uid: string = '';
  season: number = 0;
  article: string = '';

  async resolve(input: ContentLink): Promise<void> {
    const link = await resolveLink(input);
    if (link.kind === 'dynamic') { this.post = await postDetail(link.id); }
    else if (link.kind === 'uid') { this.uid = link.id; }
    else if (link.kind === 'cv' || link.kind === 'volume') {
      this.article = link.id;
      this.collection = link.kind === 'volume';
    }
    else if (link.kind === 'ss') { this.season = Number(link.id); }
    else if (link.kind === 'ep') {
      const data = await pgc<Season>('view/web/season?ep_id=' + link.id);
      const video = toVideo(data);
      const part = video.parts.find((p: Part) => String(p.epId) === link.id);
      if (!part || !video.seasonId) { throw new Error('剧集不可用'); }
      this.info = video;
      this.target = { bvid: 'ep' + link.id, seasonId: video.seasonId, cid: part.cid, explicitSeconds: link.seconds };
    } else {
      const id = link.kind === 'av' ? 'av' + link.id : link.id;
      const video = await detail(id);
      const part = link.part ? video.parts[link.part - 1] : undefined;
      if (link.part && !part) { throw new Error('分集不存在'); }
      this.info = video;
      this.target = { bvid: video.bvid, cid: part?.cid, explicitSeconds: link.seconds };
    }
  }
}
