import { Recent } from '../data/Recent';

export const ROTATION_MODES: string[] = ['跟随系统', '始终开启', '始终关闭'];
export const ROTATION_KEY: string = 'videoRotation';

export function rotationMode(recent: Recent, uid: string): number {
  return recent.option(uid, ROTATION_KEY, [0, 1, 2], 0);
}

export function followsPhone(mode: number, systemEnabled: boolean): boolean {
  return mode === 1 || (mode === 0 && systemEnabled);
}

export type Pose = 'portrait' | 'left' | 'right';

// Ignore near-flat phones. Measure the 30° axis tolerance in the screen
// plane so reclining the phone does not narrow the recognition range.
export function phonePose(x: number, y: number, z: number): Pose | undefined {
  const plane = x * x + y * y;
  if (plane <= z * z) { return undefined; }
  const threshold = Math.sqrt(0.75 * plane);
  if (y > threshold) { return 'portrait'; }
  if (x > threshold) { return 'left'; }
  if (-x > threshold) { return 'right'; }
  return undefined;
}

export class RotationPolicy {
  private last?: Pose;
  private manual: boolean = false;

  overrideLayout(): void { this.manual = true; }

  sample(pose: Pose): Pose | undefined {
    const previous = this.last;
    this.last = pose;
    if (this.manual && (!previous || (previous === 'portrait') === (pose === 'portrait'))) {
      return undefined;
    }
    this.manual = false;
    return pose;
  }
}
