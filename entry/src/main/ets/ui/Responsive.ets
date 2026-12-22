// Widths are measured inside the page safe area, in vp.
export const PANE_GAP: number = 12;
export const PLAYER_FOOTER: number = 144;
// Existing Settings content limit for reading surfaces.
export const READING_WIDTH: number = 720;

export function tileCount(width: number, minimum: number, gap: number): number {
  return Math.max(1, Math.floor((width + gap) / (minimum + gap)));
}

// Leave room for at least six 14fp title characters plus breathing room at default scale.
export function posterCount(width: number, gap: number, scale: number): number {
  return tileCount(width, 96 * Math.max(1, scale), gap);
}

// Keep a phone-sized detail pane alongside a 16:9 player. Reserve space
// below the frame for the danmaku row and scrollable video actions.
export function detailWidth(width: number, height: number, scale: number): number {
  const minimum = 320 * Math.max(1, Math.min(scale, 1.5));
  const video = 360;
  const gap = PANE_GAP;
  if (width < video + gap + minimum || height < video * 9 / 16 + PLAYER_FOOTER) { return 0; }
  return Math.min(READING_WIDTH, width - gap - video, Math.max(minimum, Math.round(width * 0.36)));
}

export function separateSeek(width: number, buttons: number, labelWidth: number): boolean {
  // Reserve two touch targets of travel, icon slots, gaps and outer padding.
  return width < buttons * 48 + labelWidth + 96 + (buttons + 1) * 4 + 20;
}
