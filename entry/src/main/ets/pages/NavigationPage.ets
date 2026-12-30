import { CreatorScroll } from '../dynamic/CreatorControls';
import { HomeTransition } from '../motion/HomeTransition';
import { VideoRoute, VideoTarget } from '../player/VideoRoute';
import { ScrollPage } from '../ui/ScrollPage';
import { HuiScrollNavigation } from 'harmony_ui';
import { LibraryControls } from '../personal/LibraryControls';
import { Inbox } from '../messages/Inbox';
import { Timeline } from '../dynamic/Timeline';
import { VideoInfo } from '../data/Bili';

// Each push owns its scroll position and page state, even for repeated routes.
export class NavigationPage extends ScrollPage implements VideoRoute {
  recommendations?: VideoInfo[];
  recommendationOffset?: number;
  cover?: HomeTransition;
  remountsSource: boolean = false;
  coverFeed?: boolean;
  poster: string = '';
  posterAnchor: string = '';
  clicked: number = 0;
  readonly motion: HuiScrollNavigation = new HuiScrollNavigation();
  unlockPlayer?: () => boolean;
  blocksDismiss: () => boolean = () => false;
  private controls?: LibraryControls;
  get libraryControls(): LibraryControls {
    if (!this.controls) { this.controls = new LibraryControls(); }
    return this.controls;
  }
  articleId: string = '';
  section: string = '';
  folder: string = '';
  season: number = 0;
  inbox?: Inbox;
  timeline?: Timeline;
  private creatorScroll?: CreatorScroll;
  get creator(): CreatorScroll {
    if (!this.creatorScroll) { this.creatorScroll = new CreatorScroll(); }
    return this.creatorScroll;
  }
  target?: VideoTarget;
  video?: VideoInfo;
  cid: number = 0;
  ms: number = 0;

  private static sequence: number = 0;
  readonly id: number = ++NavigationPage.sequence;
  title: string;
  constructor(title: string = '') { super(); this.title = title; }
}
