import { deviceInfo } from '@kit.BasicServicesKit';
import { EventObserver, MpvEvent, MpvFormat, MpvLib } from '@mpv-ohos/mpv-arkts';
import { HuiVideoSource } from 'harmony_ui';

export class MpvSession extends XComponentController {
  private size: string = '';

  onSurfaceChanged(id: string, rect: SurfaceRect): void {
    this.size = rect.surfaceWidth + 'x' + rect.surfaceHeight;
    this.engine?.setProperty('ohos-surface-size', this.size);
  }

  private engine?: MpvLib;
  private observer?: EventObserver;
  private seeking: boolean = false;
  private ended: boolean = false;
  width: number = 0;
  height: number = 0;
  duration: number = 0;
  currentTime: number = 0;

  cachedMs(): number {
    const value = this.engine?.getProperty('demuxer-cache-duration');
    return value === undefined ? -1 : Math.round(value * 1000);
  }

  supportsHardware(): boolean {
    // OHCodec setup crashes the native vo thread on the DevEco emulator.
    const model = deviceInfo.productModel.trim().toLowerCase();
    return !!model && !model.includes('emulator') && !model.startsWith('phemu-');
  }

  load(source: HuiVideoSource, audioUrl?: string, reserveSeconds: number = 0, software: boolean = false,
    audioOnly: boolean = false, enhanced: boolean = false): void {
    this.close();
    const hwdec = !software && !audioOnly && this.supportsHardware() ? 'ohcodec' : 'no';
    const engine = new MpvLib();
    this.engine = engine;
    let ready = false;
    let rendered = false;
    let paused = true;
    const observer: EventObserver = {
      onEvent: (id: number, name: string): void => {
        if (this.engine !== engine) { return; }
        if (id === MpvEvent.MPV_EVENT_FILE_LOADED) {
          this.width = engine.getProperty('width');
          this.height = engine.getProperty('height');
          this.duration = Math.round(engine.getProperty('duration') * 1000);
          if (!audioOnly && !this.width) { source.onError(-1); return; }
          ready = true;
          source.onState('prepared');
          if (this.engine !== engine) { return; }
          paused = !source.shouldPlay();
          engine.setProperty('pause', paused);
          source.onState(paused ? 'paused' : 'playing');
        } else if (id === MpvEvent.MPV_EVENT_END_FILE && !this.ended) {
          source.onError(-1);
        } else if (id === MpvEvent.MPV_EVENT_PLAYBACK_RESTART && ready) {
          console.info('Lili libmpv requested=' + hwdec + ' actual=' + engine.getPropertyString('hwdec-current') +
            ' format=' + engine.getPropertyString('video-params/pixelformat'));
          this.currentTime = Math.round(engine.getProperty('time-pos') * 1000);
          if (this.seeking) {
            this.seeking = false;
            source.onSeek?.(this.currentTime);
          }
          // FILE_LOADED can precede audio initialization, especially when starting mid-stream.
          if (!rendered && this.engine === engine) {
            const channels = engine.getProperty('audio-params/channel-count');
            console.info('Lili libmpv video=' + this.width + 'x' + this.height + ' channels=' + channels);
            if ((audioOnly || audioUrl) && !channels) { source.onError(-1); return; }
            rendered = true;
            source.onFrame?.();
          }
        }
      },
      onPropertyChanged: (key: string, value?: string | number | boolean): void => {
        if (this.engine !== engine || !ready) { return; }
        if (key === 'time-pos/full' && typeof value === 'number' && !this.seeking && !this.ended) {
          this.currentTime = Math.round(value * 1000);
          source.onTime(this.currentTime);
        } else if (key === 'speed' && typeof value === 'number') {
          source.onSpeed?.(value);
        } else if (key === 'paused-for-cache') {
          source.onBuffer(value === true);
        } else if (key === 'pause' && !this.ended && typeof value === 'boolean' && paused !== value) {
          paused = value;
          source.onState(value ? 'paused' : 'playing');
        } else if (key === 'eof-reached' && value === true && !this.ended) {
          this.ended = true;
          source.onState('completed');
        }
      }
    };
    this.observer = observer;
    engine.addEventObserver(observer);
    engine.registerEventCallback();
    engine.create();
    if (reserveSeconds > 0) {
      engine.setOptionString('cache', 'yes');
      engine.setOptionString('cache-secs', String(reserveSeconds));
      engine.setOptionString('demuxer-readahead-secs', String(reserveSeconds));
      // Bound packet memory even for high bitrate sources.
      engine.setOptionString('demuxer-max-bytes', '60MiB');
    }
    if (audioOnly) { engine.setOptionString('vid', 'no'); }
    if (!audioOnly && enhanced) {
      engine.setOptionString('scale', 'spline36');
      engine.setOptionString('deband', 'yes');
      engine.setOptionString('sharpen', '0.3');
    }
    engine.setOptionString('vo', 'gpu');
    engine.setOptionString('opengl-es', 'yes');
    engine.setOptionString('egl-output-format', 'rgba8');
    engine.setOptionString('gpu-context', 'ohos');
    engine.setOptionString('hwdec', hwdec);
    engine.setOptionString('hwdec-software-fallback', 'yes');
    engine.setOptionString('idle', 'yes');
    engine.setOptionString('keep-open', 'yes');
    engine.setOptionString('pause', 'yes');
    engine.setOptionString('osd-level', '0');
    engine.setOptionString('user-agent', source.headers['User-Agent']);
    engine.setOptionString('referrer', source.headers['Referer']);
    engine.initialize();
    engine.attachSurface(source.surface);
    if (this.size) { engine.setProperty('ohos-surface-size', this.size); }
    engine.observeProperty('time-pos/full', MpvFormat.MPV_FORMAT_DOUBLE);
    engine.observeProperty('speed', MpvFormat.MPV_FORMAT_DOUBLE);
    engine.observeProperty('pause', MpvFormat.MPV_FORMAT_FLAG);
    engine.observeProperty('paused-for-cache', MpvFormat.MPV_FORMAT_FLAG);
    engine.observeProperty('eof-reached', MpvFormat.MPV_FORMAT_FLAG);
    const options = new Map<string, string>();
    if (audioUrl) { options.set('audio-files-append', audioUrl); }
    if (source.resume > 0) { options.set('start', String(source.resume / 1000)); }
    engine.loadFile(source.url, options);
    engine.setProperty('playlist-pos', 0);
  }

  async setPlaying(play: boolean): Promise<void> {
    if (this.ended && play) { this.seek(0); }
    this.engine?.setProperty('pause', !play);
  }

  seek(ms: number): number {
    if (!this.engine) { return -1; }
    const next = Math.max(0, Math.min(ms, this.duration));
    this.engine.command(['seek', String(next / 1000), 'absolute+exact']);
    this.seeking = true;
    this.ended = false;
    return next;
  }

  setRate(rate: number): boolean {
    this.engine?.setProperty('speed', rate);
    return !!this.engine;
  }

  mute(muted: boolean, gain: number = 1): void {
    this.engine?.setProperty('volume', Math.min(130, gain * 100));
    this.engine?.setProperty('mute', muted);
  }

  setRatio(mode: number): void {
    this.engine?.setProperty('keepaspect', mode < 2);
    this.engine?.setProperty('panscan', mode === 1 ? 1 : 0);
  }

  close(): void {
    const engine = this.engine;
    this.engine = undefined;
    this.seeking = false;
    this.ended = false;
    this.currentTime = 0;
    if (!engine) { return; }
    if (this.observer) { engine.removeEventObserver(this.observer); }
    this.observer = undefined;
    engine.removeEventCallbacks();
    engine.destroy();
  }
}
