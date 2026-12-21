import { huiIsUserScroll } from 'harmony_ui';
import { Pagination } from './Pagination';

// Range changes also occur during layout and flings. Only a drag unlocks a new request after auto-fill.
export class PagedList implements AttributeModifier<ListAttribute> {
  private pages: Pagination;
  private check: () => void;
  private reverse: boolean;
  private scroll?: (delta: number, state: ScrollState) => void;

  constructor(pages: Pagination, check: () => void, reverse: boolean = false,
    scroll?: (delta: number, state: ScrollState) => void) {
    this.pages = pages;
    this.check = check;
    this.reverse = reverse;
    this.scroll = scroll;
  }

  applyNormalAttribute(list: ListAttribute): void {
    let manual = false;
    list.onScrollIndex((first: number, last: number) => {
      this.pages.range(first, last);
      this.check();
    })
      .onScrollStop(() => {
        this.pages.stop();
        this.scroll?.(0, ScrollState.Idle);
      })
      .onWillScroll((_delta: number, _state: ScrollState, source: ScrollSource) => {
        manual = huiIsUserScroll(source);
      })
      .onDidScroll((delta: number, state: ScrollState) => {
        if (!manual) { return; }
        if (state === ScrollState.Scroll) {
          this.pages.drag(this.reverse ? -delta : delta);
          this.check();
        }
        this.scroll?.(delta, state);
      });
  }
}
