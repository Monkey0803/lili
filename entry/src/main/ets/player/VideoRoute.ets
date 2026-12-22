import { VideoInfo } from '../data/Bili';

export interface VideoTarget {
  bvid: string;
  title?: string;
  pic?: string;
  cid?: number;
  progress?: number;
  seasonId?: number;
}

// Only the player-owned portion of a navigation entry.
export interface VideoRoute {
  clicked: number;
  unlockPlayer?: () => boolean;
  blocksDismiss: () => boolean;
  target?: VideoTarget;
  video?: VideoInfo;
  cid: number;
  ms: number;
}
