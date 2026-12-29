import { VideoInfo, Part } from '../data/Bili';
import { EntryItem } from '../data/LibraryEntry';

export interface ResumePoint {
  part: number;
  position: number;
}

// A route can specify a part even when resume is disabled.
export function resumePoint(video: VideoInfo, enabled: boolean, cid: number, position: number,
  history: () => EntryItem[], explicitSeconds?: number): ResumePoint {
  if (explicitSeconds !== undefined) { position = explicitSeconds * 1000; }
  else if (!enabled) { position = 0; }
  else if (!video.seasonId && !cid && !position) {
    const saved = history().find((item: EntryItem) => item.id === video.bvid);
    if (saved && saved.progress > 0) {
      position = saved.progress * 1000;
      cid = saved.cid;
    }
  }
  const index = video.parts.findIndex((part: Part) => part.cid === cid);
  if (index < 0 && cid && cid !== video.cid) { position = 0; }
  return { part: Math.max(0, index), position: position };
}

// undefined skips the write. -1 is the persisted completion marker.
export function watchProgress(ready: boolean, position: number, duration: number, preview: boolean,
  done: boolean): number | undefined {
  if (!ready || position < 1000) { return undefined; }
  if (!preview && (done || (duration > 0 && position >= duration - 1000))) { return -1; }
  return Math.floor(position / 1000);
}
