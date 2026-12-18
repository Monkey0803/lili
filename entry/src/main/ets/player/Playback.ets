import { media } from '@kit.MediaKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { AGENT, REFERER } from '../data/Transport';
import { LinkMonitor } from './LinkMonitor';
import { Source, stream, qualityLabel, CODECS } from '../data/Bili';

export const RATES: number[] = [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2];
const SPEEDS: media.PlaybackSpeed[] = [
  media.PlaybackSpeed.SPEED_FORWARD_0_50_X, media.PlaybackSpeed.SPEED_FORWARD_0_75_X,
  media.PlaybackSpeed.SPEED_FORWARD_1_00_X, media.PlaybackSpeed.SPEED_FORWARD_1_25_X,
  media.PlaybackSpeed.SPEED_FORWARD_1_50_X, media.PlaybackSpeed.SPEED_FORWARD_1_75_X,
  media.PlaybackSpeed.SPEED_FORWARD_2_00_X
];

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
  quality: number = 0;
  choices: number[] = [];
  paused: () => void = () => {};
  completed: () => void = () => {};
  notify: (text: string) => void = () => {};
  private ratio: number = 0;
  setRatio(mode: number): void {
    this.ratio = mode;
    if (!this.engine || !this.ready) { return; }
    try {
      this.engine.videoScaleType = mode === 0 ? media.VideoScaleType.VIDEO_SCALE_TYPE_SCALED_ASPECT :
        mode === 1 ? media.VideoScaleType.VIDEO_SCALE_TYPE_FIT_CROP : media.VideoScaleType.VIDEO_SCALE_TYPE_FIT;
    } catch (_) { this.notify('当前设备不支持此画面比例'); }
  }

  codec: number = 0;
  codecs: number[] = [];
  preferred: number = 0;
  reconnecting: string = '';
  private link: LinkMonitor = new LinkMonitor();
  private offline: boolean = false;
  private wanted: boolean = false;
  private retryTimer: number = -1;
  private backupTimer: number = -1;
  private watchdog: number = -1;
  private retries: number = 0;
  private moved: number = 0;
  private started: number = 0;
  private rangeStart: number = 0;
  private target: number = 0;
  private bvid: string = '';
  private cid: number = 0;
  private surface: string = '';
  private engine?: media.AVPlayer;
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
    this.boosting = false;
    this.rate = this.selectedRate;
    ++this.version;
    clearTimeout(this.retryTimer);
    clearTimeout(this.backupTimer);
    clearInterval(this.watchdog);
    clearTimeout(this.timeout);
    const old = this.engine;
    this.engine = undefined;
    this.rangeStart = 0;
    this.playing = false;
    this.ready = false;
    this.changed(false);
    if (old) { old.release().catch(() => {}); }
  }

  private epId: number = 0;
  start(bvid: string, cid: number, surface: string, resume: number = 0, epId: number = 0, autoplay: boolean = true): void {
    this.sleeping = false;
    this.reconnecting = '';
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
      this.manualRetry();
    }
  }

  private retry(): void {
    if (this.offline) {
      this.release();
      this.reconnecting = '网络已断开，等待恢复';
      return;
    }
    this.started = Date.now();
    this.open(true, this.position, this.wanted);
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

  manualRetry(): void {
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
    const index = RATES.indexOf(rate);
    if (!this.ready || !this.engine || index < 0) { return false; }
    try {
      this.engine.setSpeed(SPEEDS[index]);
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
      this.engine.setVolume(value);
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
      const pending = media.createAVPlayer().catch(() => undefined);
      const source = await (fallback ?? stream(this.bvid, this.cid, dash, this.target, this.epId,
        excluded ? 1 : this.preferred, excluded).catch(() => undefined));
      const player = await pending;
      if (!player || !source || this.version !== token) {
        player?.release().catch(() => {});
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
      this.engine = player;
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
      player.on('error', (e: BusinessError) => fail(String(e.code)));
      player.on('speedDone', (speed: number) => {
        if (this.version !== token) { return; }
        const index = SPEEDS.indexOf(speed);
        // A delayed temporary speed acknowledgement must not override the restored rate.
        if (RATES[index] !== this.rate) { return; }
        this.changed(false);
        console.info('Lili speedDone=' + speed + ' rate=' + this.rate);
      });
      let restoring = resume > 0;
      player.on('seekDone', (ms: number) => {
        if (this.version === token) {
          restoring = false;
          this.position = ms;
          this.changed(true);
          console.info('Lili seekDone=' + ms);
        }
      });
      player.on('timeUpdate', (ms: number) => {
        if (this.version === token && ms >= 0 && !restoring) {
          if (ms !== this.position) { this.moved = Date.now(); }
          this.position = ms;
        }
      });
      player.on('startRenderFrame', () => {
        if (this.version !== token) { return; }
        if (rendered) { return; }
        rendered = true;
        clearTimeout(this.timeout);
        const timing = autoplay ? ' firstMs=' + (Date.now() - this.started) : ' manual';
        console.info('Lili frame ' + this.format + ' ' + player.width + 'x' + player.height + timing + ' actualMs=' + player.currentTime);
      });
      player.on('stateChange', (state: string) => {
        if (this.version !== token) { return; }
        if (state === 'prepared') {
          clearTimeout(this.backupTimer);
          if (this.rangeStart || resume >= player.duration) { restoring = false; }
          this.reconnecting = '';
          let stable = 0;
          this.moved = Date.now();
          this.watchdog = setInterval(() => {
            if (this.version !== token) { return; }
            if (this.playing && this.wanted && this.foreground) {
              if (Date.now() - this.moved > 10000) { this.recover(); }
              else if (Date.now() - this.moved < 1500 && ++stable >= 5) { this.retries = 0; }
            } else { this.moved = Date.now(); }
          }, 1000);
        }
        console.info('Lili ' + this.format + ' state=' + state + ' ms=' + this.position);
        this.transition(player, state, resume).catch((e: BusinessError) => fail(String(e.code)));
      });
      await player.setMediaSource(media.createMediaSourceWithUrl(source.url, { 'Referer': REFERER, 'User-Agent': AGENT }),
        autoplay ? undefined : { showFirstFrameOnPrepare: true });
    } catch (err) { fail((err as Error).message); }
  }

  private async transition(player: media.AVPlayer, state: string, resume: number): Promise<void> {
    if (state === 'initialized') {
      player.surfaceId = this.surface;
      // MP4 can position during prepare. On DASH this delayed prepare in repeat
      // measurements, so seek as soon as the separate tracks are ready.
      if (this.format === 'MP4' && resume > 0 && !this.retries) {
        try {
          await player.setPlaybackRange(resume, -1, media.SeekMode.SEEK_CLOSEST);
          if (this.engine !== player) { return; }
          this.rangeStart = resume;
        } catch (_) { console.info('Lili range unavailable'); }
        if (this.engine !== player) { return; }
      }
      await player.prepare();
    } else if (state === 'prepared') {
      this.width = player.width;
      this.height = player.height;
      this.duration = player.duration;
      this.ready = true;
      if (resume >= player.duration) {
        this.position = 0;
        if (this.rangeStart) { this.seek(0); }
      } else if (!this.rangeStart && resume > 0) { this.seek(resume); }
      this.setRatio(this.ratio);
      player.getTrackDescription().then((tracks: media.MediaDescription[]) => {
        console.info('Lili tracks ' + tracks.map((t: media.MediaDescription) => String(t[media.MediaDescriptionKey.MD_KEY_CODEC_MIME])).join(','));
      }).catch(() => {});
      if (this.target && this.quality !== this.target) { this.notify('所选画质不可用，已切换至 ' + qualityLabel(this.quality)); }
      if (this.rate !== 1) { this.setRate(this.rate); }
      if (this.volume !== 1) { this.setVolume(this.volume); }
      if (this.foreground && this.wanted && !this.sleeping) { await player.play(); } else { clearTimeout(this.timeout); }
    } else if (state === 'playing') {
      this.playing = true;
      if (!this.foreground || this.sleeping) { await player.pause(); }
    } else if (state === 'paused' || state === 'completed') {
      this.boost(false);
      this.playing = false;
      if (state === 'paused') { this.paused(); }
      if (state === 'completed') { this.wanted = false; this.position = this.duration; this.completed(); }
    }
    if (this.engine === player) { this.changed(false); }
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
    this.wanted = play && this.foreground;
    if (this.wanted) { this.sleeping = false; this.moved = Date.now(); }
    else if (this.ready) { clearTimeout(this.timeout); }
    const p = this.engine;
    if (!p || !this.ready) { return; }
    try {
      if (!play && p.state === 'playing') { await p.pause(); }
      else if (play && this.foreground && p.state !== 'playing') {
        this.sleeping = false;
        await p.play();
      }
    } catch (_) { console.warn('Lili playback state changed'); }
  }
  seek(ms: number): void {
    if (!this.engine || !this.ready) { return; }
    try {
      this.engine.seek(Math.floor(ms), media.SeekMode.SEEK_CLOSEST);
      this.position = ms;
    } catch (_) { console.warn('Lili seek failed'); }
  }
}
