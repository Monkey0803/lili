// One instance per data set. Layout and spring callbacks are not user gestures.
export class Pagination {
  private first: number = 0;
  get firstVisible(): number { return this.first; }
  private last: number = -1;
  private remaining: number = 2;
  private moving: boolean = false;
  private requested: boolean = false;
  private automatic: boolean = false;

  reset(): void {
    // A refresh with the same visible indices need not fire onScrollIndex again.
    this.remaining = 2;
    this.stop();
  }

  range(first: number, last: number): void {
    this.first = first;
    this.last = last;
  }

  drag(delta: number): void {
    if (delta !== 0) { this.moving = delta > 0; }
  }

  stop(): void {
    this.moving = false;
    this.requested = false;
  }

  // Recommendation deduplication can cross multiple server pages in one append.
  skipDuplicate(): boolean {
    if (!this.automatic) { return true; }
    if (!this.remaining) { return false; }
    this.remaining--;
    return true;
  }

  // The caller checks busy, error and the server cursor before taking a request.
  take(count: number, lead: number = 4, reverse: boolean = false): boolean {
    if (this.last < 0) { return false; }
    if (reverse ? this.first > lead : this.last < count - 1 - lead) {
      this.requested = false;
      return false;
    }
    if (this.requested) { return false; }
    if (this.moving) {
      this.automatic = false;
      this.requested = true;
      this.remaining = 0;
      return true;
    }
    if (reverse || this.first > 0 || this.last < count - 1 || this.remaining <= 0) { return false; }
    this.automatic = true;
    this.remaining--;
    return true;
  }
}
