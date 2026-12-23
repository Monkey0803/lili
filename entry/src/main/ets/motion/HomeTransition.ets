import { MotionBox, MotionController, MotionPair, MotionPolicy, anchorBox, Effect } from 'harmony_motion';
import { coverRuntime } from './Presets';

const ROOT = 'lili-motion-root';
export function screenId(owner: number): string { return 'lili-motion-screen-' + owner; }

export function tileId(key: string): string { return 'lili-tile-' + key; }

// One coordinator per navigation entry. The rendered surface always belongs to WatchPage.
@Observed
export class HomeTransition {
  image: string = '';
  box: MotionBox = new MotionBox(0,0,0,0);
  private source?: MotionBox;
  private pendingScreen?: MotionBox;
  private flight?: MotionController;
  private owner: number = -1;
  private generation: number = 0;
  private key: string = '';
  private returning: boolean = false;
  private revision: number = -1;
  private url: string = '';
  private poster: boolean = false;

  interrupt(): void {
    if (this.returning) { this.reset(); }
    else { this.clear(); }
  }

  private clear(): void {
    this.generation++;
    this.flight?.cancel();
    this.flight = undefined;
    this.pendingScreen = undefined;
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

  begin(ui: UIContext, owner: number, revision: number, id: string, pic: string, radius: number, poster: boolean = false): boolean {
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
    this.poster = poster;
    this.url = pic;
    // Posters can arrive after an asynchronous detail request.
    if (!poster) { this.image = pic; }
    return true;
  }

  layout(ui: UIContext, id: number, expected: number): void {
    if (id !== this.owner || !this.source || (!this.image && !this.poster) || this.flight || this.returning) { return; }
    const target = anchorBox(ui, screenId(id), ROOT);
    if (!target) { this.reset(); return; }
    // Ignore the transient full-width pass before split-pane constraints take effect.
    if (expected > 0 && Math.abs(target.width - expected) > 1) { return; }
    if (this.poster) {
      this.image = this.url;
      this.poster = false;
    }
    this.animate(ui, new MotionPair(this.source, target), false);
  }

  // The previous player is mounted only after pop. Re-measure its card once
  // the list has been restored, keeping the captured screen box until then.
  finishReturn(ui: UIContext): void {
    const screen = this.pendingScreen;
    if (!screen || !this.returning || !this.source) { return; }
    this.pendingScreen = undefined;
    const card = anchorBox(ui, this.key, ROOT, this.source.radius);
    if (!card || MotionPolicy.reduced) { this.reset(); return; }
    this.animate(ui, new MotionPair(screen, card), true);
  }

  back(ui: UIContext, owner: number, revision: number, id: string, pic: string, remount: boolean = false): boolean {
    if (this.owner !== owner || !this.source || this.returning) { return false; }
    if (this.key !== tileId(id)) { this.reset(); return false; }
    if (this.image && !this.flight) { this.reset(); return true; }
    const screen = this.image ? this.box : anchorBox(ui, screenId(owner), ROOT);
    const source = anchorBox(ui, this.key, ROOT, this.source.radius);
    if ((!source && !remount) || !screen || this.revision !== revision || !pic || MotionPolicy.reduced) {
      this.reset();
      return false;
    }
    this.clear();
    this.returning = true;
    this.image = this.url;
    this.box = screen;
    if (source) { this.animate(ui, new MotionPair(screen, source), true); }
    else { this.pendingScreen = screen; }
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
