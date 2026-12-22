import { Part } from '../data/Bili';
import { EntryItem } from '../data/LibraryEntry';

// History is newest first. A removed episode must not shift the selection by one.
export function episodeTarget(parts: Part[], history: EntryItem[]): number {
  for (const item of history) {
    const index = parts.findIndex((part: Part) => part.epId === item.epId);
    if (index >= 0) { return Math.min(parts.length - 1, index + (item.progress < 0 ? 1 : 0)); }
  }
  return -1;
}

export function episodeColumns(width: number): number {
  return Math.max(1, Math.floor((width + 8) / 68));
}

export function episodeRows(start: number, end: number, stride: number): number[] {
  const rows: number[] = [];
  for (let i = start; i < end; i += stride) { rows.push(i); }
  return rows;
}

export function episodePageSize(count: number, columns: number): number {
  return columns * (count <= columns * 3 ? 3 : 2);
}

export function episodePages(count: number, columns: number): number[] {
  return episodeRows(0, count, episodePageSize(count, columns));
}
