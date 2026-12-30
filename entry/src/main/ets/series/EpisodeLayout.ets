import { Part } from '../data/Bili';
import { EntryItem } from '../data/LibraryEntry';

export const EPISODES_PER_GROUP: number = 30;

export function episodeGroup(index: number): number {
  return Math.floor(Math.max(0, index) / EPISODES_PER_GROUP) * EPISODES_PER_GROUP;
}

export function episodeLabel(part: Part): string {
  return part.episodeLabel || part.part;
}

export function groupLabel(parts: Part[], start: number): string {
  const end = Math.min(parts.length, start + EPISODES_PER_GROUP) - 1;
  const first = episodeLabel(parts[start]);
  return start === end ? first : first + '–' + episodeLabel(parts[end]);
}

// Numeric input refers to the displayed number, never to the array position.
export function searchEpisodes(parts: Part[], text: string): number[] {
  const query = text.trim().toLowerCase();
  const matches: number[] = [];
  if (!query) { return matches; }
  const numeric = /^[0-9]+$/.test(query);
  parts.forEach((part: Part, index: number) => {
    const label = episodeLabel(part).trim();
    const number = label.match(/^(?:第\s*)?([0-9]+)(?:\s*[集话話])?$/);
    if (numeric ? !!number && Number(number[1]) === Number(query) :
      (label + ' ' + (part.episodeTitle || part.part)).toLowerCase().includes(query)) {
      matches.push(index);
    }
  });
  return matches;
}

export function episodePercent(progress: number, duration: number): number {
  if (progress < 0) { return 100; }
  if (!progress || !Number.isFinite(duration) || duration <= 0) { return 0; }
  return Math.min(100, progress * 100 / duration);
}

// History is newest first. Ignore removed episodes and resolve the current cid by epId.
export function lastEpisode(parts: Part[], history: EntryItem[]): number {
  if (!history.length) { return -1; }
  const ids = new Set<number>(parts.map((part: Part) => part.epId ?? 0));
  return history.findIndex((row: EntryItem) => !!row.epId && ids.has(row.epId));
}

export function episodeTarget(parts: Part[], history: EntryItem[]): number {
  const row = history[lastEpisode(parts, history)];
  if (!row) { return -1; }
  const index = parts.findIndex((part: Part) => part.epId === row.epId);
  return Math.min(parts.length - 1, index + (row.progress < 0 ? 1 : 0));
}

export function episodeMarks(parts: Part[], history: EntryItem[]): number[] {
  const marks = new Map<number, number>();
  history.forEach((entry: EntryItem) => marks.set(entry.epId, entry.progress));
  return parts.map((part: Part) => marks.get(part.epId ?? 0) ?? 0);
}

export function episodeColumns(width: number, scale: number = 1): number {
  return Math.max(1, Math.floor((width + 8) / (62 * Math.max(1, Math.min(scale, 1.35)))));
}

export function episodeRows(start: number, end: number, stride: number): number[] {
  const rows: number[] = [];
  for (let i = start; i < end; i += stride) { rows.push(i); }
  return rows;
}

export function episodePages(count: number): number[] {
  return episodeRows(0, count, EPISODES_PER_GROUP);
}
