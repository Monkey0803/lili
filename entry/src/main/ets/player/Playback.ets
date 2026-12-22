import { audio } from '@kit.AudioKit';
import { media } from '@kit.MediaKit';
import { HuiVideoSession, HUI_VIDEO_RATES } from 'harmony_ui';
import { AGENT, REFERER } from '../data/Transport';
import { LinkMonitor } from './LinkMonitor';
import { VideoUnavailable, Source, stream, qualityLabel, CODECS } from '../data/Bili';

export const RATES: number[] = HUI_VIDEO_RATES;

@Observed
export class Playback {
  width: number = 0;
  height: number = 0;
  changed: (force: boolean) => void = () => {};
  private sleeping: boolean = false;
  position: number = 0;
  duration: number = 0;
  playing: boolean = false;
  error: string = '';
  ready: boolean = false;
  preview: boolean = false;
  format: string = '';
  rate: number = 1;
  private selectedRate: number = 1;
  boosting: boolean = false;
  volume: number = 1;
  private segmentMuted: boolean = false;
  private seeking: boolean = false;
  private seekResult?: (success: boolean) => void;
  durationChanged: () => void = () => {};
  confirmed: (ms: number) => void = () => {};

  segmentMute(value: boolean): void {
    if (this.segmentMuted === value) { return; }
    this.segmentMuted = value;
    if (this.ready) { this.setVolume(this.volume); }
  }

  private finishSeek(success: boolean): void {
    this.seeking = false;
    const result = this.seekResult;
    this.seekResult = undefined;
    result?.(success);
  }
  quality: number = 0;
  choices: number[] = [];
  paused: () => void = () => {};
  completed: () => void = () => {};
  notify: (text: string) => void = () => {};
  private ratio: number = 0;
  setRatio(mode: number): void {
    if (canIUse('SystemCapability.Multimedia.Media.Core')) {
      this.ratio = mode;
      if (!this.engine || !this.ready) { return; }
      try {
        // @SuppressWarnings syscap
        this.engine.videoScaleType = mode === 0 ? media.VideoScaleType.VIDEO_SCALE_TYPE_SCALED_ASPECT :
          // @SuppressWarnings syscap
          mode === 1 ? media.VideoScaleType.VIDEO_SCALE_TYPE_FIT_CROP : media.VideoScaleType.VIDEO_SCALE_TYPE_FIT;
      } catch (_) { this.notify('当前设备不支持此画面比例'); }
    }
  }

  codec: number = 0;
  codecs: number[] = [];
  preferred: number = 0;
  reconnecting: string = '';
  private link: LinkMonitor = new LinkMonitor();
  private offline: boolean = false;
  private wanted: boolean = false;
  private resumeOnFocus: boolean = false;
  private lastWasMp4: boolean = false;
  private retryTimer: number = -1;
  private backupTimer: number = -1;
  private watchdog: number = -1;
  private retries: number = 0;
  private moved: number = 0;
  private started: number = 0;
  buffering: boolean = false;
  private target: number = 0;
  private bvid: string = '';
  private cid: number = 0;
  private surface: string = '';
  private session: HuiVideoSession = new HuiVideoSession();
  private get engine(): media.AVPlayer | undefined { return this.session.engine; }
  private version: number = 0;
  private timeout: number = -1;
  private foreground: boolean = true;

  stop(): void {
    this.link.stop();
    this.offline = false;
    this.wanted = false;
    this.release();
  }

  private release(): void {
    this.resumeOnFocus = false;
    this.boosting = false;
    this.rate = this.selectedRate;
    ++this.version;
    clearTimeout(this.retryTimer);
    clearTimeout(this.backupTimer);
    clearInterval(this.watchdog);
    clearTimeout(this.timeout);
    this.session.close();
    this.buffering = false;
    this.playing = false;
    this.ready = false;
    this.finishSeek(false);
    this.changed(false);
  }

  private epId: number = 0;
  start(bvid: string, cid: number, surface: string, resume: number = 0, epId: number = 0, autoplay: boolean = true): void {
    this.sleeping = false;
    this.reconnecting = '';
    this.lastWasMp4 = false;
    this.epId = epId;
    this.preview = false;
    this.bvid = bvid;
    this.cid = cid;
    this.surface = surface;
    this.choices = [];
    this.codecs = [];
    this.position = resume;
    this.wanted = autoplay && this.foreground;
    this.retries = 0;
    this.error = '';
    this.link.start((online: boolean) => this.networkChanged(online));
    this.retry();
  }

  private networkChanged(online: boolean): void {
    this.offline = !online;
    if (!online) {
      this.release();
      this.error = '';
      this.reconnecting = '网络已断开，等待恢复';
    } else {
      this.reconnecting = '网络已切换，正在恢复';
      // Re-resolve the working format on the new route, never reuse a signed URL.
      this.retries = 0;
      this.retry(this.lastWasMp4);
    }
  }

  private retry(preferMp4: boolean = false): void {
    if (this.offline) {
      this.release();
      this.reconnecting = '网络已断开，等待恢复';
      return;
    }
    this.started = Date.now();
    this.open(!preferMp4, this.position, this.wanted, 0, undefined, preferMp4);
  }

  private recover(): void {
    this.release();
    if (this.offline) { this.reconnecting = '网络已断开，等待恢复'; return; }
    if (this.retries >= 3) {
      this.reconnecting = '';
      this.error = '播放失败，请检查网络或权限，点击重试';
      return;
    }
    const delay = 1000 * Math.pow(2, this.retries++);
    this.reconnecting = '正在重新连接 · ' + this.retries + '/3';
    console.info('Lili retry in=' + delay + ' ms=' + this.position + ' play=' + this.wanted);
    this.retryTimer = setTimeout(() => this.retry(), delay);
  }

  unavailable: () => void = () => {};

  manualRetry(): void {
    this.lastWasMp4 = false;
    this.retries = 0;
    this.retry();
  }

  selectCodec(id: number): void {
    if (!this.ready || (id && !this.codecs.includes(id))) { return; }
    if (this.preferred === id && this.codec === id) { return; }
    this.preferred = id;
    this.manualRetry();
  }

  defaults(quality: number, rate: number): void {
    this.target = quality;
    this.selectedRate = rate;
    this.rate = rate;
  }

  selectQuality(target: number): void {
    if (!this.ready || !this.choices.includes(target)) { return; }
    this.target = target;
    if (target !== this.quality) { this.manualRetry(); }
  }

  setRate(rate: number): void {
    if (this.requestRate(rate)) {
      this.selectedRate = rate;
      this.boosting = false;
    }
  }

  boost(active: boolean): void {
    if (active === this.boosting || (active && !this.playing)) { return; }
    if (this.requestRate(active ? 2 : this.selectedRate)) { this.boosting = active; }
  }

  private requestRate(rate: number): boolean {
    try {
      if (!this.session.setRate(rate)) { return false; }
      this.rate = rate;
      return true;
    } catch (_) {
      this.notify('倍速设置失败');
      return false;
    }
  }

  setVolume(value: number): void {
    if (!this.engine || !this.ready) { return; }
    try {
      this.engine.setVolume(this.segmentMuted ? 0 : value);
      this.volume = value;
    } catch (_) { this.notify('音量设置失败'); }
  }

  private canSwitchEarly(): boolean {
    return this.epId > 0 && !this.target && !this.preferred && !this.retries &&
      this.quality > 0 && this.quality <= 32 && !this.preview;
  }

  private async open(dash: boolean, resume: number, autoplay: boolean, excluded: number = 0,
    fallback?: Promise<Source | undefined>, early: boolean = false): Promise<void> {
    this.release();
    const token = this.version;
    this.position = resume;
    this.quality = 0;
    console.info('Lili open cid=' + this.cid + ' target=' + this.target + ' resume=' + resume + ' play=' + autoplay);
    if (!resume) { this.duration = 0; }
    this.format = dash ? 'DASH' : 'MP4';
    this.error = '';
    let selected = 0;
    let rendered = false;
    let backup: Promise<Source | undefined> | undefined = undefined;
    const fail = (reason: string): void => {
      if (this.version !== token) { return; }
      console.warn('Lili ' + this.format + ' failed ' + reason);
      if (rendered || this.offline) { this.recover(); }
      else if (dash && selected > 1 && !excluded) {
        this.notify(CODECS[selected] + ' 播放失败，尝试兼容编码');
        this.open(true, this.position, this.wanted, selected, undefined, early);
      } else if (dash) { this.open(false, this.position, this.wanted, 0, backup); }
      else if (early) {
        // A slow DASH may still be valid. Give it a full attempt if the shortcut failed.
        this.open(true, this.position, this.wanted, 0, undefined, true);
      } else { this.recover(); }
    };
    try {
      const pending = this.session.create().catch(() => undefined);
      let denied = false;
      const source = await (fallback ?? stream(this.bvid, this.cid, dash, this.target, this.epId,
        excluded ? 1 : this.preferred, excluded).catch((err: Error) => {
          denied = err instanceof VideoUnavailable;
          return undefined;
        }));
      const player = await pending;
      if (denied && token === this.version && !this.offline) {
        this.release();
        this.error = '视频已失效或无播放权限，点击重试';
        this.unavailable();
        return;
      }
      if (!player || !source || this.version !== token) {
        fail('source');
        return;
      }
      selected = source.codec;
      this.codec = selected;
      if (dash || !this.codecs.length) { this.codecs = source.codecs; }
      console.info('Lili codec ' + CODECS[selected] + ' available=' + source.codecs.join(',') +
        ' quality=' + source.quality + ' sourceMs=' + (Date.now() - this.started));
      if (this.preferred && selected !== this.preferred) { this.notify('当前使用 ' + CODECS[selected] + ' 编码'); }
      this.preview = source.preview;
      this.quality = source.quality;
      if (dash || !this.choices.length) { this.choices = source.choices; }
      if (!dash && source.quality && !this.choices.includes(source.quality)) {
        this.choices = this.choices.concat([source.quality]);
      }
      // The system retries denied episode requests internally for several seconds.
      // Only fetch a backup URL if automatic SD playback is still waiting for prepare.
      if (dash && !early && autoplay && this.canSwitchEarly()) {
        this.backupTimer = setTimeout(() => {
          if (this.version !== token || this.ready || !this.wanted) { return; }
          backup = stream(this.bvid, this.cid, false, 0, this.epId).catch(() => undefined);
          backup.then((mp4: Source | undefined) => {
            if (!mp4 || mp4.preview || !mp4.quality || token !== this.version || this.ready || !this.wanted) { return; }
            console.info('Lili episode fallback elapsedMs=' + (Date.now() - this.started));
            this.open(false, this.position, this.wanted, 0, Promise.resolve(mp4), true);
          });
        }, 1250);
      }
      this.timeout = setTimeout(() => fail('timeout'), 12000);
      await this.session.load(player, {
        url: source.url, headers: { 'Referer': REFERER, 'User-Agent': AGENT }, surface: this.surface,
        resume: resume, useRange: () => !dash && !this.retries, showFirstFrame: !autoplay,
        shouldPlay: () => this.foreground && this.wanted && !this.sleeping,
        onInterrupt: (event: audio.InterruptEvent) => this.interrupt(event),
        onError: (code: number) => fail(String(code)),
        onBuffer: (busy: boolean) => { this.buffering = busy; },
        onSpeed: (rate: number) => {
          if (rate === this.rate) { this.changed(false); }
        },
        onSeek: (ms: number) => {
          this.position = ms;
          this.finishSeek(true);
          this.confirmed(ms);
          this.changed(true);
          console.info('Lili seekDone=' + ms);
        },
        onTime: (ms: number) => {
          if (ms !== this.position) { this.moved = Date.now(); }
          this.position = ms;
          if (!this.seeking) { this.confirmed(ms); }
        },
        onFrame: () => {
          if (rendered) { return; }
          rendered = true;
          clearTimeout(this.timeout);
          const timing = autoplay ? ' firstMs=' + (Date.now() - this.started) : ' manual';
          console.info('Lili frame ' + this.format + ' ' + player.width + 'x' + player.height + timing + ' actualMs=' + player.currentTime);
        },
        onState: (state: string) => {
          if (state === 'prepared') {
            clearTimeout(this.backupTimer);
            this.reconnecting = '';
            this.watchForStall(token);
          }
          console.info('Lili ' + this.format + ' state=' + state + ' ms=' + this.position);
          this.transition(player, state, resume);
        }
      });
    } catch (err) { fail((err as Error).message); }
  }

  private watchForStall(token: number): void {
    clearInterval(this.watchdog);
    let stable = 0;
    let previous = Date.now();
    this.moved = previous;
    this.watchdog = setInterval(() => {
      if (this.version !== token) { return; }
      const now = Date.now();
      // After a system freeze this timer may run before queued player events and media keys.
      const suspended = now - previous > 3000 || now < previous;
      previous = now;
      if (suspended || !this.playing || !this.wanted || !this.foreground) {
        this.moved = now;
        stable = 0;
        return;
      }
      const idle = now - this.moved;
      if (idle > 10000) { this.recover(); }
      else if (idle < 1500 && ++stable >= 5) { this.retries = 0; }
    }, 1000);
  }

  private transition(player: media.AVPlayer, state: string, resume: number): void {
    if (state === 'prepared') {
      this.width = player.width;
      this.height = player.height;
      this.duration = player.duration;
      this.durationChanged();
      this.ready = true;
      this.lastWasMp4 = this.format === 'MP4' && !this.preview;
      if (resume >= player.duration) { this.position = 0; }
      this.setRatio(this.ratio);
      player.getTrackDescription().then((tracks: media.MediaDescription[]) => {
        if (canIUse('SystemCapability.Multimedia.Media.Core')) {
          // @SuppressWarnings syscap
          console.info('Lili tracks ' + tracks.map((t: media.MediaDescription) => String(t[media.MediaDescriptionKey.MD_KEY_CODEC_MIME])).join(','));
        }
      }).catch(() => {});
      if (this.target && this.quality !== this.target) { this.notify('所选画质不可用，已切换至 ' + qualityLabel(this.quality)); }
      if (this.rate !== 1) { this.setRate(this.rate); }
      if (this.segmentMuted || this.volume !== 1) { this.setVolume(this.volume); }
      if (!this.foreground || !this.wanted || this.sleeping) { clearTimeout(this.timeout); }
    } else if (state === 'playing') {
      this.playing = true;
    } else if (state === 'paused' || state === 'completed') {
      this.boost(false);
      this.playing = false;
      if (state === 'paused') { this.paused(); }
      if (state === 'completed') { this.segmentMute(false); this.finishSeek(false); this.resumeOnFocus = false; this.wanted = false; this.position = this.duration; this.completed(); }
    }
    if (this.engine === player) { this.changed(false); }
  }

  private interrupt(event: audio.InterruptEvent): void {
    if (canIUse('SystemCapability.Multimedia.Audio.Core')) {
      const hint = event.hintType;
      console.info('Lili interrupt hint=' + hint + ' force=' + event.forceType);
      // @SuppressWarnings syscap
      if (hint === audio.InterruptHint.INTERRUPT_HINT_RESUME) {
        if (this.resumeOnFocus && this.foreground && !this.sleeping) { this.setPlaying(true); }
        return;
      }
      // @SuppressWarnings syscap
      const temporary = hint === audio.InterruptHint.INTERRUPT_HINT_PAUSE;
      // @SuppressWarnings syscap
      if (!temporary && hint !== audio.InterruptHint.INTERRUPT_HINT_STOP) { return; }
      // A forced pause can arrive before or after the AVPlayer state callback.
      this.resumeOnFocus = temporary && (this.wanted || this.resumeOnFocus);
      this.wanted = false;
      if (this.ready) { clearTimeout(this.timeout); }
      // @SuppressWarnings syscap
      if (event.forceType === audio.InterruptForceType.INTERRUPT_SHARE) {
        this.session.setPlaying(false).catch(() => console.warn('Lili focus pause failed'));
      }
    }
  }

  sleep(): void {
    this.sleeping = true;
    this.setPlaying(false);
  }

  setActive(active: boolean): void {
    this.foreground = active;
    if (!active) { this.setPlaying(false); }
  }
  toggle(): void { this.setPlaying(!this.playing); }
  async setPlaying(play: boolean): Promise<void> {
    this.resumeOnFocus = false;
    this.wanted = play && this.foreground;
    if (this.wanted) { this.sleeping = false; this.moved = Date.now(); }
    else if (this.ready) { clearTimeout(this.timeout); }
    try {
      await this.session.setPlaying(this.wanted);
    } catch (_) { console.warn('Lili playback state changed'); }
  }
  seek(ms: number, result?: (success: boolean) => void): void {
    if (!this.engine || !this.ready) { result?.(false); return; }
    this.finishSeek(false);
    try {
      const next = this.session.seek(ms);
      if (next >= 0) {
        this.seeking = true;
        this.seekResult = result;
        this.position = next;
        return;
      }
    } catch (_) { console.warn('Lili seek failed'); }
    result?.(false);
  }
}
