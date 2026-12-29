import { common, wantAgent, WantAgent } from '@kit.AbilityKit';
import { backgroundTaskManager as tasks } from '@kit.BackgroundTasksKit';
import { avSession } from '@kit.AVSessionKit';
import { PiPWindow } from '@kit.ArkUI';
import { image } from '@kit.ImageKit';
import { coverBytes } from '../data/Transport';
import { Playback } from './Playback';

export class SystemPlayer {
  private session?: avSession.AVSession;
  private pip?: PiPWindow.PiPController;
  private context?: common.UIAbilityContext;
  private agent?: WantAgent;
  private task?: number;
  private working: boolean = false;
  private unavailable: boolean = false;
  private disposed: boolean = false;
  private background: boolean = false;
  private mini: boolean = false;
  private visible: boolean = true;
  private artwork?: image.PixelMap;
  miniChanged: (active: boolean) => void = () => {};
  private metadata?: avSession.AVMetadata;
  private player: Playback;
  private restoring: boolean = false;
  private lastState: string = '';
  change: (delta: number) => void = () => {};
  denied: () => void = () => {};
  constructor(player: Playback) { this.player = player; }

  private cancelled = (event: tasks.ContinuousTaskCancelInfo): void => {
    if (event.id !== this.task || this.disposed) { return; }
    this.task = undefined;
    this.allow(false);
    this.denied();
  };

  async attach(host: common.UIAbilityContext, multiple: boolean, cover: string): Promise<void> {
    this.context = host;
    try {
      const session = await avSession.createAVSession(host, 'Lili', 'video');
      if (this.disposed) { await session.destroy(); return; }
      this.session = session;
      session.on('play', () => this.command(true));
      session.on('pause', () => this.command(false));
      session.on('stop', () => this.command(false));
      session.on('seek', (ms: number) => this.player.seek(Math.min(this.player.duration, Math.max(0, ms))));
      session.on('fastForward', () => this.skip(1));
      session.on('rewind', () => this.skip(-1));
      if (multiple) {
        session.on('playPrevious', () => this.change(-1));
        session.on('playNext', () => this.change(1));
      }
      const agent = await wantAgent.getWantAgent({
        wants: [{ bundleName: host.abilityInfo.bundleName, abilityName: host.abilityInfo.name }],
        actionType: wantAgent.OperationType.START_ABILITY, requestCode: 0,
        actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
      });
      if (this.disposed) { return; }
      await session.setLaunchAbility(agent);
      await session.activate();
      if (this.disposed) { return; }
      this.agent = agent;
      tasks.on('continuousTaskCancel', this.cancelled);
      if (!this.artVersion) { this.updateArtwork(cover); }
      console.info('Lili session active');
      this.sync(true);
    } catch (e) {
      console.warn('Lili session failed ' + (e as Error).message);
      this.unavailable = true;
      if (!this.disposed) {
        if (this.background) { this.allow(false); this.denied(); }
        this.player.notify('系统媒体控制暂不可用');
      }
    }
  }

  private artVersion: number = 0;
  async updateArtwork(cover: string): Promise<void> {
    const version = ++this.artVersion;
    this.artwork?.release().catch(() => {});
    this.artwork = undefined;
    try {
      const bytes = await coverBytes(cover);
      if (this.disposed) { return; }
      const source = image.createImageSource(bytes);
      try {
        const art = await source.createPixelMap();
        if (this.disposed || version !== this.artVersion) { await art.release(); return; }
        this.artwork = art;
        this.sync(true);
      } finally { await source.release(); }
    } catch (_) { console.warn('Lili media cover unavailable'); }
  }

  skip(direction: number): number {
    const offset = direction * 15000;
    const position = this.player.position;
    const target = Math.max(0, Math.min(this.player.duration, position + offset));
    if (target !== position) { this.player.seek(target); }
    return target - position;
  }

  private command(play: boolean): void {
    if (this.disposed) { return; }
    console.info('Lili media command play=' + play);
    this.player.setPlaying(play);
  }

  describe(cid: number, title: string, artist: string): void {
    this.metadata = { assetId: String(cid), title: title, artist: artist };
    this.lastState = '';
  }

  sync(force: boolean = false): void {
    if (this.disposed) { return; }
    const p = this.player;
    const key = String(p.playing) + ':' + p.duration + ':' + p.rate + ':' + p.ready;
    if (!force && this.lastState === key) { return; }
    this.lastState = key;
    const session = this.session;
    if (session && this.metadata) {
      this.metadata.duration = p.duration;
      if (this.artwork) { this.metadata.mediaImage = this.artwork; }
      session.setAVMetadata(this.metadata).catch(() => console.warn('Lili metadata unavailable'));
      session.setAVPlaybackState({
        state: p.playing ? avSession.PlaybackState.PLAYBACK_STATE_PLAY : avSession.PlaybackState.PLAYBACK_STATE_PAUSE,
        speed: p.rate, position: { elapsedTime: Math.floor(p.position), updateTime: Date.now() }
      }).catch(() => console.warn('Lili session state unavailable'));
    }
    if (this.mini && this.pip) {
      try {
        this.pip.updatePiPControlStatus(PiPWindow.PiPControlType.VIDEO_PLAY_PAUSE,
          p.playing ? PiPWindow.PiPControlStatus.PLAY : PiPWindow.PiPControlStatus.PAUSE);
      } catch (_) { console.warn('Lili pip status unavailable'); }
    }
    this.reconcile();
  }

  private async reconcile(): Promise<void> {
    if (this.working || !this.context || !this.agent) { return; }
    const need = !this.disposed && this.background && this.player.playing;
    if (need === (this.task !== undefined)) { return; }
    this.working = true;
    try {
      if (need) {
        const request = new tasks.ContinuousTaskRequest();
        request.backgroundTaskModes = [tasks.BackgroundTaskMode.MODE_AUDIO_PLAYBACK];
        request.backgroundTaskSubmodes = [tasks.BackgroundTaskSubmode.SUBMODE_NORMAL_NOTIFICATION];
        request.wantAgent = this.agent;
        const result = await tasks.startBackgroundRunning(this.context, request);
        this.task = result.continuousTaskId;
        if (this.task === undefined) { throw new Error('missing task id'); }
        console.info('Lili background started ' + this.task);
      } else if (this.task !== undefined) {
        const id = this.task;
        this.task = undefined;
        await tasks.stopBackgroundRunning(this.context, id);
        console.info('Lili background stopped ' + id);
      }
    } catch (e) {
      console.warn('Lili background failed ' + (e as Error).message);
      if (need && !this.disposed) { this.allow(false); this.denied(); }
    } finally {
      this.working = false;
      this.reconcile();
    }
  }

  allow(enabled: boolean): void {
    if (enabled && this.unavailable) { this.denied(); return; }
    this.background = enabled;
    this.visibility(this.visible);
    this.reconcile();
  }

  visibility(visible: boolean): void {
    this.visible = visible;
    this.player.setActive(this.canPlay());
    console.info('Lili visible=' + visible + ' background=' + this.background + ' pip=' + this.mini);
  }

  canPlay(): boolean { return !this.disposed && (this.visible || this.background || this.mini); }

  async enter(surface: XComponentController): Promise<void> {
    if (!this.context || this.mini || this.disposed) { return; }
    try {
      if (!PiPWindow.isPiPEnabled()) { throw new Error('unsupported'); }
      this.mini = true;
      if (!this.pip) {
        const controller = await PiPWindow.create({
          context: this.context, componentController: surface,
          templateType: PiPWindow.PiPTemplateType.VIDEO_PLAY,
          contentWidth: this.player.width || 16, contentHeight: this.player.height || 9,
          controlGroups: [PiPWindow.VideoPlayControlGroup.FAST_FORWARD_BACKWARD]
        });
        if (this.disposed) { return; }
        this.pip = controller;
        controller.on('stateChange', (state: PiPWindow.PiPState) => {
          if (this.disposed) { return; }
          console.info('Lili pip state=' + state);
          if (state === PiPWindow.PiPState.STARTED) { this.miniChanged(true); this.sync(true); }
          if (state === PiPWindow.PiPState.ABOUT_TO_RESTORE) { this.restoring = true; }
          if (state === PiPWindow.PiPState.STOPPED || state === PiPWindow.PiPState.ERROR) {
            this.mini = false;
            this.miniChanged(false);
            if (!this.restoring) { this.visibility(this.visible); }
            this.restoring = false;
          }
        });
        controller.on('controlEvent', (event: PiPWindow.ControlEventParam) => {
          if (event.controlType === PiPWindow.PiPControlType.VIDEO_PLAY_PAUSE) {
            this.command(event.status === PiPWindow.PiPControlStatus.PLAY);
          } else if (event.controlType === PiPWindow.PiPControlType.FAST_FORWARD) {
            this.skip(1);
          } else if (event.controlType === PiPWindow.PiPControlType.FAST_BACKWARD) {
            this.skip(-1);
          }
        });
      }
      await this.pip.startPiP();
    } catch (e) {
      this.mini = false;
      if (!this.disposed) {
        this.visibility(this.visible);
        this.player.notify('画中画不可用，请检查系统设置');
        console.warn('Lili pip failed ' + (e as Error).message);
      }
    }
  }

  closeMini(): void {
    if (this.mini) { this.pip?.stopPiP().catch(() => {}); }
  }

  dispose(): void {
    this.disposed = true;
    this.closeMini();
    this.reconcile();
    try {
      tasks.off('continuousTaskCancel', this.cancelled);
      this.pip?.off('controlEvent');
      this.pip?.off('stateChange');
    } catch (_) { console.warn('Lili system cleanup'); }
    this.session?.destroy().catch(() => {});
    this.artwork?.release().catch(() => {});
  }
}
