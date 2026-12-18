import { call } from '../social/Api';
import { Recent } from '../personal/Recent';

interface Word { keyword?: string; show_name?: string; value?: string; term?: string }
interface Ranking { top_list?: Word[]; list?: Word[] }
interface Tags { tag?: Word[] }
interface Suggestions { result?: Tags }

function unique(items: Word[]): string[] {
  const values = items.map((v: Word) => (v.keyword || v.show_name || v.value || v.term || '').trim());
  return Array.from(new Set<string>(values.filter((v: string) => !!v)));
}

@Observed
export class Discovery {
  visible: boolean = false;
  editing: boolean = false;
  history: string[] = [];
  hot: string[] = [];
  hints: string[] = [];
  pending: boolean = false;
  error: boolean = false;
  private epoch: number = 0;
  private timer: number = -1;
  private term: string = '';
  private uid: string = '';
  private recent: Recent = new Recent();

  bind(recent: Recent, uid: string): void {
    this.close();
    this.recent = recent;
    this.uid = uid;
    this.history = recent.terms(uid);
  }

  close(): void {
    this.epoch++;
    clearTimeout(this.timer);
    this.visible = false;
    this.editing = false;
    this.hints = [];
    this.hot = [];
    this.term = '';
  }

  input(text: string, force: boolean = false): void {
    const term = text.trim();
    if (this.visible && this.term === term && !force) { return; }
    this.term = term;
    this.visible = true;
    this.editing = false;
    this.hints = [];
    this.error = false;
    this.pending = true;
    const token = ++this.epoch;
    clearTimeout(this.timer);
    if (!term) { this.fetch('', token); }
    else if (!this.recent.setting(this.uid, 'suggest', true)) { this.pending = false; }
    else { this.timer = setTimeout(() => this.fetch(term, token), 280); }
  }

  private async fetch(term: string, token: number): Promise<void> {
    try {
      let items: string[] = [];
      if (term) {
        const data = await call<Suggestions>('web-interface/suggest?term=' + encodeURIComponent(term) +
          '&highlight=0&spmid=333.1365&web_location=333.1365');
        items = unique(data?.result?.tag ?? []);
      } else {
        const data = await call<Ranking>('v2/search/trending/ranking?limit=30');
        items = unique((data?.top_list ?? []).concat(data?.list ?? []));
      }
      if (token !== this.epoch) { return; }
      if (term) { this.hints = items; } else { this.hot = items; }
      console.info('Lili discovery suggestions=' + !!term + ' count=' + items.length);
    } catch (_) { if (token === this.epoch) { this.error = true; } }
    finally { if (token === this.epoch) { this.pending = false; } }
  }

  remember(text: string): void {
    const term = text.trim();
    if (!term || !this.recent.setting(this.uid, 'searchLog', true)) { return; }
    this.history = [term].concat(this.history.filter((s: string) => s.toLowerCase() !== term.toLowerCase())).slice(0, 20);
    this.recent.saveTerms(this.uid, this.history);
  }

  remove(term: string): void {
    this.history = term ? this.history.filter((s: string) => s !== term) : [];
    this.recent.saveTerms(this.uid, this.history);
    if (!this.history.length) { this.editing = false; }
  }
}
