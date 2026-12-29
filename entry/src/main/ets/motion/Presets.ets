import { fileIo as fs } from '@kit.CoreFileKit';
import { Effect, MotionPreset, MotionRuntime } from 'harmony_motion';
import { preset } from './generated/VideoDetailExpand';

export const coverRuntime = new MotionRuntime(preset, ['cover'], (p: MotionPreset) => {
  if (p.steps.length !== 1 || p.steps[0].effect !== Effect.Shared || p.steps[0].offset !== 0) {
    throw new Error('Expected one shared cover');
  }
});

// Explicit overrides retain their original sampled curves and timings.
export let nativeCover: boolean = true;
let revision = 0;

// Optional app-private developer override. Never read an arbitrary path from a preset.
export async function reloadMotion(dir: string): Promise<void> {
  const token = ++revision;
  const file = dir + '/VideoDetailExpand.json';
  try {
    if (!await fs.access(file)) {
      if (token === revision) { coverRuntime.replace(JSON.stringify(preset)); nativeCover = true; }
      return;
    }
    if ((await fs.stat(file)).size > 65536) { throw new Error('oversized preset'); }
    const json = await fs.readText(file);
    if (token === revision) {
      coverRuntime.replace(json);
      nativeCover = false;
      console.info('Lili motion-cover preset loaded');
    }
  } catch (_) { console.warn('Lili motion-cover keeping previous preset'); }
}
