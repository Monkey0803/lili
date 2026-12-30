import { audio } from '@kit.AudioKit';
import { panLevel } from './WatchGesture';

// AVVolumePanel consumes requests. Only a system readback can confirm the new level.
export class MediaVolumeGesture {
  private music?: audio.StreamUsage;
  private manager?: audio.AudioVolumeManager;
  private routing?: audio.AudioRoutingManager;
  private request: (value: number | undefined) => void = () => {};
  private feedback: (text: string, percent?: number) => void = () => {};
  private min: number = 0;
  private max: number = 0;
  private start: number = 0;
  private last: number = 0;
  private dragging: boolean = false;
  private pending: boolean = false;

  private changed = (_event: audio.StreamVolumeEvent): void => {
    if (!this.manager || this.music === undefined) { return; }
    try {
      const level = this.manager.getVolumeByStream(this.music);
      if (this.pending && level === this.last) {
        this.pending = false;
        const percent = Math.round(100 * (level - this.min) / (this.max - this.min));
        this.feedback('音量 ' + percent + '%', percent);
      } else if (!this.dragging && level !== this.last) {
        // An external change must not replay an earlier request on the next swipe.
        this.reset();
      }
    } catch (_) { this.unavailable(); }
  };

  private routeChanged = (_devices: audio.AudioDeviceDescriptors): void => {
    if (this.manager) { this.reset(); }
  };

  attach(request: (value: number | undefined) => void, feedback: (text: string, percent?: number) => void): void {
    this.request = request;
    this.feedback = feedback;
    try {
      if (canIUse('SystemCapability.Multimedia.Audio.Core')) {
        this.music = audio.StreamUsage.STREAM_USAGE_MUSIC;
        const system = audio.getAudioManager();
        this.manager = system.getVolumeManager();
        this.routing = system.getRoutingManager();
        this.manager.on('streamVolumeChange', this.music, this.changed);
        this.routing.on('preferOutputDeviceChangeForRendererInfo', { usage: this.music, rendererFlags: 0 }, this.routeChanged);
      }
    } catch (_) {
      this.detach();
      console.warn('Lili media volume observer unavailable');
    }
  }

  detach(): void {
    const manager = this.manager;
    this.manager = undefined;
    try { manager?.off('streamVolumeChange', this.changed); }
    catch (_) { console.warn('Lili volume observer removal failed'); }
    try { this.routing?.off('preferOutputDeviceChangeForRendererInfo', this.routeChanged); }
    catch (_) { console.warn('Lili route observer removal failed'); }
    this.routing = undefined;
    this.dragging = false;
    this.pending = false;
  }

  begin(): void {
    if (!this.manager || this.music === undefined) { this.unavailable(); return; }
    try {
      this.min = this.manager.getMinVolumeByStream(this.music);
      this.max = this.manager.getMaxVolumeByStream(this.music);
      this.start = this.manager.getVolumeByStream(this.music);
      if (!Number.isInteger(this.start) || !Number.isInteger(this.min) || !Number.isInteger(this.max) ||
        this.max <= this.min || this.start < this.min || this.start > this.max) {
        this.unavailable();
        return;
      }
      this.last = this.start;
      this.pending = false;
      this.dragging = true;
    } catch (_) { this.unavailable(); }
  }

  // Keep sub-step travel, but discard overshoot so reversing at either limit responds immediately.
  move(dy: number, height: number): number {
    if (!this.dragging || height <= 0) { return 0; }
    const range = this.max - this.min;
    const initial = (this.start - this.min) / range;
    const value = panLevel(initial, dy, height);
    const level = this.min + Math.round(value * range);
    if (level !== this.last) {
      this.last = level;
      this.pending = true;
      this.request(level);
    }
    return (initial - value) * height;
  }

  end(): void { this.dragging = false; }

  reset(): void {
    this.dragging = false;
    this.pending = false;
    this.request(undefined);
  }

  private unavailable(): void {
    this.reset();
    this.feedback('当前无法调节媒体音量');
  }
}
