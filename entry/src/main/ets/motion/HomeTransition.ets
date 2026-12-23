import { MotionBox, MotionController, MotionPair, MotionPolicy, anchorBox, Effect } from 'harmony_motion';
import { coverRuntime } from './Presets';

const ROOT = 'lili-motion-root';
export function screenId(owner: number): string { return 'lili-motion-screen-' + owner; }

export function tileId(bvid: string): string { return 'lili-tile-' + bvid; }

// One coordinator for the root feed. The rendered surface always belongs to WatchPage.
@Observed
export class HomeTransition {
  image: string = '';
  box: MotionBox = new MotionBox(0,0,0,0);
  private source?: MotionBox;
  private flight?: MotionController;
  private owner: number = -1;
  private generation: number = 0;
  private key: string = '';
  private returning: boolean = false;
  private revision: number = -1;

  private clear(): void {
    this.generation++;
    this.flight?.cancel();
    this.flight = undefined;
    this.image = '';
    this.returning = false;
  }

  reset(): void {
    this.clear();
    this.owner = -1;
    this.source = undefined;
  }

  reveal(id: number): void {
    if (id === this.owner && !this.returning) { this.clear(); }
  }

  begin(ui: UIContext, owner: number, revision: number, id: string, pic: string, radius: number): boolean {
    this.reset();
    if (!pic || MotionPolicy.reduced) { return false; }
    const key = tileId(id);
    const source = anchorBox(ui, key, ROOT, radius);
    if (!source) { console.info('Lili motion-cover missing source'); return false; }
    this.source = source;
    this.owner = owner;
    this.key = key;
    this.revision = revision;
    this.box = source;
    this.image = pic + '@640w_360h_1c.webp';
    return true;
  }

  layout(ui: UIContext, id: number, expected: number): void {
    if (id !== this.owner || !this.source || !this.image || this.flight || this.returning) { return; }
    const target = anchorBox(ui, screenId(id), ROOT);
    if (!target) { this.reset(); return; }
    // Ignore the transient full-width pass before split-pane constraints take effect.
    if (expected > 0 && Math.abs(target.width - expected) > 1) { return; }
    this.animate(ui, new MotionPair(this.source, target), false);
  }

  back(ui: UIContext, owner: number, revision: number, id: string, pic: string): boolean {
    if (this.owner !== owner || !this.source || this.returning) { return false; }
    if (this.key !== tileId(id)) { this.reset(); return false; }
    if (this.image && !this.flight) { this.reset(); return true; }
    const screen = this.image ? this.box : anchorBox(ui, screenId(owner), ROOT);
    const source = anchorBox(ui, this.key, ROOT, this.source.radius);
    if (!source || !screen || this.revision !== revision || !pic || MotionPolicy.reduced) {
      this.reset();
      return false;
    }
    this.clear();
    this.returning = true;
    this.image = pic + '@640w_360h_1c.webp';
    this.box = screen;
    this.animate(ui, new MotionPair(screen, source), true);
    return true;
  }

  private animate(ui: UIContext, pair: MotionPair, reverse: boolean): void {
    const timeline = coverRuntime.snapshot();
    const cue = timeline.cues.find(c => c.step.target === 'cover' && c.step.effect === Effect.Shared);
    if (!cue) { this.reset(); return; }
    const token = this.generation;
    const motion = new MotionController((t: number) => {
      if (this.generation === token) { this.box = pair.at(cue.value(t*cue.length + cue.start)); }
    }, (ok: boolean) => {
      if (ok && token === this.generation) {
        this.image = '';
        this.flight = undefined;
        if (reverse) { this.owner = -1; this.source = undefined; this.returning = false; }
      }
    });
    this.flight = motion;
    console.info('Lili motion-cover ' + (reverse ? 'exit' : 'enter') + ' width=' + pair.from.width + ' to=' + pair.to.width);
    motion.run(ui,1,reverse ? timeline.exitMs : cue.length);
  }
}

@Component
export struct FlyingCover {
  @ObjectLink flightState: HomeTransition;
  build() {
    if (this.flightState.image) {
      Image(this.flightState.image).objectFit(ImageFit.Cover)
        .width(this.flightState.box.width).height(this.flightState.box.height)
        .borderRadius(this.flightState.box.radius).clip(true)
        .position({ x:this.flightState.box.x, y:this.flightState.box.y })
        .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
    }
  }
}
