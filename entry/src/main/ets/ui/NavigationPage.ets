import { Inbox } from '../messages/Inbox';
import { Timeline } from '../dynamic/Timeline';
import { VideoInfo } from '../data/Bili';

export interface VideoTarget {
  bvid: string;
  title?: string;
  pic?: string;
  cid?: number;
  progress?: number;
  seasonId?: number;
}

// Each push owns its scroll position and page state, even for repeated routes.
export class NavigationPage {
  readonly scroller: Scroller = new Scroller();
  unlockPlayer?: () => boolean;
  blocksDismiss: () => boolean = () => false;
  refresh: () => void = () => {};
  section: string = '';
  folder: string = '';
  season: number = 0;
  inbox?: Inbox;
  timeline?: Timeline;
  target?: VideoTarget;
  video?: VideoInfo;
  cid: number = 0;
  ms: number = 0;

  private static sequence: number = 0;
  readonly id: number = ++NavigationPage.sequence;
  title: string;
  constructor(title: string = '') { this.title = title; }
}
