export const SHORT_SCROLL: EdgeEffectOptions = { alwaysEnabled: true };

// Accumulate intentional movement in one direction. Bounce and layout changes must not toggle chrome.
export class ScrollNavigation {
  private distance: number = 0;
  hidden: boolean = false;

  reset(): void {
    this.distance = 0;
    this.hidden = false;
  }

  move(delta: number, offset: number): boolean {
    if (offset <= 0) { this.reset(); return false; }
    if (this.distance * delta < 0) { this.distance = 0; }
    this.distance += delta;
    if (!this.hidden && offset >= 56 && this.distance >= 40) {
      this.hidden = true;
      this.distance = 0;
    } else if (this.hidden && this.distance <= -12) { this.reset(); }
    return this.hidden;
  }
}

export interface BarVisibility {
  topHidden: boolean;
  bottomHidden: boolean;
}

export function hiddenBars(scrolled: boolean, autoTop: boolean, autoBottom: boolean): BarVisibility {
  return { topHidden: scrolled && autoTop, bottomHidden: scrolled && autoBottom };
}
