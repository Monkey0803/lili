export function panPosition(initial: number, dx: number, width: number, duration: number): number {
  const change = dx / width * Math.min(120000, duration);
  return Math.max(0, Math.min(duration, initial + change));
}

export function panLevel(initial: number, dy: number, height: number): number {
  return Math.max(0, Math.min(1, initial - dy / height));
}

export function doubleTapDirection(x: number, width: number): number {
  if (!(width > 1) || x < 0 || x > width) { return 0; }
  return x < width / 3 ? -1 : x > width * 2 / 3 ? 1 : 0;
}
