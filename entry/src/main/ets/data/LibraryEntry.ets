export class EntryItem {
  link: string = '';
  unavailable: boolean = false;
  resourceType: number = 2;
  cloudKey: string = '';
  editable: boolean = false;
  seasonId: number = 0;
  epId: number = 0;
  id: string;
  title: string;
  cover: string;
  note: string;
  aid: number;
  cid: number;
  progress: number;
  viewed: number;
  constructor(id: string, title: string, cover: string = '', note: string = '', aid: number = 0,
    cid: number = 0, progress: number = 0, viewed: number = 0) {
    this.id = id;
    this.title = title;
    this.cover = (cover ?? '').replace('http:', 'https:');
    this.note = note;
    this.aid = aid;
    this.cid = cid;
    this.progress = progress;
    this.viewed = viewed;
  }
}

export function merge(rows: EntryItem[], incoming: EntryItem[]): EntryItem[] {
  const index = new Map<string, EntryItem>();
  rows.concat(incoming).forEach((v: EntryItem) => {
    const old = index.get(v.id);
    const best = !old || v.viewed > old.viewed ? v : old;
    if (old?.cloudKey || v.cloudKey) { best.cloudKey = old?.cloudKey || v.cloudKey; }
    index.set(v.id, best);
  });
  return Array.from(index.values()).sort((a: EntryItem, b: EntryItem) => b.viewed - a.viewed);
}
