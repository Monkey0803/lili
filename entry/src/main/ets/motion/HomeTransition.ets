import { NativeMotion, NativeTransition, MotionStyle, Tempo, MotionBox, MotionController, MotionPair, MotionPolicy, anchorBox, Effect } from 'harmony_motion';
import { RestoreFrame } from '../ui/ListPositions';
import { coverRuntime, nativeCover } from './Presets';

const ROOT = 'lili-motion-root';
export function screenId(owner: number): string { return 'lili-motion-screen-' + owner; }

export function tileId(key: string): string { return 'lili-tile-' + key; }

// One coordinator per navigation entry. The rendered surface always belongs to WatchPage.
@Observed
export class HomeTransition {
  image: string = '';
  box: MotionBox = new MotionBox(0,0,0,0);
  // Layout uses this fixed box for the lifetime of a flight. Only the
  // translation, scale and clipping radius change in the native transaction.
  base: MotionBox = this.box;
  alpha: number = 1;
  private movement: NativeTransition = new NativeTransition();
  private fade: NativeTransition = new NativeTransition();
  private moving: boolean = false;
  private fading: boolean = false;
  private scene?: UIContext;
  private started: number = 0;
  private nominal: number = 0;
  private native: boolean = true;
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

  // Warm the same Image node while the finger is down. Never wait for a
  // snapshot or trigger navigation here. Only idle feed roots may prime.
  prime(ui: UIContext, key: string, pic: string): void {
    if (this.owner !== -1 || MotionPolicy.reduced || !pic) { return; }
    const source = anchorBox(ui, tileId(key), ROOT);
    if (!source) { return; }
    this.generation++;
    this.base = source;
    this.box = source;
    this.alpha = 0;
    this.image = pic;
  }

  releasePrime(ui: UIContext, immediate: boolean): void {
    if (this.owner !== -1 || !this.image) { return; }
    if (immediate) { this.clear(); return; }
    const token = this.generation;
    ui.postFrameCallback(new RestoreFrame(() => {
      if (token === this.generation && this.owner === -1) { this.clear(); }
    }));
  }

  get primed(): boolean { return this.owner === -1 && !!this.image; }

  coverFor(owner: number): string {
    return this.owner === owner && !this.returning ? this.url : '';
  }

  interrupt(): void {
    if (this.returning) { this.reset(); }
    else { this.clear(); }
  }

  private clear(): void {
    this.generation++;
    this.movement.cancel();
    this.fade.cancel();
    this.scene = undefined;
    this.moving = false;
    this.fading = false;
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
    if (id !== this.owner || this.returning || this.fading) { return; }
    const ui = this.scene;
    if (!this.moving || !ui || MotionPolicy.reduced) { this.clear(); return; }
    const remaining = Math.max(0, this.nominal - (Date.now() - this.started));
    this.fading = true;
    const duration = Math.min(remaining, MotionPolicy.time(Tempo.Feedback, MotionStyle.Quick));
    this.fade.run(ui, { duration: duration, curve: Curve.EaseOut }, () => {
      this.alpha = 0;
    }, () => this.clear());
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
    this.base = source;
    this.box = source;
    this.alpha = 1;
    this.native = nativeCover;
    this.poster = poster;
    this.url = pic;
    // Posters can arrive after an asynchronous detail request.
    if (!poster) { this.image = pic; }
    return true;
  }

  layout(ui: UIContext, id: number, expected: number): void {
    if (id !== this.owner || !this.source || (!this.image && !this.poster) || this.moving || this.fading || this.returning) { return; }
    const target = anchorBox(ui, screenId(id), ROOT);
    if (!target) { this.reset(); return; }
    // Ignore the transient full-width pass before split-pane constraints take effect.
    if (expected > 0 && Math.abs(target.width - expected) > 1) { return; }
    const mount = this.poster;
    if (this.poster) {
      this.image = this.url;
      this.poster = false;
    }
    this.animate(ui, new MotionPair(this.source, target), false, mount);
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
    if (this.image && !this.moving && !this.fading) { this.reset(); return true; }
    const screen = this.image ? this.box : anchorBox(ui, screenId(owner), ROOT);
    const source = anchorBox(ui, this.key, ROOT, this.source.radius);
    if ((!source && !remount) || !screen || this.revision !== revision || !pic || MotionPolicy.reduced) {
      this.reset();
      return false;
    }
    // Retarget the mounted node. box already contains the requested endpoint,
    // not the interpolated presentation value held by ArkUI.
    const mount = !this.image;
    if (mount) {
      this.base = screen;
      this.box = screen;
      this.alpha = 1;
      this.image = this.url;
    }
    this.fade.cancel();
    this.fading = false;
    this.movement.cancel();
    this.flight?.cancel();
    this.flight = undefined;
    this.generation++;
    this.returning = true;
    if (source) { this.animate(ui, new MotionPair(screen, source), true, mount); }
    else { this.pendingScreen = screen; }
    return true;
  }

  private animate(ui: UIContext, pair: MotionPair, reverse: boolean, mount: boolean = false): void {
    const timeline = coverRuntime.snapshot();
    const cue = timeline.cues.find(c => c.step.target === 'cover' && c.step.effect === Effect.Shared);
    if (!cue) { this.reset(); return; }
    const token = this.generation;
    this.scene = ui;
    this.moving = true;
    this.started = Date.now();
    const from = pair.from;
    const to = pair.to;
    const distance = Math.max(Math.abs(to.x - from.x), Math.abs(to.y - from.y),
      Math.abs(to.width - from.width), Math.abs(to.height - from.height));
    const span = Math.max(from.width, from.height, to.width, to.height);
    const tempo = reverse ? Tempo.Exit : Tempo.Enter;
    this.nominal = this.native ? NativeMotion.duration(tempo, distance, span) :
      (reverse ? timeline.exitMs : cue.length);
    console.info('Lili motion-cover ' + (reverse ? 'exit' : 'enter') + ' width=' + from.width + ' to=' + to.width);
    const complete = (): void => {
      if (this.generation !== token || this.fading) { return; }
      if (reverse) { this.reset(); } else { this.clear(); }
    };
    if (this.native) {
      const move = (): void => {
        if (token !== this.generation || this.fading) { return; }
        this.movement.run(ui, NativeMotion.spring(tempo, distance, span), () => {
          this.box = to;
          this.alpha = 1;
        }, complete);
      };
      // A newly mounted poster/return image needs a committed start geometry.
      if (mount) { ui.postFrameCallback(new RestoreFrame(move)); } else { move(); }
      return;
    }
    this.alpha = 1;
    const motion = new MotionController((t: number) => {
      if (this.generation === token) { this.box = pair.at(cue.value(t*cue.length + cue.start)); }
    }, (ok: boolean) => {
      if (ok) { complete(); }
    });
    this.flight = motion;
    motion.run(ui, 1, this.nominal);
  }

  get sx(): number { return this.box.width / Math.max(1, this.base.width); }
  get sy(): number { return this.box.height / Math.max(1, this.base.height); }
  get zoom(): number { return Math.max(this.sx, this.sy); }
  get clipRadius(): number {
    return this.box.radius / Math.max(0.01, this.zoom);
  }
}

@Component
export struct FlyingCover {
  @ObjectLink flightState: HomeTransition;
  build() {
    if (this.flightState.image) {
      Stack() {
        Stack() {
          Image(this.flightState.image).objectFit(ImageFit.Cover)
            .width('100%').height('100%')
            .scale({ x: this.flightState.zoom / this.flightState.sx, y: this.flightState.zoom / this.flightState.sy })
        }.width(this.flightState.base.width).height(this.flightState.base.height)
          .backgroundColor($r('app.color.subtle'))
          .borderRadius(this.flightState.clipRadius).clip(true)
          .scale({ x: this.flightState.sx, y: this.flightState.sy, centerX: 0, centerY: 0 })
      }.width(this.flightState.base.width).height(this.flightState.base.height)
        .position({ x: 0, y: 0 })
        .translate({ x: this.flightState.box.x, y: this.flightState.box.y })
        .opacity(this.flightState.alpha)
        .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
    }
  }
}
