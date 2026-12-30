import { PlaybackRecovery, routeTiming } from './PlaybackRecovery';
import { PlaybackOutput } from './PlaybackOutput';
import { PlaybackBuffer, RESERVE_MAX, RESERVE_MIN } from './PlaybackBuffer';
import { readableTrack, routeId } from '../data/MediaPrefix';
import { audio } from '@kit.AudioKit';
import { media } from '@kit.MediaKit';
import { MpvSession } from './MpvSession';
import { HuiVideoSource, HuiVideoSession, HUI_VIDEO_RATES } from 'harmony_ui';
import { AGENT, REFERER } from '../data/Transport';
import { LinkMonitor } from './LinkMonitor';
import { StreamOptions, VideoUnavailable, Source, reserveProgressive, stream, qualityLabel, CODECS } from '../data/Bili';

const MAX_RATE: number = 4;
export const RATES: number[] = HUI_VIDEO_RATES.concat([2.5, 3, 3.5, MAX_RATE]);
export const HOLD_RATES: number[] = RATES.filter((value: number) => value > 1);
export const RATE_LABELS: string[] = RATES.map((rate: number) => String(rate));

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
  holdRate: number = 2;
  rateLocked: boolean = false;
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
    return this.ready && !this.audioOnly && !this.switchingAnime && (!this.output.attached || this.activeAnime === this.animeMode);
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
      () => !this.audioOnly && !!this.animeMode && !this.animeFallback, (mode: number) => { this.activeAnime = mode; },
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
  setRatio(mode: number): boolean {
    if (!canIUse('SystemCapability.Multimedia.Media.Core')) { return false; }
    try {
      if (this.mpv) { this.mpv.setRatio(mode); }
      else if (this.output.attached) { this.output.update(this.width, this.height, this.animeMode, mode); }
      else if (this.engine && this.ready) {
        // @SuppressWarnings syscap
        this.engine.videoScaleType = mode === 0 ? media.VideoScaleType.VIDEO_SCALE_TYPE_SCALED_ASPECT :
          // @SuppressWarnings syscap
          mode === 1 ? media.VideoScaleType.VIDEO_SCALE_TYPE_FIT_CROP : media.VideoScaleType.VIDEO_SCALE_TYPE_FIT;
      }
      this.ratio = mode;
      return true;
    } catch (_) {
      this.notify('当前设备不支持此画面比例');
      return false;
    }
  }

  codec: number = 0;
  codecs: number[] = [];
  preferred: number = 0;
  reconnecting: string = '';
  private link: LinkMonitor = new LinkMonitor();
  private offline: boolean = false;
  cacheDir: string = '';
  private directMp4: boolean = false;
  private routeChanged: boolean = false;
  private mobile: boolean = false;
  private buffer: PlaybackBuffer = new PlaybackBuffer();
  private sampleBuffer?: () => void;
  private updateWindow?: (target: number) => void;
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
  networkQuality?: (mobile: boolean) => number;
  options?: StreamOptions;
  audioTrack: number = 0;
  host: string = '';
  language: string = '';
  private requestedLanguage?: string;
  software: boolean = false;
  balanced: boolean = false;
  audioOnly: boolean = false;
  mirrored: boolean = false;
  enhanced: boolean = false;
  private customQuality: boolean = false;
  private target: number = 0;

  get decoderChoice(): boolean { return !!this.mpv?.supportsHardware() && !this.audioOnly; }
  get canBalance(): boolean {
    const gain = this.options?.gain;
    return gain !== undefined && gain !== 1 && (gain < 1 || !!this.mpv);
  }

  enhance(enabled: boolean): void {
    if (!this.mpv || !this.ready || this.audioOnly || this.enhanced === enabled) { return; }
    this.rememberStream();
    this.enhanced = enabled;
    this.manualRetry();
  }

  balance(enabled: boolean): void {
    this.balanced = enabled;
    this.applySegmentMute();
  }

  private requireQuality: boolean = false;
  private requireCodec: boolean = false;

  private rememberStream(): void {
    this.requireQuality = false;
    this.requireCodec = false;
    const quality = this.target;
    const actual = this.quality;
    const custom = this.customQuality;
    const codec = this.preferred;
    const currentCodec = this.codec;
    const host = this.host;
    const language = this.requestedLanguage;
    const audio = this.audioTrack;
    const software = this.software;
    const enhanced = this.enhanced;
    const audioOnly = this.audioOnly;
    const mp4 = this.lastWasMp4;
    const position = this.position;
    this.recovery.restore = () => {
      this.position = position;
      this.customQuality = custom;
      this.target = actual || quality;
      this.preferred = currentCodec || codec;
      this.host = host;
      this.audioTrack = audio;
      this.requestedLanguage = language;
      this.software = software;
      this.enhanced = enhanced;
      this.audioOnly = audioOnly;
      this.notify('切换失败，正在恢复原流');
      this.retry(mp4);
      this.target = quality;
      this.preferred = codec;
    };
  }

  selectStream(kind: string, index: number): void {
    if (!this.ready || !this.options || index < 0 || !Number.isInteger(index)) { return; }
    const options = this.options;
    if (kind === '线路' && index <= options.hosts.length) {
      const host = options.hosts[index - 1] || '';
      if (host === this.host) { return; }
      this.rememberStream();
      this.host = host;
    } else if (kind === '音轨' && index <= options.tracks.length) {
      const audio = options.tracks[index - 1] || 0;
      if (audio === this.audioTrack) { return; }
      this.rememberStream();
      this.audioTrack = audio;
    } else if (kind === '原声翻译' && index < options.languages.length) {
      const language = options.languages[index];
      if (language === this.language) { return; }
      this.rememberStream();
      this.requestedLanguage = language;
      this.audioTrack = 0;
      this.host = '';
    } else if (kind === '视频解码' && this.decoderChoice && index <= 1) {
      if (this.software === !!index) { return; }
      this.rememberStream();
      this.software = !!index;
    } else if (kind === '仅音频' && this.audioOnly !== !!index) {
      this.rememberStream();
      this.audioOnly = !!index;
      this.host = '';
    } else { return; }
    this.manualRetry();
  }

  private get needsDash(): boolean {
    return this.audioOnly || !!this.host || !!this.audioTrack || this.requestedLanguage !== undefined;
  }

  private bvid: string = '';
  private cid: number = 0;
  private surface: string = '';
  private session: HuiVideoSession = new HuiVideoSession();
  private get engine(): media.AVPlayer | undefined { return this.session.engine; }
  private version: number = 0;
  private timeout: number = -1;
  private foreground: boolean = true;

  private suspendWindow(): void {
    this.buffer.resetTrend();
    this.updateWindow?.(0);
  }

  stop(): void {
    this.rateLocked = false;
    this.buffer.recovery(false, Date.now());
    this.buffer.wait(false, Date.now());
    if (this.firstFrame) { console.info('Lili continuity ' + this.buffer.summary()); }
    this.link.stop();
    this.recovery.restore = undefined;
    this.offline = false;
    this.wanted = false;
    this.release();
  }

  private release(keepPrime: boolean = false): void {
    this.resumeOnFocus = false;
    this.boosting = false;
    if (!this.rateLocked) { this.rate = this.selectedRate; }
    ++this.version;
    this.routeChanged = false;
    this.sampleBuffer = undefined;
    this.updateWindow = undefined;
    this.buffer.wait(false, Date.now());
    this.buffer.resetTrend();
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
    this.directMp4 = false;
    this.buffer = new PlaybackBuffer();
    this.mobile = this.link.mobile();
    this.recovery.restore = undefined;
    this.options = undefined;
    this.host = '';
    this.audioTrack = 0;
    this.language = '';
    this.requestedLanguage = undefined;
    this.audioOnly = false;
    this.customQuality = false;
    this.target = this.networkQuality?.(this.mobile) ?? this.target;
    this.clicked = clicked || Date.now();
    this.firstFrame = 0;
    this.stalls = 0;
    this.accelerated = autoplay && resume === 0;
    console.info('Lili surfaceMs=' + (Date.now() - this.clicked) + ' click=' + this.clicked);
    this.sleeping = false;
    this.reconnecting = '';
    this.lastWasMp4 = false;
    this.preview = false;
    if (this.cid !== cid || this.bvid !== bvid || this.epId !== epId) { this.rateLocked = false; }
    this.epId = epId;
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
    if (online) {
      this.mobile = this.link.mobile();
      if (!this.customQuality) { this.target = this.networkQuality?.(this.mobile) ?? this.target; }
    }
    this.suspendWindow();
    // A route event says nothing about how much playable media remains.
    if (this.ready) {
      this.routeChanged = online;
      this.reconnecting = !online && this.buffering && this.wanted ? '网络已断开，等待恢复' : '';
      this.recovery.moved = Date.now();
      return;
    }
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
    this.recovery.begin();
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

  // A menu can outlive the stream that supplied its choices, even for a replay of the same CID.
  bindStreamChoice(pick: (index: number) => void): (index: number) => void {
    const version = this.version;
    return (index: number): void => {
      if (this.ready && this.version === version) { pick(index); }
    };
  }

  canSelectCodec(id: number): boolean {
    return this.ready && (id === 0 || this.codecs.includes(id));
  }

  selectCodec(id: number): void {
    if (!this.canSelectCodec(id)) { return; }
    if (this.preferred === id && (id === 0 || this.codec === id)) { return; }
    this.rememberStream();
    this.requireCodec = !!id;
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
    if (target !== this.quality) { this.rememberStream(); this.requireQuality = true; }
    this.customQuality = true;
    this.target = target;
    if (target !== this.quality) { this.manualRetry(); }
  }

  setRate(rate: number): void {
    if (this.requestRate(rate)) {
      this.selectedRate = rate;
      this.boosting = false;
      this.rateLocked = false;
    }
  }

  boost(active: boolean): void {
    if (!active) { this.finishBoost(false); return; }
    if (this.boosting || this.rateLocked || !this.ready || !this.playing) { return; }
    const target = Math.max(this.selectedRate, this.holdRate);
    this.boosting = target === this.rate || this.requestRate(target);
  }

  scrubRate(rate: number): boolean {
    return this.boosting && (rate === this.rate || this.requestRate(rate));
  }

  finishBoost(lock: boolean): void {
    if (!this.boosting) { return; }
    this.boosting = false;
    this.rateLocked = lock;
    if (!lock && this.rate !== this.selectedRate && !this.requestRate(this.selectedRate)) {
      // Retain the actual speed, but never turn a cancellation into a lock.
      this.notify('无法恢复倍速');
    }
  }

  unlockRate(): boolean {
    if (!this.rateLocked || !this.ready) { return false; }
    if (this.rate !== this.selectedRate && !this.requestRate(this.selectedRate)) { return false; }
    this.rateLocked = false;
    return true;
  }

  private requestRate(rate: number): boolean {
    try {
      if (!this.ready || !RATES.includes(rate)) { return false; }
      if (this.mpv) {
        if (!this.mpv.setRate(rate)) { return false; }
      } else {
        const player = this.engine;
        if (!player) { return false; }
        player.setPlaybackRate(rate);
      }
      this.rate = rate;
      return true;
    } catch (_) {
      this.notify('倍速设置失败');
      return false;
    }
  }

  private applySegmentMute(): void {
    const gain = this.canBalance && this.balanced ? this.options?.gain ?? 1 : 1;
    if (this.mpv) { this.mpv.mute(this.segmentMuted, gain); return; }
    if (!this.engine || !this.ready) { return; }
    try {
      this.engine.setVolume(this.segmentMuted ? 0 : gain);
    } catch (_) { this.notify('音量设置失败'); }
  }

  private canSwitchEarly(): boolean {
    return !this.recovery.restore && !this.needsDash && !this.preferred && !this.recovery.retries && this.quality > 0 && !this.preview;
  }

  private async open(dash: boolean, resume: number, autoplay: boolean, excluded: number = 0,
    fallback?: Promise<Source | undefined>, early: boolean = false, recoveryQuality: number = 0,
    expiredTrack: string = '', previousKey: string = '', savedBackup?: Promise<Source | undefined>): Promise<void> {
    this.release(!!this.primed);
    const token = this.version;
    const route = routeId();
    const click = this.clicked;
    const trace = ' click=' + click + ' attempt=' + token;
    const opened = Date.now();
    this.loading(true);
    this.position = resume;
    this.quality = 0;
    console.info('Lili open cid=' + this.cid + ' target=' + this.target + ' resume=' + resume + ' play=' + autoplay);
    if (!resume) { this.duration = 0; }
    this.format = dash ? 'DASH' : 'MP4';
    this.error = '';
    let selected = 0;
    let rendered = false;
    let current: Source | undefined;
    let stats: (() => string) | undefined;
    const snapshot = (phase: string): void => {
      if (stats) { console.info('Lili relay phase=' + phase + ' elapsed=' + (Date.now() - opened) + trace + ' ' + stats()); }
    };
    let restoreQuality = 0;
    let upgradeTime = 0;
    const initialChoice = this.manualChoice;
    let backup = savedBackup;
    const requestBackup = (required: number, parallel: boolean): Promise<Source | undefined> => {
      if (backup) { return backup; }
      console.info('Lili startup backup parallel=' + parallel + ' required=' + required + trace);
      const request = stream(this.bvid, this.cid, false, required, this.epId).then((mp4: Source) => {
        if (mp4.preview || !mp4.quality || route !== routeId()) { return undefined; }
        return mp4;
      }).catch(() => undefined);
      backup = request;
      request.then((result: Source | undefined) => {
        if (!result && backup === request) { backup = undefined; }
      });
      return request;
    };
    const fail = (reason: string): void => {
      if (this.version !== token) { return; }
      if (rendered && this.wanted && !this.seeking) { this.buffer.recovery(true, Date.now()); }
      snapshot('failed');
      if (this.recovery.rollback()) { return; }
      if (this.needsDash) {
        if (this.host || this.audioTrack || this.requestedLanguage !== undefined) {
          this.host = '';
          this.audioTrack = 0;
          this.requestedLanguage = undefined;
          this.notify('当前线路或音轨不可用，尝试自动选择');
        }
        this.recover();
        return;
      }
      const elapsed = Date.now() - this.started;
      const expired = this.recovery.failure(this.format, this.quality, selected, reason, stats?.() || '');
      const alternate = route === routeId() ? backup : undefined;
      const canRetry = dash && !this.epId && !current?.preview && this.foreground && this.wanted &&
        !this.sleeping && route === routeId() && elapsed < 12000 && reason !== 'seek-stall' && reason !== 'timeout';
      console.info('Lili recovery elapsed=' + elapsed + ' expired=' + expired + trace);
      console.warn('Lili ' + this.format + ' failed ' + reason + trace);
      if (!dash && current?.reserve && !this.directMp4 && !this.offline) {
        this.directMp4 = true;
        this.open(false, this.position, this.wanted, 0, undefined, early);
        return;
      }
      if (this.output.attached && !this.offline && !dash && reason !== 'source' && reason !== '5411006') {
        this.fallbackOutput();
        this.reloadOutput();
        return;
      }
      if (rendered && this.routeChanged && !this.offline) {
        this.accelerated = false;
        this.retry();
        return;
      }
      if (rendered && !this.offline && restoreQuality && initialChoice === this.manualChoice &&
        Date.now() - upgradeTime < 10000) {
        this.accelerated = false;
        this.open(true, this.position, this.wanted, 0, undefined, true, restoreQuality);
      } else if (rendered || this.offline) {
        this.accelerated = false;
        this.recover();
      } else if (canRetry && expired && current?.identity && initialChoice === this.manualChoice) {
        this.open(true, this.position, this.wanted, excluded, undefined, true, recoveryQuality,
          expired, current.identity(expired), alternate);
      } else if (canRetry && selected > 1 && !excluded && !expired &&
        current?.codecs.includes(1)) {
        this.notify(CODECS[selected] + ' 播放失败，尝试兼容编码');
        this.open(true, this.position, this.wanted, selected, undefined, true, recoveryQuality, '', '', alternate);
      } else if (dash) {
        const lower = canRetry && current && !alternate && !recoveryQuality && !expiredTrack &&
          !current.low ? this.recovery.lower(current.choices, current.quality) : 0;
        if (lower) {
          this.accelerated = false;
          this.open(true, this.position, this.wanted, excluded, undefined, true, lower);
        } else if (this.recovery.failedMp4()) {
          this.recover();
        } else {
          this.open(false, this.position, this.wanted, 0, alternate);
        }
      } else if (early) {
        // A slow DASH may still be valid. Give it a full attempt if the shortcut failed.
        this.accelerated = false;
        this.open(true, this.position, this.wanted, 0, undefined, true);
      } else { this.recover(); }
    };
    try {
      const pending = this.mpv ? Promise.resolve(undefined) : this.primed ?? this.session.create().catch(() => undefined);
      this.primed = undefined;
      let denied = false;
      const resolvedSource = await (fallback ?? stream(this.bvid, this.cid, dash, recoveryQuality || this.target, this.epId,
        excluded ? 1 : this.preferred, excluded, this.accelerated && !this.recovery.retries, !!expiredTrack, !!this.mpv,
        this.mobile ? this.cacheDir : '', { host: this.host, audio: this.audioTrack, language: this.requestedLanguage,
          audioOnly: this.audioOnly }).catch((err: Error) => {
          denied = err instanceof VideoUnavailable;
          const stage = denied ? 'access' : err.message === 'Invalid media response' ? 'manifest' :
            err.message === '没有可解码的视频轨道' ? 'codec' : 'lookup';
          console.info('Lili sourceFailure stage=' + stage + trace);
          return undefined;
        }));
      const resolved = Date.now();
      const player = await pending;
      console.info('Lili startup sourceWaitMs=' + (resolved - opened) + ' playerWaitMs=' +
        (Date.now() - resolved) + ' dash=' + dash + ' resume=' + (resume > 0) + trace);
      if (denied && token === this.version && !this.offline && !this.recovery.restore) {
        this.release();
        this.error = '视频已失效或无播放权限，点击重试';
        this.unavailable();
        return;
      }
      if ((!player && !this.mpv) || !resolvedSource || this.version !== token) {
        resolvedSource?.close?.();
        fail('source');
        return;
      }
      if (expiredTrack && resolvedSource.identity?.(expiredTrack) === previousKey) {
        resolvedSource.close?.();
        fail('unchanged');
        return;
      }
      const source = this.mobile && !this.mpv && !dash && !this.directMp4 && this.cacheDir ?
        reserveProgressive(resolvedSource, this.cacheDir) : resolvedSource;
      current = source;
      if (source.options && this.options && source.options.languages.length <= 2 &&
        this.requestedLanguage !== undefined && this.options.languages.includes(this.requestedLanguage)) {
        source.options.languages = this.options.languages;
        source.options.languageLabels = this.options.languageLabels;
      }
      this.options = source.options;
      this.language = source.language || '';
      if (dash && !this.recovery.requested) { this.recovery.requested = source.quality; }
      stats = source.stats;
      const close = source.close;
      this.closeSource = close ? () => {
        snapshot('close');
        console.info('Lili startup closing cached=' + !!source.cached + ' rendered=' + rendered + trace);
        close();
      } : undefined;
      console.info('Lili cached=' + !!source.cached + ' adaptive=' + !!source.upgrade);
      if (this.recovery.restore && !this.audioOnly &&
        ((this.requireQuality && this.target !== source.quality) || (this.requireCodec && this.preferred !== source.codec))) {
        fail('unavailable');
        return;
      }
      selected = source.codec;
      this.codec = selected;
      if (dash || !this.codecs.length) { this.codecs = source.codecs; }
      console.info('Lili codec ' + CODECS[selected] + ' available=' + source.codecs.join(',') +
        ' quality=' + source.quality + ' sourceMs=' + (Date.now() - this.started));
      if (!this.audioOnly && this.preferred && selected !== this.preferred) { this.notify('当前使用 ' + CODECS[selected] + ' 编码'); }
      this.preview = source.preview;
      this.quality = source.quality;
      let applyInitial: (() => void) | undefined;
      let prepared = false;
      let sampling = false;
      let adjust: ((direction: number) => void) | undefined;
      this.updateWindow = (target: number): void => {
        source.reserve?.(this.position, target, this.quality === source.low, this.offline, this.duration);
      };
      this.sampleBuffer = async (): Promise<void> => {
        if (!rendered || !this.mobile || sampling || this.offline || this.seeking || this.buffering) { return; }
        sampling = true;
        try {
          const info = player ? await player.getPlaybackInfo() : undefined;
          if (token !== this.version || !this.playing || !this.wanted || this.seeking ||
            this.offline || this.buffering || !this.mobile) { return; }
          const ms = info ? Math.round(Number(info['buffer_duration']) * 1000) : this.mpv?.cachedMs() ?? -1;
          const speed = info ? Number(info['download_rate']) : 0;
          const high = source.bandwidth || source.upgrade || 0;
          const currentRate = this.quality === source.low ? source.initial || 0 : high;
          const audioRate = source.audioBandwidth || 0;
          const ahead = PlaybackBuffer.ahead(ms, this.position, this.quality === source.low, stats?.() || '');
          this.buffer.sample(ms, this.duration - this.position, this.rate, speed,
            currentRate + audioRate, high + audioRate, ahead);
          this.updateWindow?.(this.buffer.target);
          if (this.buffer.direction !== 0 && !this.promote) { adjust?.(this.buffer.direction); }
        } catch (_) {
          if (token === this.version) { this.suspendWindow(); }
        } finally { sampling = false; }
      };
      if (player && source.upgrade && source.initial && canIUse('SystemCapability.Multimedia.Media.Core')) {
        const choice = this.manualChoice;
        const high = source.upgrade;
        const low = source.initial;
        let available = false;
        let applied = false;
        let pendingRate = 0;
        let reduced = false;
        adjust = (direction: number): void => {
          if (!available || !applied || pendingRate || this.manualChoice !== choice ||
            this.version !== token || !this.wanted || this.seeking || this.offline || this.sleeping) { return; }
          const down = direction < 0;
          if (down ? this.quality !== source.quality : !reduced || this.quality !== source.low) { return; }
          pendingRate = down ? low : high;
          this.suspendWindow();
          restoreQuality = down ? 0 : source.low || 0;
          upgradeTime = Date.now();
          try { player.setBitrate(pendingRate); }
          catch (_) { pendingRate = 0; restoreQuality = 0; }
        };
        applyInitial = (): void => {
          if (!prepared || !available || applied || rendered || choice !== this.manualChoice ||
            token !== this.version || this.engine !== player) { return; }
          applied = true;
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
                if (this.playing && this.wanted && this.foreground && !this.buffering && !this.offline && !this.seeking) { switchTrack(); }
                else { this.promote = switchTrack; }
              }).catch(() => console.info('Lili upgrade unavailable'));
            };
          } catch (_) { this.promote = undefined; }
        };
        player.on('availableBitrates', (rates: number[]) => {
          if (token !== this.version || rendered || applied) { return; }
          available = rates.includes(high) && rates.includes(low);
          console.info('Lili rates prepared=' + prepared + ' available=' + available + trace);
          applyInitial?.();
        });
        player.on('bitrateDone', (value: number) => {
          if (token !== this.version || choice !== this.manualChoice) { return; }
          if (value !== low && value !== high) { return; }
          if (pendingRate === value) {
            pendingRate = 0;
            reduced = value === low;
          }
          this.quality = value === low ? (source.low || source.quality) : source.quality;
          this.suspendWindow();
          console.info('Lili bitrate=' + value + ' elapsed=' + (Date.now() - this.clicked) + trace);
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
        const required = this.target || source.quality > 32 || source.stats ? source.quality : 0;
        const eligible = (): boolean => token === this.version && !this.ready && !rendered &&
          this.wanted && this.foreground && !this.sleeping && !this.offline && route === routeId();
        // Resolve the actual quality and preview status first. Only race the address lookup
        // against DASH preparation, never the second decoder or the switch itself.
        if (!this.epId && !excluded && routeTiming.repeated(route, required) && eligible()) {
          requestBackup(required, true);
        }
        this.backupTimer = setTimeout(() => {
          if (!eligible()) { return; }
          requestBackup(required, false).then((mp4: Source | undefined) => {
            if (!mp4 || mp4.quality < required || !eligible()) { return; }
            console.info('Lili fallback elapsedMs=' + (Date.now() - this.started) + trace);
            this.open(false, this.position, this.wanted, 0, Promise.resolve(mp4), true);
          });
        }, this.epId ? 650 : routeTiming.delay(route, source.quality, !source.cached && !resume));
      }
      const remaining = dash && early ? Math.max(0, 12000 - (Date.now() - this.started)) : 12000;
      this.timeout = setTimeout(() => {
        if (!this.recovery.restore && (!this.foreground || !this.wanted || this.sleeping || this.seeking)) { return; }
        fail('timeout');
      }, remaining);
      const rangeHD = dash && resume > 0 && !this.epId && !source.preview && source.quality >= 64 &&
        !source.upgrade && !!source.stats && !early && !this.recovery.retries;
      if (dash && resume) { console.info('Lili rangeHD=' + rangeHD + trace); }
      const config: HuiVideoSource = {
        url: source.url, headers: { 'Referer': REFERER, 'User-Agent': AGENT }, surface: input,
        resume: resume, showFirstFrame: !autoplay,
        useRange: (): boolean => {
          // HuiVideoSession invokes this in initialized, before prepare().
          if (player && this.mobile) {
            player.setPlaybackStrategy({ preferredBufferDuration: RESERVE_MIN / 1000,
              showFirstFrameOnPrepare: !autoplay }).catch(() => console.info('Lili native buffer default'));
          }
          return rangeHD || (!dash && !this.recovery.retries);
        },
        shouldPlay: () => this.foreground && this.wanted && !this.sleeping,
        onInterrupt: (event: audio.InterruptEvent) => this.interrupt(event),
        onError: (code: number) => {
          console.info('Lili playerError code=' + code + ' prepared=' + prepared + ' rendered=' + rendered +
            ' relay=' + !!stats + ' rangeHD=' + rangeHD + trace);
          fail(String(code));
        },
        onBuffer: (busy: boolean) => {
          if (busy) { this.suspendWindow(); }
          if (this.offline && rendered) {
            this.reconnecting = busy && this.wanted ? '网络已断开，等待恢复' : '';
          }
          this.buffer.wait(busy && rendered && !this.seeking && this.wanted, Date.now());
          if (busy && !this.buffering && this.firstFrame && Date.now() - this.firstFrame <= 10000) {
            console.info('Lili startupStalls=' + (++this.stalls) + trace);
          }
          if (busy !== this.buffering) { snapshot(busy ? 'buffer' : 'resume'); }
          this.buffering = busy;
          this.loading(busy);
        },
        onSpeed: (rate: number) => {
          if (rate === this.rate) { this.changed(false); }
        },
        onSeek: (ms: number) => {
          const userSeek = this.seeking;
          this.position = ms;
          this.finishSeek(true);
          this.confirmed(ms);
          this.changed(true);
          if (dash && resume && !userSeek && !rendered && this.ready && this.wanted && !this.epId) {
            const initialStats = stats?.() || '{}';
            this.recovery.watchSeek(() => {
              if (token === this.version && !rendered && this.wanted && this.foreground && !this.sleeping &&
                !this.seeking && initialChoice === this.manualChoice && this.position === ms) {
                if (this.recovery.stalled(initialStats, stats?.() || '{}')) { fail('seek-stall'); }
                else { snapshot('seek-data-without-frame'); }
              }
            });
          }
          snapshot('seekDone');
          console.info('Lili seekDone=' + ms + trace);
        },
        onTime: (ms: number) => {
          if (ms !== this.position) { this.recovery.moved = Date.now(); }
          this.position = ms;
          if (!this.seeking) { this.confirmed(ms); }
        },
        onFrame: () => {
          if (rendered) { return; }
          rendered = true;
          this.recovery.restore = undefined;
          this.buffer.recovery(false, Date.now());
          this.frameShown();
          this.recovery.cancelSeek();
          backup = undefined;
          snapshot('frame');
          if (player && !this.epId && !source.preview && !this.preferred && !this.recovery.retries && (dash || this.recovery.requested > 0)) {
            routeTiming.observe(route, this.recovery.requested || source.quality, !dash);
          }
          if (!this.firstFrame && autoplay) {
            this.firstFrame = Date.now();
            console.info('Lili clickToFrameMs=' + (this.firstFrame - this.clicked) + ' quality=' + this.quality +
              ' format=' + this.format + ' cached=' + !!source.cached + ' actualMs=' + (player?.currentTime ?? this.mpv?.currentTime) + trace);
          }
          clearTimeout(this.timeout);
          const timing = autoplay ? ' firstMs=' + (Date.now() - this.started) : ' manual';
          console.info('Lili frame ' + this.format + ' ' + this.width + 'x' + this.height + timing + ' actualMs=' + (player?.currentTime ?? this.mpv?.currentTime));
        },
        onState: (state: string) => {
          if (state === 'prepared') {
            prepared = true;
            applyInitial?.();
            snapshot('prepared');
            console.info('Lili startup preparedMs=' + (Date.now() - opened) + trace);
            clearTimeout(this.backupTimer);
            this.reconnecting = '';
            this.watchForStall(token);
          }
          console.info('Lili ' + this.format + ' state=' + state + ' ms=' + this.position);
          this.transition(player, state, resume);
          if (player && this.audioOnly && state === 'prepared') { config.onFrame?.(); }
        }
      };
      if (player) {
        player.on('playbackRateDone', (rate: number) => {
          if (token === this.version && player === this.engine) { config.onSpeed?.(rate); }
        });
        await this.session.load(player, config);
      }
      else { this.mpv?.load(config, source.audioUrl, this.mobile ? RESERVE_MAX / 1000 : 0, this.software, this.audioOnly, this.enhanced); }
    } catch (_) { fail('load'); }
  }

  private watchForStall(token: number): void {
    this.recovery.watch(() => this.version === token, () => this.playing && this.wanted && this.foreground,
      () => this.buffering, () => {
        if (!this.offline && this.promote && this.firstFrame && !this.seeking && !this.sleeping) { this.promote(); this.promote = undefined; }
      }, () => {
        if (this.offline) {
          this.reconnecting = '网络已断开，等待恢复';
          return;
        }
        if (this.recovery.rollback()) { return; }
        if (!this.seeking) { this.buffer.recovery(true, Date.now()); }
        // Only replace a single-track source after an observed stall. Keep
        // target untouched so the next natural reopen restores the user's choice.
        const lower = this.mobile && this.buffering && !this.seeking && !this.preview ?
          this.recovery.lower(this.choices, this.quality) : 0;
        if (lower) {
          this.accelerated = false;
          this.started = Date.now();
          this.open(true, this.position, this.wanted, 0, undefined, true, lower);
        } else { this.recover(); }
      }, () => this.sampleBuffer?.());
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
      if (!this.audioOnly) { this.setRatio(this.ratio); }
      player?.getTrackDescription().then((tracks: media.MediaDescription[]) => {
        if (canIUse('SystemCapability.Multimedia.Media.Core')) {
          // @SuppressWarnings syscap
          console.info('Lili tracks ' + tracks.map((t: media.MediaDescription) => String(t[media.MediaDescriptionKey.MD_KEY_CODEC_MIME])).join(','));
        }
      }).catch(() => {});
      if (!this.audioOnly && !this.promote && this.target && this.quality !== this.target) { this.notify('所选画质不可用，已切换至 ' + qualityLabel(this.quality)); }
      if (this.rate !== 1 && !this.requestRate(this.rate)) {
        this.rateLocked = false;
        this.rate = 1;
        if (this.selectedRate !== 1) { this.requestRate(this.selectedRate); }
      }
      if (this.segmentMuted || this.balanced) { this.applySegmentMute(); }
      if (!this.foreground || !this.wanted || this.sleeping) {
        clearTimeout(this.timeout);
        if (player) { this.recovery.restore = undefined; }
      }
    } else if (state === 'playing') {
      this.playing = true;
    } else if (state === 'paused' || state === 'completed') {
      this.suspendWindow();
      this.buffer.wait(false, Date.now());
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
      this.recovery.cancelSeek();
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
    if (!this.wanted) {
      this.buffer.recovery(false, Date.now());
      if (this.offline && this.ready) { this.reconnecting = ''; }
      this.suspendWindow();
      this.buffer.wait(false, Date.now());
      this.recovery.cancelSeek();
    }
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
      this.recovery.cancelSeek();
      const next = (this.mpv ?? this.session).seek(ms);
      if (next >= 0) {
        this.suspendWindow();
        this.seeking = true;
        this.seekResult = result;
        this.position = next;
        return;
      }
    } catch (_) { console.warn('Lili seek failed'); }
    result?.(false);
  }
}
