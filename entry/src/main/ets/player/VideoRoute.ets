import { VideoInfo } from '../data/Bili';

export interface VideoTarget {
  bvid: string;
  // Scoped to the originating component and its actual list row.
  anchor?: string;
  title?: string;
  pic?: string;
  cid?: number;
  // A feed hint must never override the saved part or a deliberate selection.
  hintCid?: number;
  progress?: number;
  explicitSeconds?: number;
  seasonId?: number;
  laterOrder?: string[];
}

// Only the player-owned portion of a navigation entry.
export interface VideoRoute {
  recommendations?: VideoInfo[];
  recommendationOffset?: number;
  clicked: number;
  unlockPlayer?: () => boolean;
  blocksDismiss: () => boolean;
  target?: VideoTarget;
  video?: VideoInfo;
  cid: number;
  ms: number;
}
