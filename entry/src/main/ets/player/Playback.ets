import { media } from '@kit.MediaKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { AGENT, REFERER } from '../data/Transport';
import { stream, qualityLabel } from '../data/Bili';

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

  private target: number = 0;
  private bvid: string = '';
  private cid: number = 0;
  private surface: string = '';
  private engine?: media.AVPlayer;
  private version: number = 0;
  private timeout: number = -1;
  private foreground: boolean = true;

  stop(): void {
    ++this.version;
    clearTimeout(this.timeout);
    const old = this.engine;
    this.engine = undefined;
    this.playing = false;
    this.ready = false;
    this.changed(false);
    if (old) { old.release().catch(() => {}); }
  }

  private epId: number = 0;
  start(bvid: string, cid: number, surface: string, resume: number = 0, epId: number = 0): void {
    this.sleeping = false;
    this.epId = epId;
    this.preview = false;
    this.bvid = bvid;
    this.cid = cid;
    this.surface = surface;
    this.choices = [];
    this.open(true, resume, true);
  }

  selectQuality(target: number): void {
    if (!this.ready || !this.choices.includes(target)) { return; }
    this.target = target;
    if (target !== this.quality) { this.open(true, this.position, this.playing); }
  }

  setRate(rate: number): void {
    const index = RATES.indexOf(rate);
    if (!this.ready || !this.engine || index < 0) { return; }
    try { this.engine.setSpeed(SPEEDS[index]); }
    catch (_) { this.notify('倍速设置失败'); }
  }

  setVolume(value: number): void {
    if (!this.engine || !this.ready) { return; }
    try {
      this.engine.setVolume(value);
      this.volume = value;
    } catch (_) { this.notify('音量设置失败'); }
  }

  private async open(dash: boolean, resume: number, autoplay: boolean): Promise<void> {
    this.stop();
    const token = this.version;
    this.position = resume;
    this.quality = 0;
    console.info('Lili open cid=' + this.cid + ' target=' + this.target + ' resume=' + resume + ' play=' + autoplay);
    if (!resume) { this.duration = 0; }
    this.format = dash ? 'DASH' : 'MP4';
    this.error = '';
    const fail = (reason: string): void => {
      if (this.version !== token) { return; }
      console.warn('Lili ' + this.format + ' failed ' + reason);
      if (dash) { this.open(false, this.position, this.ready ? this.playing : autoplay); }
      else { this.stop(); this.error = this.epId ? '播放失败，请检查网络或观看权限，点击重试' : '播放失败，点击重试'; }
    };
    try {
      const source = await stream(this.bvid, this.cid, dash, this.target, this.epId);
      if (this.version !== token) { return; }
      this.preview = source.preview;
      this.quality = source.quality;
      if (dash || !this.choices.length) { this.choices = source.choices; }
      if (!dash && source.quality && !this.choices.includes(source.quality)) {
        this.choices = this.choices.concat([source.quality]);
      }
      const player = await media.createAVPlayer();
      if (this.version !== token) { await player.release(); return; }
      this.engine = player;
      this.timeout = setTimeout(() => fail('timeout'), 14000);
      player.on('error', (e: BusinessError) => fail(String(e.code)));
      player.on('speedDone', (speed: number) => {
        if (this.version !== token) { return; }
        const index = SPEEDS.indexOf(speed);
        if (index >= 0) { this.rate = RATES[index]; }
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
        if (this.version === token && ms >= 0 && !restoring) { this.position = ms; }
      });
      player.on('startRenderFrame', () => {
        if (this.version !== token) { return; }
        clearTimeout(this.timeout);
        console.info('Lili frame ' + this.format + ' ' + player.width + 'x' + player.height);
      });
      player.on('stateChange', (state: string) => {
        if (this.version !== token) { return; }
        if (state === 'prepared' && resume >= player.duration) { restoring = false; }
        console.info('Lili ' + this.format + ' state=' + state + ' ms=' + this.position);
        this.transition(player, state, resume, autoplay).catch((e: BusinessError) => fail(String(e.code)));
      });
      player.setMediaSource(media.createMediaSourceWithUrl(source.url, { 'Referer': REFERER, 'User-Agent': AGENT }));
    } catch (err) { fail((err as Error).message); }
  }

  private async transition(player: media.AVPlayer, state: string, resume: number, autoplay: boolean): Promise<void> {
    if (state === 'initialized') {
      player.surfaceId = this.surface;
      await player.prepare();
    } else if (state === 'prepared') {
      this.width = player.width;
      this.height = player.height;
      this.duration = player.duration;
      this.ready = true;
      this.setRatio(this.ratio);
      player.getTrackDescription().then((tracks: media.MediaDescription[]) => {
        console.info('Lili tracks ' + tracks.map((t: media.MediaDescription) => String(t[media.MediaDescriptionKey.MD_KEY_CODEC_MIME])).join(','));
      }).catch(() => {});
      if (this.target && this.quality !== this.target) { this.notify('所选画质不可用，已切换至 ' + qualityLabel(this.quality)); }
      if (this.rate !== 1) { this.setRate(this.rate); }
      if (this.volume !== 1) { this.setVolume(this.volume); }
      if (resume >= player.duration) { this.position = 0; }
      if (resume > 0 && resume < player.duration) { this.seek(resume); }
      if (this.foreground && autoplay && !this.sleeping) { await player.play(); } else { clearTimeout(this.timeout); }
    } else if (state === 'playing') {
      this.playing = true;
      if (!this.foreground || this.sleeping) { await player.pause(); }
    } else if (state === 'paused' || state === 'completed') {
      this.playing = false;
      if (state === 'paused') { this.paused(); }
      if (state === 'completed') { this.position = this.duration; this.completed(); }
    }
    if (this.engine === player) { this.changed(false); }
  }

  sleep(): void {
    this.sleeping = true;
    this.setPlaying(false);
  }

  setActive(active: boolean): void {
    this.foreground = active;
    if (!active && this.playing) { this.setPlaying(false); }
  }
  toggle(): void { this.setPlaying(!this.playing); }
  async setPlaying(play: boolean): Promise<void> {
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
