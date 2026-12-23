import { PlaybackRecovery, routeTiming } from './PlaybackRecovery';
import { PlaybackOutput } from './PlaybackOutput';
import { readableTrack, routeId } from '../data/MediaPrefix';
import { audio } from '@kit.AudioKit';
import { media } from '@kit.MediaKit';
import { MpvSession } from './MpvSession';
import { HuiVideoSource, HuiVideoSession, HUI_VIDEO_RATES } from 'harmony_ui';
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
  private segmentMuted: boolean = false;
  private seeking: boolean = false;
  private seekResult?: (success: boolean) => void;
  frameShown: () => void = () => {};
  durationChanged: () => void = () => {};
  confirmed: (ms: number) => void = () => {};

  segmentMute(value: boolean): void {
    if (this.segmentMuted === value) { return; }
    this.segmentMuted = value;
    if (this.ready) { this.applySegmentMute(); }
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
  animeMode: number = 0;
  activeAnime: number = 0;
  animeFallback: boolean = false;
  switchingAnime: boolean = false;
  private readonly output: PlaybackOutput = new PlaybackOutput();
  private readonly recovery: PlaybackRecovery = new PlaybackRecovery();

  get canCapture(): boolean {
    return this.ready && !this.switchingAnime && (!this.output.attached || this.activeAnime === this.animeMode);
  }

  private detachOutput(): void {
    this.output.detach();
    this.activeAnime = 0;
  }

  private reloadOutput(): void {
    this.accelerated = false;
    this.recovery.retries = 0;
    this.retry(this.lastWasMp4);
  }

  private fallbackOutput(): void {
    this.animeFallback = true;
    this.detachOutput();
    this.notify('当前无法使用 Anime4K，已切回原画');
  }

  private async inputSurface(token: number, live: boolean = false): Promise<string> {
    return this.output.input(this.surface, () => this.version === token,
      () => !!this.animeMode && !this.animeFallback, (mode: number) => { this.activeAnime = mode; },
      () => {
        if (live && !this.activeAnime) { this.detachOutput(); }
        else { this.fallbackOutput(); }
        this.reloadOutput();
      }, () => this.fallbackOutput());
  }

  async selectAnime(mode: number): Promise<void> {
    if (this.switchingAnime || !this.ready || (mode === this.animeMode && !this.animeFallback)) { return; }
    this.animeMode = mode;
    this.animeFallback = false;
    if (mode && this.output.attached) {
      this.output.update(this.width, this.height, mode, this.ratio);
      return;
    }
    // Paused decoders need a fresh prepared frame, not just a new surface.
    if (!this.playing) { this.reloadOutput(); return; }
    const token = this.version;
    const player = this.engine;
    this.switchingAnime = true;
    this.detachOutput();
    try {
      const surface = await this.inputSurface(token, true);
      if (!surface || !player || token !== this.version || player !== this.engine) { return; }
      if (!this.playing) { this.reloadOutput(); return; }
      player.surfaceId = surface;
      this.setRatio(this.ratio);
    } catch (_) {
      if (token === this.version) { this.reloadOutput(); }
    } finally {
      if (token === this.version) { this.switchingAnime = false; }
    }
  }

  private ratio: number = 0;
  setRatio(mode: number): void {
    if (canIUse('SystemCapability.Multimedia.Media.Core')) {
      this.ratio = mode;
      if (this.mpv) { this.mpv.setRatio(mode); return; }
      if (this.output.attached) {
        this.output.update(this.width, this.height, this.animeMode, mode);
        return;
      }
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
  private backupTimer: number = -1;
  private started: number = 0;
  private clicked: number = 0;
  private firstFrame: number = 0;
  private stalls: number = 0;
  private primed?: Promise<media.AVPlayer | undefined>;
  private closeSource?: () => void;
  private promote?: () => void;
  private manualChoice: number = 0;
  private accelerated: boolean = false;

  private mpv?: MpvSession;
  get usingMpv(): boolean { return !!this.mpv; }
  useMpv(): XComponentController {
    this.mpv = new MpvSession();
    return this.mpv;
  }

  prime(): void {
    if (this.mpv) { return; }
    if (!this.engine && !this.primed) {
      this.primed = this.session.create().catch(() => undefined);
    }
  }
  buffering: boolean = false;
  loading: (waiting: boolean) => void = () => {};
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

  private release(keepPrime: boolean = false): void {
    this.resumeOnFocus = false;
    this.boosting = false;
    this.rate = this.selectedRate;
    ++this.version;
    this.switchingAnime = false;
    this.detachOutput();
    this.recovery.cancel();
    clearTimeout(this.backupTimer);
    clearTimeout(this.timeout);
    this.promote = undefined;
    this.closeSource?.();
    this.closeSource = undefined;
    if (!keepPrime) {
      this.primed = undefined;
      if (this.mpv) { this.mpv.close(); } else { this.session.close(); }
    }
    this.buffering = false;
    this.loading(false);
    this.playing = false;
    this.ready = false;
    this.finishSeek(false);
    this.changed(false);
  }

  private epId: number = 0;
  start(bvid: string, cid: number, surface: string, resume: number = 0, epId: number = 0, autoplay: boolean = true,
    clicked: number = 0): void {
    this.animeFallback = false;
    this.clicked = clicked || Date.now();
    this.firstFrame = 0;
    this.stalls = 0;
    this.accelerated = autoplay && resume === 0;
    console.info('Lili surfaceMs=' + (Date.now() - this.clicked));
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
    this.recovery.retries = 0;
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
      this.recovery.retries = 0;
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
    const token = this.version;
    const delay = this.recovery.schedule(() => {
      if (this.version === token) { this.retry(); }
    });
    if (!delay) {
      this.reconnecting = '';
      this.error = '播放失败，请检查网络或权限，点击重试';
      return;
    }
    this.reconnecting = '正在重新连接 · ' + this.recovery.retries + '/3';
    console.info('Lili retry in=' + delay + ' ms=' + this.position + ' play=' + this.wanted);
  }

  unavailable: () => void = () => {};

  manualRetry(): void {
    this.accelerated = false;
    this.lastWasMp4 = false;
    this.recovery.retries = 0;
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
    this.promote = undefined;
    this.manualChoice++;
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
      if (!(this.mpv ?? this.session).setRate(rate)) { return false; }
      this.rate = rate;
      return true;
    } catch (_) {
      this.notify('倍速设置失败');
      return false;
    }
  }

  private applySegmentMute(): void {
    if (this.mpv) { this.mpv.mute(this.segmentMuted); return; }
    if (!this.engine || !this.ready) { return; }
    try {
      this.engine.setVolume(this.segmentMuted ? 0 : 1);
    } catch (_) { this.notify('音量设置失败'); }
  }

  private canSwitchEarly(): boolean {
    return !this.preferred && !this.recovery.retries && this.quality > 0 && !this.preview;
  }

  private async open(dash: boolean, resume: number, autoplay: boolean, excluded: number = 0,
    fallback?: Promise<Source | undefined>, early: boolean = false, recoveryQuality: number = 0): Promise<void> {
    this.release(!!this.primed);
    const token = this.version;
    const route = routeId();
    this.loading(true);
    this.position = resume;
    this.quality = 0;
    console.info('Lili open cid=' + this.cid + ' target=' + this.target + ' resume=' + resume + ' play=' + autoplay);
    if (!resume) { this.duration = 0; }
    this.format = dash ? 'DASH' : 'MP4';
    this.error = '';
    let selected = 0;
    let rendered = false;
    let optimized = false;
    let restoreQuality = 0;
    let upgradeTime = 0;
    const initialChoice = this.manualChoice;
    let backup: Promise<Source | undefined> | undefined = undefined;
    const fail = (reason: string): void => {
      if (this.version !== token) { return; }
      console.warn('Lili ' + this.format + ' failed ' + reason);
      if (this.output.attached && !this.offline && !dash && reason !== 'source' && reason !== '5411006') {
        this.fallbackOutput();
        this.reloadOutput();
        return;
      }
      if (rendered && !this.offline && restoreQuality && initialChoice === this.manualChoice &&
        Date.now() - upgradeTime < 10000) {
        this.accelerated = false;
        this.open(true, this.position, this.wanted, 0, undefined, true, restoreQuality);
      } else if (rendered || this.offline) {
        this.accelerated = false;
        this.recover();
      } else if (optimized && !early && (reason !== '5411006' || this.quality >= 64)) {
        this.accelerated = false;
        this.open(true, this.position, this.wanted, 0, undefined, true);
      } else if (dash && selected > 1 && !excluded) {
        this.notify(CODECS[selected] + ' 播放失败，尝试兼容编码');
        this.open(true, this.position, this.wanted, selected, undefined, early);
      } else if (dash) { this.open(false, this.position, this.wanted, 0, backup); }
      else if (early) {
        // A slow DASH may still be valid. Give it a full attempt if the shortcut failed.
        this.accelerated = false;
        this.open(true, this.position, this.wanted, 0, undefined, true);
      } else { this.recover(); }
    };
    try {
      const pending = this.mpv ? Promise.resolve(undefined) : this.primed ?? this.session.create().catch(() => undefined);
      this.primed = undefined;
      let denied = false;
      const source = await (fallback ?? stream(this.bvid, this.cid, dash, recoveryQuality || this.target, this.epId,
        excluded ? 1 : this.preferred, excluded, this.accelerated && !this.recovery.retries, !!this.mpv).catch((err: Error) => {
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
      if ((!player && !this.mpv) || !source || this.version !== token) {
        source?.close?.();
        fail('source');
        return;
      }
      this.closeSource = source.close;
      optimized = !!source.cached || !!source.upgrade;
      console.info('Lili cached=' + !!source.cached + ' adaptive=' + !!source.upgrade);
      selected = source.codec;
      this.codec = selected;
      if (dash || !this.codecs.length) { this.codecs = source.codecs; }
      console.info('Lili codec ' + CODECS[selected] + ' available=' + source.codecs.join(',') +
        ' quality=' + source.quality + ' sourceMs=' + (Date.now() - this.started));
      if (this.preferred && selected !== this.preferred) { this.notify('当前使用 ' + CODECS[selected] + ' 编码'); }
      this.preview = source.preview;
      this.quality = source.quality;
      if (player && source.upgrade && source.initial && canIUse('SystemCapability.Multimedia.Media.Core')) {
        const choice = this.manualChoice;
        const high = source.upgrade;
        const low = source.initial;
        player.on('availableBitrates', (rates: number[]) => {
          if (choice !== this.manualChoice || token !== this.version || !rates.includes(high) || !rates.includes(low) || rendered) { return; }
          try {
            player.setBitrate(low);
            this.promote = () => {
              readableTrack(source.verifyUrl || '').then((ok: boolean) => {
                if (choice !== this.manualChoice || token !== this.version) { return; }
                if (!ok) { console.info('Lili upgrade deferred'); return; }
                const switchTrack = (): void => {
                  if (choice !== this.manualChoice || token !== this.version) { return; }
                  restoreQuality = source.low || 0;
                  upgradeTime = Date.now();
                  try { player.setBitrate(high); }
                  catch (_) { restoreQuality = 0; console.info('Lili upgrade unavailable'); }
                };
                if (this.playing && this.wanted && this.foreground && !this.buffering) { switchTrack(); }
                else { this.promote = switchTrack; }
              }).catch(() => console.info('Lili upgrade unavailable'));
            };
          } catch (_) { this.promote = undefined; }
        });
        player.on('bitrateDone', (value: number) => {
          if (token !== this.version) { return; }
          this.quality = value === low ? (source.low || source.quality) : source.quality;
          console.info('Lili bitrate=' + value + ' elapsed=' + (Date.now() - this.clicked));
        });
      }
      if (dash || !this.choices.length) { this.choices = source.choices; }
      if (!dash && source.quality && !this.choices.includes(source.quality)) {
        this.choices = this.choices.concat([source.quality]);
      }
      let input = this.surface;
      if (this.output.closing || (this.animeMode && !this.animeFallback)) {
        input = await this.inputSurface(token);
        if (!input || token !== this.version) { return; }
      }
      player?.on('videoSizeChange', (width: number, height: number) => {
        if (token !== this.version || width <= 0 || height <= 0) { return; }
        this.width = width;
        this.height = height;
        this.output.update(width, height, this.animeMode, this.ratio);
      });
      // DASH failures may take several seconds to surface on either entry path.
      // Keep the requested quality on manual/HD paths. A late response must never replace a prepared session.
      if (player && dash && !early && autoplay && this.canSwitchEarly()) {
        this.backupTimer = setTimeout(() => {
          if (this.version !== token || this.ready || !this.wanted) { return; }
          const required = this.target || source.quality > 32 ? source.quality : 0;
          backup = stream(this.bvid, this.cid, false, required, this.epId).catch(() => undefined);
          backup.then((mp4: Source | undefined) => {
            if (!mp4 || mp4.preview || !mp4.quality || mp4.quality < required || token !== this.version || this.ready || !this.wanted) { return; }
            console.info('Lili fallback elapsedMs=' + (Date.now() - this.started));
            this.open(false, this.position, this.wanted, 0, Promise.resolve(mp4), true);
          });
        }, this.epId ? 650 : routeTiming.delay(route, source.quality, !source.cached && !resume));
      }
      this.timeout = setTimeout(() => fail('timeout'), 12000);
      const config: HuiVideoSource = {
        url: source.url, headers: { 'Referer': REFERER, 'User-Agent': AGENT }, surface: input,
        resume: resume, useRange: () => !dash && !this.recovery.retries, showFirstFrame: !autoplay,
        shouldPlay: () => this.foreground && this.wanted && !this.sleeping,
        onInterrupt: (event: audio.InterruptEvent) => this.interrupt(event),
        onError: (code: number) => fail(String(code)),
        onBuffer: (busy: boolean) => {
          if (busy && !this.buffering && this.firstFrame && Date.now() - this.firstFrame <= 10000) {
            console.info('Lili startupStalls=' + (++this.stalls));
          }
          this.buffering = busy;
          this.loading(busy);
        },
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
          if (ms !== this.position) { this.recovery.moved = Date.now(); }
          this.position = ms;
          if (!this.seeking) { this.confirmed(ms); }
        },
        onFrame: () => {
          if (rendered) { return; }
          rendered = true;
          this.frameShown();
          if (player && !this.epId && !source.preview && !this.preferred && !this.recovery.retries && (dash || (early && fallback))) {
            routeTiming.observe(route, source.quality, !dash);
          }
          if (!this.firstFrame && autoplay) {
            this.firstFrame = Date.now();
            console.info('Lili clickToFrameMs=' + (this.firstFrame - this.clicked) + ' quality=' + this.quality);
          }
          clearTimeout(this.timeout);
          const timing = autoplay ? ' firstMs=' + (Date.now() - this.started) : ' manual';
          console.info('Lili frame ' + this.format + ' ' + this.width + 'x' + this.height + timing + ' actualMs=' + (player?.currentTime ?? this.mpv?.currentTime));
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
      };
      if (player) { await this.session.load(player, config); }
      else { this.mpv?.load(config, source.audioUrl); }
    } catch (err) { fail((err as Error).message); }
  }

  private watchForStall(token: number): void {
    this.recovery.watch(() => this.version === token, () => this.playing && this.wanted && this.foreground,
      () => this.buffering, () => {
        if (this.promote && this.firstFrame) { this.promote(); this.promote = undefined; }
      }, () => this.recover());
  }

  private transition(player: media.AVPlayer | undefined, state: string, resume: number): void {
    if (state === 'prepared') {
      this.width = player?.width ?? this.mpv?.width ?? 0;
      this.height = player?.height ?? this.mpv?.height ?? 0;
      this.duration = player?.duration ?? this.mpv?.duration ?? 0;
      this.durationChanged();
      this.ready = true;
      this.lastWasMp4 = this.format === 'MP4' && !this.preview;
      if (resume >= this.duration) { this.position = 0; }
      this.setRatio(this.ratio);
      player?.getTrackDescription().then((tracks: media.MediaDescription[]) => {
        if (canIUse('SystemCapability.Multimedia.Media.Core')) {
          // @SuppressWarnings syscap
          console.info('Lili tracks ' + tracks.map((t: media.MediaDescription) => String(t[media.MediaDescriptionKey.MD_KEY_CODEC_MIME])).join(','));
        }
      }).catch(() => {});
      if (!this.promote && this.target && this.quality !== this.target) { this.notify('所选画质不可用，已切换至 ' + qualityLabel(this.quality)); }
      if (this.rate !== 1) { this.setRate(this.rate); }
      if (this.segmentMuted) { this.applySegmentMute(); }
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
        (this.mpv ?? this.session).setPlaying(false).catch(() => console.warn('Lili focus pause failed'));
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
    if (this.wanted) { this.sleeping = false; this.recovery.moved = Date.now(); }
    else if (this.ready) { clearTimeout(this.timeout); }
    try {
      await (this.mpv ?? this.session).setPlaying(this.wanted);
    } catch (_) { console.warn('Lili playback state changed'); }
  }
  seek(ms: number, result?: (success: boolean) => void): void {
    if ((!this.engine && !this.mpv) || !this.ready) { result?.(false); return; }
    this.finishSeek(false);
    try {
      const next = (this.mpv ?? this.session).seek(ms);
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
