import { detailWidth, PANE_GAP, PLAYER_FOOTER } from '../ui/Responsive';
import { EpisodeWalk, collectionOrder, hasNeighbor } from './EpisodeOrder';
import { startup } from './Startup';
import { EDITOR_SHEET_HEIGHT, SHORT_SCROLL } from '../ui/ScrollNavigation';
import { SegmentSheet } from './SegmentSheet';
import { Clip, LABELS, Rules, SegmentRun } from './Segments';
import { SegmentService, readRules } from './SegmentService';
import { PlaybackControls } from './PlaybackControls';
import { Updates } from '../series/Updates';
import { FollowButton } from '../series/FollowButton';
import { EpisodeStrip } from './EpisodeStrip';
import { NavigationPage, VideoTarget } from '../ui/NavigationPage';
import { emptyEdges } from '../ui/SafeArea';
import { HuiTextDialog, HuiVideoPlayer, HuiVideoControlsTimer, HuiEdges, HuiSheet, HuiSheetHeader, HuiTheme, HuiSurface, HuiMaterial, HuiButton, AppButtonVariant, HuiChoiceChip } from 'harmony_ui';
import { CountAction, IconAction, RetryAction, SwitchControl } from '../ui/Appearance';
import { Toast } from 'toast_kit';
import { common } from '@kit.AbilityKit';
import { CaptionSheet } from './CaptionSheet';
import { Captions, CaptionStyle, readStyle, frameWidth, frameHeight } from './Captions';
import { PlayPlan, MODES } from './PlayPlan';
import { PlaySheet } from './PlaySheet';
import { SystemPlayer } from './SystemPlayer';
import { inRange } from '../series/Progress';
import { EntryItem } from '../personal/Library';
import { Recent } from '../personal/Recent';
import { later } from '../personal/Library';
import { Community } from '../social/Community';
import { Discussion } from '../social/Discussion';
import { ActionSheet } from '../social/ActionSheet';
import { Recommendations } from './Recommendations';
import { chapters, Point, publicLink, Suggestions } from './VideoDetails';
import { VideoShot } from './VideoShot';
import { copyLink, shareLink, shareFrame } from './ShareVideo';
import { detail, VideoUnavailable, CollectionItem, VideoInfo, Part, count, timeLabel, qualityLabel, QUALITIES, CODECS } from '../data/Bili';
import { Playback, RATES } from './Playback';
import { DanmakuSheet } from './DanmakuSheet';
import { Composer, DanmakuStyle, styleFrom, resetDisplay } from './Danmaku';
import { Barrage } from './Barrage';
import { PlayerWindow } from './PlayerWindow';

const PANEL_WIDTH: number = 350;

@Component
export struct WatchPage {
  @Prop clearance: number = 0;
  @Consume ui: HuiTheme;
  @Prop video: VideoInfo;
  @Prop insets: HuiEdges = emptyEdges();
  @State controlsHeight: number = 88;

  recent: Recent = new Recent();
  resume: number = 0;
  resumeCid: number = 0;
  navigate: (target: VideoTarget, fromCid: number, ms: number) => void = () => {};
  @State suggestions: Suggestions = new Suggestions();
  @ObjectLink updates: Updates;
  invalidate: () => void = () => {};
  @State private segments: SegmentService = new SegmentService();
  @State private markers: Clip[] = [];
  @State private manualClip: Clip | undefined = undefined;
  private segmentRun: SegmentRun = new SegmentRun();
  private rules: Rules = new Rules();
  private clipDuration: number = 0;

  private updateClips(): void {
    this.clipDuration = this.player.duration;
    this.segmentRun.configure(this.segments.rows, this.clipDuration, this.rules);
    this.markers = this.segmentRun.visible;
    this.manualClip = undefined;
    this.player.segmentMute(false);
  }

  private loadClips(retry: boolean = false): void {
    const part = this.video.parts[this.part];
    this.segments.clear();
    this.updateClips();
    if (!this.rules.enabled || this.video.seasonId || part?.epId || !this.currentCid()) { return; }
    const run = this.segmentRun;
    this.segments.load(part?.bvid || this.video.bvid, this.currentCid(), retry).then(() => {
      if (run === this.segmentRun && this.rules.enabled && this.segments.rows.length) { this.updateClips(); }
    });
  }

  private refreshRules(): void {
    const previous = this.rules;
    this.rules = readRules(this.recent, this.uid);
    if (previous.enabled !== this.rules.enabled) {
      this.segmentRun = new SegmentRun();
      this.loadClips();
    } else if (this.rules.enabled && (previous.minimum !== this.rules.minimum ||
      previous.modes.join() !== this.rules.modes.join())) { this.updateClips(); }
  }

  private checkClips(ms: number): void {
    if (!this.rules.enabled || !this.segments.rows.length || !this.player.ready || this.drag >= 0 ||
      this.player.preview || this.changing) { return; }
    if (this.clipDuration !== this.player.duration) { this.updateClips(); }
    const run = this.segmentRun;
    if (!this.player.playing) {
      this.manualClip = undefined;
      if (!this.markers.some((c: Clip) => c.action === 'mute' && c.contains(ms))) { this.player.segmentMute(false); }
      return;
    }
    const end = run.tick(ms);
    this.manualClip = end < 0 ? run.manual : undefined;
    this.player.segmentMute(end < 0 && run.muted);
    if (end >= 0) { this.player.seek(end, (success: boolean) => run.settle(success)); }
  }

  private applyClip(): void {
    const clip = this.manualClip;
    this.manualClip = undefined;
    if (!clip || !clip.contains(this.player.position)) { return; }
    if (clip.action === 'skip') { this.player.seek(clip.end); }
    else { this.segmentRun.silence(clip); this.player.segmentMute(true); }
  }

  @State points: Point[] = [];
  @State chapterError: boolean = false;
  @State queued: boolean = false;
  @State queueBusy: boolean = false;
  @Prop @Watch('resetSegments') uid: string = '';

  resetSegments(): void {
    this.rules = readRules(this.recent, this.uid);
    this.segmentRun = new SegmentRun();
    this.loadClips();
  }
  author: (uid: string, name: string) => void = () => {};
  login: () => void = () => {};
  @State social: Community = new Community();
  @Prop @Watch('visibilityChanged') active: boolean;
  @Link @Watch('modeChanged') fullscreen: boolean;
  page: NavigationPage = new NavigationPage();
  @Link @Watch('panelChanged') panel: string;
  backFromCaptions: () => boolean = () => false;
  // Keep the outgoing card's content mounted until HuiSheet finishes sliding out.
  @State sheetKind: string = '';
  panelChanged(): void {
    if (this.panel !== '截图预览' && this.previewUri) {
      this.previewUri = '';
      this.shot.endPreview();
    }
    if (this.panel) {
      if (this.panel !== '简介' && this.panel !== '截图预览') { this.sheetKind = this.panel; }
      this.cancelGesture();
    } else { this.reveal(); }
  }
  savePosition: (cid: number, ms: number) => void = () => {};
  @State shot: VideoShot = new VideoShot();
  @State thumbnail: boolean = false;
  @State previewUri: string = '';
  @State player: Playback = new Playback();
  @State dm: DanmakuStyle = new DanmakuStyle();
  @State composer: Composer = new Composer();
  private saveTimer: number = -1;
  @State showDanmaku: boolean = true;
  @State status: string = '';
  @State drag: number = -1;
  @State captions: Captions = new Captions();
  @State look: CaptionStyle = new CaptionStyle();
  @State @Watch('ratioChanged') ratio: number = 0;
  private captionTimer: number = -1;
  @State mini: boolean = false;
  @State plan: PlayPlan = new PlayPlan();
  @State @Watch('allowBackground') backgroundPlay: boolean = false;
  private system: SystemPlayer = new SystemPlayer(this.player);
  private sleepTimer: number = -1;
  @State skip: boolean = false;
  @State part: number = 0;
  @State hint: string = '';
  @State controls: boolean = true;
  private surface: XComponentController = new XComponentController();
  private barrage: Barrage = new Barrage();
  private displayWindow: PlayerWindow = new PlayerWindow();
  private timer: number = -1;
  private progressTimer: number = -1;
  private hintTimer: number = -1;
  @State locked: boolean = false;
  private wasPlaying: boolean = false;
  private hideTimer: HuiVideoControlsTimer = new HuiVideoControlsTimer();
  @State detailPane: number = 0;
  @State pageHeight: number = 0;
  @State widthVp: number = 360;
  @State heightVp: number = 202;
  private panKind: string = '';
  private initial: number = 0;

  private initialOpen: boolean = true;
  private resumeEnabled: boolean = true;

  aboutToAppear(): void {
    this.sheetKind = this.panel;
    this.shot.saved = () => { this.thumbnail = true; };
    this.shot.notify = (message: string) => this.feedback(message);
    this.player.animeMode = this.recent.option(this.uid, 'anime4k', [0, 1, 2], 0);
    this.player.preferred = this.recent.option(this.uid, 'codec', [0, 1, 2, 3], 0);
    this.player.defaults(this.recent.option(this.uid, 'quality', QUALITIES, 0), this.recent.option(this.uid, 'rate', RATES, 1));
    this.showDanmaku = this.recent.setting(this.uid, 'showDm', true);
    this.captions.autoSelect = this.recent.setting(this.uid, 'showSub', false);
    this.resumeEnabled = this.recent.setting(this.uid, 'resume', true);
    if (!this.resumeEnabled) { this.resume = 0; }
    else if (!this.video.seasonId && !this.resumeCid && !this.resume) {
      const saved = this.recent.read(this.uid).find((v: EntryItem) => v.id === this.video.bvid);
      if (saved && saved.progress > 0) {
        this.resume = saved.progress * 1000;
        this.resumeCid = saved.cid;
      }
    }
    const index = this.video.parts.findIndex((v: Part) => v.cid === this.resumeCid);
    if (index >= 0) { this.part = index; }
    else if (this.resumeCid && this.resumeCid !== this.video.cid) { this.resume = 0; }
    this.player.loading = (waiting: boolean) => startup.buffering(waiting);
    this.player.prime();
    this.page.blocksDismiss = () => this.panelLocked();
    this.page.unlockPlayer = () => {
      if (!this.locked) { return false; }
      this.setLock(false);
      return true;
    };
    this.order = collectionOrder(this.video);
    this.initSocial();
    this.displayWindow.attach(this.getUIContext());
    this.skip = this.recent.setting(this.uid, 'skip', false);
    this.plan.mode = this.recent.playbackMode(this.uid, !!this.video.seasonId);
    if (!this.multiple() && this.plan.mode !== 2) { this.plan.mode = 0; }
    this.player.durationChanged = () => {
      if (this.segments.rows.length && this.clipDuration !== this.player.duration) { this.updateClips(); }
    };
    this.player.confirmed = (ms: number) => this.checkClips(ms);
    this.player.paused = () => this.record();
    this.player.completed = () => {
      this.record(true);
      if (this.plan.endAfter || this.plan.expired()) {
        this.plan.schedule(0);
        this.finishTimer();
        return;
      }
      // Only the current video's parts are loaded. Count one more slot if another video follows.
      const following = this.order.indexOf(this.video.bvid) + 1 < this.order.length;
      const count = Math.max(1, this.video.parts.length) + (following ? 1 : 0);
      const next = this.plan.after(this.part, count, this.player.preview);
      if (!this.panelLocked() && this.system.canPlay() && next >= 0 && !this.changing) {
        this.panel = '';
        if (this.plan.mode === 2) { this.start(); }
        else { this.step(1, true); }
      } else { this.system.sync(true); }
    };
    this.player.unavailable = () => {
      const walk = this.automatic;
      if (!walk || this.plan.mode === 0 || this.plan.mode === 2) { return; }
      this.social.toast('已跳过失效或无权限的视频');
      this.advance(walk, true, () => this.step(1, true));
    };
    this.system.change = (delta: number) => this.step(delta);
    this.system.denied = () => {
      this.backgroundPlay = false;
      this.feedback('后台播放不可用');
    };
    this.player.changed = (force: boolean) => {
      if (this.player.ready || this.player.reconnecting) { this.automatic = undefined; }
      if (this.wasPlaying !== this.player.playing) {
        this.wasPlaying = this.player.playing;
        if (this.controls || !this.wasPlaying) { this.reveal(); }
      }
      this.system.sync(force);
    };
    const host = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.system.miniChanged = (active: boolean) => { this.cancelGesture(); this.mini = active; };
    this.system.attach(host, this.multiple(), this.video.pic);
    this.sleepTimer = setInterval(() => {
      if (this.plan.expired()) { this.finishTimer(); }
      if (!this.active && this.skip && this.player.playing && !this.player.preview) { this.skipCredits(); }
    }, 500);
    this.player.notify = (text: string) => this.feedback(text);
    this.captions.onChapters = (rows: Point[], failed: boolean) => {
      this.points = chapters(rows);
      this.chapterError = failed;
    };
    this.look = readStyle(this.recent.captionStyle(this.uid));
    this.dm = styleFrom(this.recent.danmaku(this.uid));
    this.barrage.configure(this.dm);
    this.barrage.status = (message: string) => { this.status = message; };
    this.progressTimer = setInterval(() => {
      if (this.player.playing) { this.record(); }
    }, this.video.seasonId ? 5000 : 15000);
    this.timer = setInterval(() => {
      if (this.active) {
        if (this.skip && this.player.playing && this.drag < 0 && !this.player.preview) { this.skipCredits(); }
        if (this.captions.primary.id || this.captions.secondary.id) {
          this.captions.tick(this.drag >= 0 ? this.drag : this.player.position);
        }
        this.barrage.render(this.currentCid(), this.player.position, this.player.playing,
          this.showDanmaku && !this.mini && this.player.ready, this.player.rate,
          this.controls && !this.locked ? (this.fullscreen ? this.insets.top + 46 : 38) : 0,
          this.controls && !this.locked ? this.controlsHeight : 0);
      }
    }, 32);
  }

  aboutToDisappear(): void {
    this.cancelSwitch();
    this.page.unlockPlayer = undefined;
    this.page.blocksDismiss = () => false;
    if (this.player.ready) { this.savePosition(this.currentCid(), this.player.position); }
    this.record();
    clearInterval(this.timer);
    clearInterval(this.progressTimer);
    this.hideTimer.cancel();
    clearTimeout(this.hintTimer);
    this.suggestions.dispose();
    this.captions.reset();
    if (this.captionTimer !== -1) { clearTimeout(this.captionTimer); this.saveCaptionStyle(); }
    this.composer.reset();
    if (this.saveTimer !== -1) { clearTimeout(this.saveTimer); this.saveStyle(); }
    this.social.dispose();
    this.displayWindow.dispose();
    this.barrage.reset();
    clearInterval(this.sleepTimer);
    this.system.dispose();
    this.player.changed = () => {};
    this.segments.clear();
    this.segmentRun = new SegmentRun();
    this.player.durationChanged = () => {};
    this.player.confirmed = () => {};
    this.shot.close();
    this.player.stop();
  }

  visibilityChanged(): void {
    if (!this.active) { this.displayWindow.restoreBack(); this.cancelGesture(); this.record(); }
    if (this.active) { this.refreshRules(); }
    this.system.visibility(this.active);
  }

  allowBackground(): void { this.system.allow(this.backgroundPlay); }

  private finishTimer(): void {
    this.cancelSwitch();
    this.record();
    this.player.sleep();
    this.system.closeMini();
    console.info('Lili sleep timer stopped ms=' + this.player.position);
    this.feedback('定时播放结束');
  }
  private skippedOp: boolean = false;
  private skippedEd: boolean = false;

  private skipCredits(): void {
    const marks = this.video.parts[this.part]?.skip;
    if (!marks) { return; }
    const pos = this.player.position;
    const duration = this.player.duration;
    if (!this.skippedOp && marks.op && inRange(marks.op, pos, duration)) {
      this.skippedOp = true;
      this.player.seek(marks.op.end * 1000);
      this.feedback('已跳过片头');
    } else if (!this.skippedEd && marks.ed && inRange(marks.ed, pos, duration)) {
      this.skippedEd = true;
      this.player.seek(Math.min(duration - 200, marks.ed.end * 1000));
      this.feedback('已跳过片尾');
    }
  }

  private record(done: boolean = false): void {
    if (!this.player.ready || this.player.position < 1000) { return; }
    this.recent.save(this.uid, this.video, this.currentCid(),
      !this.player.preview && (done || (this.player.duration > 0 && this.player.position >= this.player.duration - 1000)) ?
        -1 : Math.floor(this.player.position / 1000));
  }
  private async enqueue(): Promise<void> {
    if (!this.uid) { this.panel = '登录'; return; }
    if (this.queueBusy || this.queued) { return; }
    this.queueBusy = true;
    const video = this.video;
    try {
      await later(video.aid, true);
      if (this.video !== video) { return; }
      this.queued = true;
      this.social.toast('已加入稍后再看');
    } catch (e) { this.social.toast((e as Error).message); }
    finally { if (this.video === video) { this.queueBusy = false; } }
  }
  modeChanged(): void {
    this.locked = false;
    this.cancelGesture();
    this.displayWindow.setFull(this.fullscreen);
    this.reveal();
  }

  private currentCid(): number { return this.video.parts[this.part]?.cid ?? this.video.cid; }

  private saveStyle(): void {
    this.saveTimer = -1;
    this.recent.saveDanmaku(this.uid, JSON.stringify(this.dm));
  }

  private updateStyle(): void {
    this.barrage.configure(this.dm);
    clearTimeout(this.saveTimer);
    this.saveTimer = setTimeout(() => this.saveStyle(), 250);
  }

  ratioChanged(): void { this.player.setRatio(this.ratio); }

  private saveCaptionStyle(): void {
    this.captionTimer = -1;
    this.recent.saveCaptionStyle(this.uid, JSON.stringify(this.look));
  }

  private initSocial(): void {
    this.social.sheet = (name: string) => { this.panel = name; };
    this.social.toast = (message: string) => {
      Toast.showIn(this.getUIContext(), message);
    };
    if (!this.video.parts[0]?.epId) { this.social.init(this.video, this.uid); }
  }

  private order: string[] = [];
  private automatic?: EpisodeWalk;
  private generation: number = 0;
  @State changing: boolean = false;
  @State switchError: string = '';
  private retrySwitch: () => void = () => {};

  private multiple(): boolean {
    return this.order.length > 1 || this.video.parts.length > 1;
  }

  private canStep(delta: number): boolean {
    return !this.changing && (this.player.ready || !!this.player.error) &&
      hasNeighbor(this.order, this.video, this.part, delta, this.plan.mode === 3);
  }

  private cancelSwitch(): void {
    this.generation++;
    this.automatic = undefined;
    this.changing = false;
    this.switchError = '';
    this.retrySwitch = () => {};
  }

  private step(delta: number, auto: boolean = false): void {
    if (!this.canStep(delta)) { return; }
    const walk = new EpisodeWalk(this.order, this.video, this.part, delta, this.plan.mode === 3, detail);
    this.advance(walk, auto, () => this.step(delta, auto));
  }

  private async advance(walk: EpisodeWalk, auto: boolean, retry: () => void): Promise<void> {
    if (this.changing || this.panelLocked() || !this.system.canPlay()) { return; }
    this.cancelSwitch();
    const token = this.generation;
    this.changing = true;
    try {
      while (token === this.generation) {
        try {
          const target = await walk.next();
          if (token !== this.generation || !this.system.canPlay() || this.panelLocked()) { return; }
          if (this.plan.expired()) { this.finishTimer(); return; }
          if (!target) { this.system.sync(true); this.feedback('没有其他可播放的视频'); return; }
          if (!auto) { this.record(); }
          this.panel = '';
          if (target.video.bvid !== this.video.bvid) { this.replaceVideo(target.video); }
          this.part = target.part;
          this.page.cid = this.currentCid();
          this.page.ms = 0;
          this.automatic = auto && this.order.length > 1 ? walk : undefined;
          this.start();
          return;
        } catch (err) {
          if (token !== this.generation) { return; }
          if (this.plan.expired()) { this.finishTimer(); return; }
          if (!this.system.canPlay()) { return; }
          if (err instanceof VideoUnavailable && auto) {
            this.social.toast('已跳过失效或无权限的视频');
            continue;
          }
          this.retrySwitch = retry;
          this.switchError = err instanceof VideoUnavailable ? '视频不可用，点击重试' : '切集失败，点击重试';
          return;
        }
      }
    } finally {
      if (token === this.generation) { this.changing = false; }
    }
  }

  private pickCollection(item: CollectionItem): void {
    if (item.bvid === this.video.bvid) {
      this.visit({ bvid: item.bvid, cid: item.cid });
      return;
    }
    const walk = EpisodeWalk.selection(this.video, item, detail);
    this.advance(walk, false, () => this.pickCollection(item));
  }

  private replaceVideo(video: VideoInfo): void {
    video.collection = this.video.collection;
    video.collectionTitle = this.video.collectionTitle;
    this.page.video = video;
    this.page.target = { bvid: video.bvid, title: video.title, pic: video.pic };
    this.part = 0;
    this.video = video;
    this.system.updateArtwork(video.pic);
    this.queued = false;
    this.queueBusy = false;
    this.suggestions.dispose();
    this.suggestions = new Suggestions();
    if (!this.fullscreen) { this.suggestions.load(video.bvid); }
    this.social.dispose();
    this.social = new Community();
    this.initSocial();
  }

  private selectPart(index: number): void {
    if (this.changing) { return; }
    this.cancelSwitch();
    if (index === this.part || index < 0 || index >= this.video.parts.length) { return; }
    this.record();
    if (this.panel === '简介') { this.panel = ''; }
    this.part = index;
    this.start();
  }

  private start(): void {
    this.thumbnail = false;
    this.shot.reset();
    this.cancelGesture();
    this.reveal();
    this.composer.reset();
    clearTimeout(this.hintTimer);
    this.hint = '';
    this.status = '';
    this.barrage.reset();
    const episode = this.video.parts[this.part];
    this.points = [];
    this.chapterError = false;
    this.captions.reset(episode?.aid || this.video.aid, this.currentCid(), episode?.bvid || this.video.bvid);
    this.skippedOp = false;
    this.skippedEd = false;
    if (episode?.epId && this.resumeEnabled) {
      const saved = this.recent.episodes(this.uid, this.video.seasonId).find((e: EntryItem) => e.epId === episode.epId);
      this.resume = Math.max(0, saved?.progress ?? 0) * 1000;
    }
    this.system.describe(this.currentCid(), this.video.title, episode?.part || this.video.author || 'Lili');
    this.player.start(episode?.bvid || this.video.bvid, this.currentCid(), this.surface.getXComponentSurfaceId(),
      this.resume, episode?.epId, !this.initialOpen || this.recent.setting(this.uid, 'startPlay', true),
      this.initialOpen ? this.page.clicked : 0);
    this.resetSegments();
    this.page.clicked = 0;
    this.captions.discover();
    this.initialOpen = false;
    this.resume = 0;
  }

  private cancelGesture(): void {
    this.player.boost(false);
    this.drag = -1;
    this.panKind = '';
  }

  private setLock(value: boolean): void {
    this.cancelGesture();
    this.locked = value;
    this.reveal();
  }

  private reveal(): void {
    this.controls = true;
    this.hideTimer.schedule(4000,
      () => (this.player.playing || this.locked) && this.drag < 0 && !this.panel && !this.panKind,
      () => { this.controls = false; });
  }

  private feedback(message: string): void {
    clearTimeout(this.hintTimer);
    this.hint = message;
    this.hintTimer = setTimeout(() => { this.hint = ''; }, 1300);
  }

  private updatePan(event: GestureEvent): void {
    if (this.locked || !this.player.ready || this.panel || this.mini) { return; }
    if (!this.panKind) {
      if (Math.abs(event.offsetX) > Math.abs(event.offsetY)) {
        this.panKind = '进度';
        this.initial = this.player.position;
      } else if (event.fingerList[0].localX < this.widthVp / 2) {
        this.panKind = '亮度';
        this.initial = this.displayWindow.brightness;
      } else {
        this.panKind = '音量';
        this.initial = this.player.volume;
      }
    }
    if (this.panKind === '进度') {
      const change = event.offsetX / this.widthVp * Math.min(120000, this.player.duration);
      this.drag = Math.max(0, Math.min(this.player.duration, this.initial + change));
      this.feedback(timeLabel(this.drag / 1000) + ' / ' + timeLabel(this.player.duration / 1000));
    } else {
      const value = Math.max(0, Math.min(1, this.initial - event.offsetY / this.heightVp));
      if (this.panKind === '亮度') { this.displayWindow.adjust(value); }
      else { this.player.setVolume(value); }
      this.feedback(this.panKind + ' ' + Math.round(value * 100) + '%');
    }
  }

  private finishPan(): void {
    if (this.locked || this.panel || !this.panKind) { return; }
    if (this.drag >= 0) { this.player.seek(this.drag); }
    console.info('Lili gesture ' + this.hint);
    this.drag = -1;
    this.panKind = '';
    this.reveal();
  }

  private compose(): void {
    if (!this.player.ready) { this.feedback('请等待视频加载'); return; }
    this.composer.target(this.video.parts[this.part]?.aid || this.video.aid, this.currentCid(), this.player.position);
    this.panel = '发弹幕';
  }

  @Builder
  danmakuBar() {
    Row({ space: $r('app.float.hui_space_compact') }) {
      IconAction({ label: this.showDanmaku ? '关闭弹幕' : '开启弹幕', overVideo: this.fullscreen,
        selected: this.showDanmaku, glass: false, compact: true,
        symbol: this.showDanmaku ? $r('sys.symbol.barrage_on') : $r('sys.symbol.barrage_off'),
        run: () => { this.showDanmaku = !this.showDanmaku; } })
      Text('发个弹幕吧…').fontSize($r('app.float.hui_font_size_caption')).height($r('app.float.hui_size_32')).padding({ left: $r('app.float.hui_space_m'), right: $r('app.float.hui_space_m') })
        .fontColor(this.fullscreen ? Color.White : $r('app.color.secondary'))
        .backgroundColor(this.fullscreen ? $r('app.color.hui_overlay_input') : $r('app.color.subtle')).borderRadius($r('app.float.hui_radius_card'))
        .layoutWeight(1).maxLines(1).accessibilityRole(AccessibilityRoleType.BUTTON).onClick(() => this.compose())
      IconAction({ label: '弹幕设置', symbol: $r('sys.symbol.barrage_setting'), glass: false, compact: true,
        overVideo: this.fullscreen, run: () => { this.panel = '弹幕设置'; } })
    }.height($r('app.float.hui_control_small')).padding({ left: $r('app.float.hui_space_dense'), right: $r('app.float.hui_space_dense') })
  }

  private captionPadding(): Padding {
    const preferred = this.heightVp * this.look.bottom / 100;
    if (!this.fullscreen) { return { bottom: this.controls ? Math.max(preferred, this.controlsHeight) : preferred }; }
    return { left: this.insets.left, right: this.insets.right,
      bottom: Math.max(preferred, this.insets.bottom, this.controls && !this.locked ? this.controlsHeight : 0) };
  }

  @Builder
  subtitle(content: () => string, secondary: boolean) {
    Text(content()).fontColor(this.look.color).fontSize(this.look.size - (secondary ? 2 : 0))
      .fontWeight(this.look.bold ? FontWeight.Bold : FontWeight.Medium)
      .textShadow({ radius: 2, color: Color.Black, offsetY: 1 }).textAlign(TextAlign.Center)
      .maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
  }

  @Builder
  capture() {
    if (this.player.canCapture && !this.changing) {
      Row() {
        SaveButton({ icon: SaveIconStyle.FULL_FILLED, buttonType: ButtonType.Circle })
          .width($r('app.float.hui_size_42')).height($r('app.float.hui_size_42'))
          .iconSize($r('app.float.hui_icon_size_small')).iconColor(Color.White).backgroundColor(Color.Black)
          .userCancelEvent(true)
          .onClick((_event: ClickEvent, result: SaveButtonOnClickResult) => {
            this.shot.save(this.getUIContext().getHostContext() as common.UIAbilityContext,
              this.surface.getXComponentSurfaceId(), result);
          })
      }.accessibilityGroup(true).accessibilityText('视频截图')
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) {
            this.reveal();
            this.shot.press(this.surface.getXComponentSurfaceId());
          } else if (event.type === TouchType.Cancel) { this.shot.cancel(); }
        })
    }
  }

  @Builder
  screen() {
    Stack() {
      HuiVideoPlayer({ surfaceKey: 'surface', controller: this.surface,
        frameWidth: frameWidth(this.ratio, this.widthVp, this.heightVp),
        frameHeight: frameHeight(this.ratio, this.widthVp, this.heightVp), onReady: () => this.start(),
        loading: !this.mini && !this.player.error && !this.player.reconnecting &&
          (!this.player.ready || (this.player.playing && this.player.buffering)),
        onPanStart: () => { this.panKind = ''; },
        onPan: (event: GestureEvent) => this.updatePan(event),
        onPanEnd: (cancelled: boolean) => {
          if (cancelled) { this.cancelGesture(); this.reveal(); } else { this.finishPan(); }
        },
        onHold: (active: boolean) => {
          if (!active || (this.fullscreen && !this.locked && !this.panel && !this.mini && this.active)) {
            this.player.boost(active);
          }
        },
        onToggle: () => {
          if (this.locked || this.panel || this.mini) { this.reveal(); return; }
          if (this.active && this.player.ready) { this.displayWindow.guardDoubleTap(); }
          this.player.toggle();
          this.reveal();
          this.feedback(this.player.playing ? '暂停' : '播放');
        },
        onTap: () => {
          if (this.controls) { this.controls = false; } else { this.reveal(); }
        } })
      Canvas(this.barrage.canvas).width('100%').height('100%').hitTestBehavior(HitTestMode.None)
      if (!this.mini && this.player.ready && (this.captions.first || this.captions.second)) {
        Column() {
          Blank()
          Column({ space: $r('app.float.hui_space_xxs') }) {
            if (this.captions.first) { this.subtitle(() => this.captions.first, false) }
            if (this.captions.second) { this.subtitle(() => this.captions.second, true) }
          }.constraintSize({ maxWidth: '94%' }).padding({ left: $r('app.float.hui_space_compact'), right: $r('app.float.hui_space_compact'), top: $r('app.float.hui_space_xxs'), bottom: $r('app.float.hui_space_xxs') })
            .borderRadius($r('app.float.hui_radius_badge')).backgroundColor('rgba(0,0,0,' + this.look.shade / 100 + ')')
        }.width('100%').height('100%').hitTestBehavior(HitTestMode.None)
          .padding(this.captionPadding())
      }
      if (this.mini) {
        HuiButton({ theme: this.ui, label: '画中画播放中 · 返回播放器',
          onTap: () => this.system.closeMini() })
      } else if (this.changing) {
        LoadingProgress().width($r('app.float.hui_size_32')).height($r('app.float.hui_size_32')).color(Color.White)
      } else if (this.switchError && !this.locked) {
        HuiButton({ theme: this.ui, label: this.switchError, onTap: () => this.retrySwitch() })
      } else if (this.player.error && !this.locked) {
        HuiButton({ theme: this.ui, label: this.player.error,
          onTap: () => { this.cancelSwitch(); this.player.manualRetry(); } })
      } else if (this.player.reconnecting) {
        Text(this.player.reconnecting).fontSize($r('app.float.hui_font_size_compact')).fontColor(Color.White).backgroundColor($r('app.color.hui_overlay_feedback'))
          .padding($r('app.float.hui_space_m')).borderRadius($r('app.float.hui_radius_media'))
      }
      if (!this.changing && !this.switchError && !this.locked && !this.player.playing && this.player.ready && !this.mini && this.controls) {
        IconAction({ label: '播放', symbol: $r('sys.symbol.play_fill'), overVideo: true, run: () => { this.reveal(); this.player.setPlaying(true); } })
          .backgroundColor($r('app.color.hui_overlay_controls')).borderRadius($r('app.float.hui_radius_round_22'))
          .attributeModifier(new HuiSurface(HuiMaterial.glassInteractive(this.ui.immersive, this.ui)))
      }
      if (this.player.boosting) {
        Text('2× 加速中').fontColor(Color.White).fontSize($r('app.float.hui_font_size_section')).backgroundColor($r('app.color.hui_overlay_speed'))
          .padding($r('app.float.hui_space_dense')).borderRadius($r('app.float.hui_radius_round_18')).hitTestBehavior(HitTestMode.None)
      } else if (this.manualClip && !this.locked && !this.mini && this.drag < 0 && !this.panel && this.player.playing) {
        HuiButton({ theme: this.ui, compact: true, onTap: () => this.applyClip(),
          label: (this.manualClip.action === 'mute' ? '静音' : '跳过') + LABELS[this.manualClip.kind] })
          .position({ right: this.insets.right + 12, top: '35%' })
      } else if (this.hint) {
        Text(this.hint).fontColor(Color.White).fontSize($r('app.float.hui_font_size_compact')).backgroundColor($r('app.color.hui_overlay_feedback'))
          .padding($r('app.float.hui_space_m')).borderRadius($r('app.float.hui_radius_media')).hitTestBehavior(HitTestMode.None)
      }
      if (this.fullscreen && this.controls && !this.mini) {
        Row() {
          Text(this.locked ? '解锁' : '锁定').fontSize($r('app.float.hui_font_size_caption')).fontColor(Color.White).height($r('app.float.hui_control_small')).width($r('app.float.hui_tap_target_size'))
            .textAlign(TextAlign.Center).backgroundColor($r('app.color.hui_overlay_hint')).borderRadius($r('app.float.hui_radius_round_22'))
            .accessibilityRole(AccessibilityRoleType.BUTTON).onClick(() => this.setLock(!this.locked))
          Blank().hitTestBehavior(HitTestMode.None)
        }.width('100%').padding({ left: this.insets.left + 12 }).hitTestBehavior(HitTestMode.Transparent)
      }
      if (this.controls && !this.locked && !this.mini) {
        PlaybackControls({ markers: this.markers, player: this.player, fullscreen: $fullscreen, panel: this.$panel, controlsHeight: $controlsHeight,
          insets: this.insets, drag: $drag, total: this.video.parts.length, multiple: this.multiple(),
          previousEnabled: this.canStep(-1), nextEnabled: this.canStep(1),
          title: this.video.parts.length > 1 ? (this.video.seasonId ? '' : 'P' + (this.part + 1) + '  ') +
            this.video.parts[this.part].part : this.video.title,
          reveal: () => this.reveal(), change: (delta: number) => this.step(delta),
          capture: () => { this.capture() }, barrageActions: () => { this.danmakuBar() } })
      }
      if (this.thumbnail && this.shot.uri && !this.mini && !this.locked && !this.panel) {
        Row() {
          Image(this.shot.uri).width($r('app.float.hui_size_80')).height($r('app.float.hui_size_54')).objectFit(ImageFit.Contain)
            .accessibilityText('预览已保存截图').onClick(() => {
              this.previewUri = this.shot.preview();
              this.panel = '截图预览';
            })
          IconAction({ label: '关闭缩略图', symbol: $r('sys.symbol.xmark'), overVideo: true,
            run: () => { this.thumbnail = false; } })
        }.backgroundColor($r('app.color.hui_overlay_feedback')).borderRadius($r('app.float.hui_radius_media'))
          .position({ x: this.insets.left + 12, y: '50%' }).translate({ y: '-50%' })
      }
    }.width('100%').height(this.fullscreen ? '100%' : undefined).aspectRatio(this.fullscreen ? undefined : 16 / 9)
      .constraintSize({ maxHeight: this.fullscreen ? '100%' :
        (this.pageHeight > 0 ? (this.detailPane ? this.pageHeight - PLAYER_FOOTER : this.pageHeight * 0.55) : '55%') })
      .backgroundColor(Color.Black).clip(true).onAreaChange((_old: Area, area: Area) => {
        this.widthVp = Math.max(1, Number(area.width));
        this.heightVp = Math.max(1, Number(area.height));
      })
  }

  @Builder
  choice(label: string, current: boolean, pick: () => void) {
    Row({ space: $r('app.float.hui_space_dense') }) {
      Text(label).fontSize($r('app.float.hui_font_size_compact')).fontColor(current ? this.ui.accent : $r('app.color.ink')).layoutWeight(1).maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      if (current) { SymbolGlyph($r('sys.symbol.checkmark')).fontSize($r('app.float.hui_icon_size_small')).fontColor([this.ui.accent]) }
    }.padding({ left: $r('app.float.hui_space_m'), right: $r('app.float.hui_space_m') }).height($r('app.float.hui_size_50')).width('100%').borderRadius($r('app.float.hui_radius_media'))
      .backgroundColor(current ? this.ui.tint : $r('app.color.surface'))
      .onClick(() => { this.panel = ''; pick(); this.reveal(); })
  }

  private initialRow(): number {
    if (this.panel === '选集') { return this.part; }
    if (this.panel === '视频合集') {
      return Math.max(0, this.video.collection.findIndex((item: CollectionItem) => item.bvid === this.video.bvid));
    }
    if (this.panel === '视频章节') {
      const time = this.player.position / 1000;
      return Math.max(0, this.points.findIndex((p: Point) => time >= p.from && time < p.to));
    }
    return 0;
  }

  private visit(target: VideoTarget): void {
    if (target.bvid === this.video.bvid) {
      const index = this.video.parts.findIndex((p: Part) => p.cid === target.cid);
      this.selectPart(index);
      return;
    }
    this.cancelSwitch();
    this.navigate(target, this.currentCid(), this.player.position);
  }

  private async share(copy: boolean): Promise<void> {
    const part = this.video.parts[this.part];
    const url = publicLink(this.video, part);
    try {
      if (copy) {
        await copyLink(url);
        this.social.toast('链接已复制');
      } else {
        const title = this.video.title + (part && (part.epId || this.video.parts.length > 1) ? ' · ' + part.part : '');
        await shareLink(this.getUIContext().getHostContext() as common.UIAbilityContext, title, url);
      }
    } catch (_) { this.social.toast(copy ? '复制失败，请重试' : '分享面板不可用，请复制链接'); }
  }

  @Builder
  links() {
    Row({ space: $r('app.float.hui_space_l') }) {
      if (!this.video.seasonId) {
        IconAction({ label: this.queued ? '已加入稍后再看' : '稍后再看',
          symbol: this.queued ? $r('sys.symbol.checkmark') : $r('sys.symbol.clock'),
          disabled: this.queued, selected: this.queued, busy: this.queueBusy, busyLabel: '正在加入稍后再看',
          run: () => this.enqueue() })
      }
      Blank()
      IconAction({ label: '分享', symbol: $r('sys.symbol.share'), run: () => this.share(false) })
      IconAction({ label: '复制链接', symbol: $r('sys.symbol.link'), run: () => this.share(true) })
    }.width('100%')
    if (this.video.collection.length || this.points.length || this.chapterError) {
      Row({ space: $r('app.float.hui_space_s') }) {
        if (this.video.collection.length) {
          Text('合集 · ' + this.video.collectionTitle + '  (' + this.video.collection.length + ')')
            .layoutWeight(1).fontColor(this.ui.accent).height($r('app.float.hui_control_compact')).fontSize($r('app.float.hui_font_size_section')).padding({ left: $r('app.float.hui_space_dense'), right: $r('app.float.hui_space_dense') })
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).backgroundColor(this.ui.tint).borderRadius($r('app.float.hui_radius_media'))
            .onClick(() => { this.panel = '视频合集'; })
        }
        if (this.points.length || this.chapterError) {
          if (this.chapterError && this.captions.discovering) {
            LoadingProgress().width($r('app.float.hui_size_24')).height($r('app.float.hui_size_24')).color(this.ui.accent)
          } else if (this.chapterError) {
            RetryAction({ message: '章节加载失败', label: '重试章节', run: () => this.captions.discover(true) })
              .layoutWeight(1)
          } else {
            Text('视频章节 · ' + this.points.length)
              .fontColor($r('app.color.secondary')).height($r('app.float.hui_control_compact')).fontSize($r('app.float.hui_font_size_section')).padding({ left: $r('app.float.hui_space_m'), right: $r('app.float.hui_space_m') })
              .backgroundColor($r('app.color.subtle')).borderRadius($r('app.float.hui_radius_media')).onClick(() => { this.panel = '视频章节'; })
          }
        }
      }.width('100%')
    }
  }

  @Builder
  picker() {
    Column() {
      HuiSheetHeader({ theme: this.ui, title: this.sheetKind === '视频合集' ? this.video.collectionTitle :
        this.sheetKind === '选集' ? '选集 · ' + this.video.parts.length : this.sheetKind,
        close: () => { this.panel = ''; this.reveal(); } })
      List({ initialIndex: this.initialRow() }) {
        if (this.sheetKind === '倍速') {
          ForEach(RATES, (rate: number) => {
            ListItem() { this.choice(rate + '×', this.player.rate === rate, () => this.player.setRate(rate)) }
          })
        } else if (this.sheetKind === '视频章节') {
          ForEach(this.points, (p: Point) => {
            ListItem() {
              this.choice(timeLabel(p.from) + '   ' + p.content,
                this.player.position >= p.from * 1000 && this.player.position < p.to * 1000, () => {
                  if (!this.player.ready) { this.feedback('请等待视频加载'); return; }
                  if (p.from * 1000 >= this.player.duration) { this.feedback('超出当前可播放范围'); return; }
                  this.player.seek(p.from * 1000);
                })
            }
          }, (p: Point) => String(p.from))
        } else if (this.sheetKind === '视频合集') {
          ForEach(this.video.collection, (item: CollectionItem, i: number) => {
            ListItem() {
              Column() {
                if (item.section && (i === 0 || this.video.collection[i - 1].section !== item.section)) {
                  Text(item.section).fontColor($r('app.color.secondary')).fontSize($r('app.float.hui_font_size_caption')).height($r('app.float.hui_size_32')).padding({ left: $r('app.float.hui_space_m') })
                }
                this.choice((i + 1) + '   ' + item.title, item.bvid === this.video.bvid &&
                  (!item.cid || item.cid === this.currentCid() || this.video.parts.length <= 1),
                  () => this.pickCollection(item))
              }.alignItems(HorizontalAlign.Start)
            }
          }, (item: CollectionItem) => item.bvid + ':' + item.cid)
        } else if (this.sheetKind === '选集') {
          ForEach(this.video.parts, (item: Part, index: number) => {
            ListItem() {
              this.choice((item.epId ? '' : 'P' + item.page + '   ') + item.part + '   ·   ' + timeLabel(item.duration), index === this.part, () => {
                this.selectPart(index);
              })
            }
          }, (item: Part) => String(item.epId || item.cid))
        } else {
          ListItem() {
            Column({ space: $r('app.float.hui_space_s') }) {
              Text('视频编码 · 当前 ' + CODECS[this.player.codec]).fontSize($r('app.float.hui_font_size_section')).fontColor($r('app.color.secondary'))
              Row({ space: $r('app.float.hui_space_compact') }) {
                ForEach(CODECS, (label: string, index: number) => {
                  HuiChoiceChip({ theme: this.ui, label: label, block: true, compact: true,
                    selected: this.player.preferred === index, disabled: !!index && !this.player.codecs.includes(index),
                    onPick: () => { this.panel = ''; this.player.selectCodec(index); this.reveal(); } }).layoutWeight(1)
                })
              }.width('100%')
              Text('仅显示当前可用画质，灰色编码受片源或设备限制').fontColor($r('app.color.secondary')).fontSize($r('app.float.hui_font_size_label'))
            }.width('100%').padding($r('app.float.hui_space_s')).alignItems(HorizontalAlign.Start)
          }
          ForEach(this.player.choices, (id: number) => {
            ListItem() { this.choice(qualityLabel(id), this.player.quality === id, () => this.player.selectQuality(id)) }
          })
        }
      }.scrollBar(BarState.Off).width('100%').layoutWeight(1)
        .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
    }.width('100%').height('100%').padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l'), bottom: $r('app.float.hui_space_m') })
  }

  private panelLocked(): boolean {
    if (this.panel === '发弹幕') { return this.composer.busy; }
    return (this.panel === '发表评论' || this.panel === '收藏到' || this.panel === '投币' ||
      this.panel === '取消关注') && this.social.writing;
  }

  private panelHeight(): Length {
    switch (this.panel) {
      case '画质': return Math.min(560, 190 + this.player.choices.length * 50);
      case '发弹幕':
      case '发表评论': return EDITOR_SHEET_HEIGHT;
      case '空降助手':
      case '字幕与画面': return 510;
      case '弹幕设置': return 480;
      case '登录':
      case '取消关注': return 238;
      case '投币': return 300;
      default: return 430;
    }
  }

  @Builder
  seriesHeading() {
    Row({ space: $r('app.float.hui_space_m') }) {
      Text(this.video.title).fontSize($r('app.float.hui_font_size_dialog')).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
        .layoutWeight(1).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      FollowButton({ video: this.video, updates: this.updates, uid: this.uid, login: this.login,
        invalidate: this.invalidate, failed: (message: string) => { if (message) { this.feedback(message); } } })
    }.width('100%')
    Text(this.video.parts[this.part].part).fontColor(this.ui.accent).maxLines(2).fontSize($r('app.float.hui_font_size_section'))
  }

  @Builder
  seriesInfo() {
    Scroll() {
      Column({ space: $r('app.float.hui_space_dense') }) {
        if (!this.detailPane) { this.seriesHeading() }
        EpisodeStrip({ parts: this.video.parts, current: this.part, select: (index: number) => this.selectPart(index),
          all: () => { this.panel = '选集'; } })
        Row() {
          Text('播放模式').fontSize($r('app.float.hui_font_size_compact')).fontColor($r('app.color.ink'))
          Blank()
          Text(MODES[this.plan.mode] + '  ›').fontColor(this.ui.accent).fontSize($r('app.float.hui_font_size_section'))
        }.width('100%').height($r('app.float.hui_size_42')).onClick(() => { this.panel = '播放设置'; })
        Row() {
          Text('跳过片头片尾').fontSize($r('app.float.hui_font_size_compact')).fontColor($r('app.color.ink'))
          Blank()
          SwitchControl({ label: '跳过片头片尾', checked: this.skip, change: (value: boolean) => {
            this.skip = value;
            this.recent.setSetting(this.uid, 'skip', value);
          } })
        }.width('100%').height($r('app.float.hui_size_42'))
        if (this.skip && !this.video.parts[this.part].skip?.op?.end && !this.video.parts[this.part].skip?.ed?.end) {
          Text('本集暂无片头片尾标记').fontSize($r('app.float.hui_font_size_label')).fontColor($r('app.color.secondary'))
        }
        if (this.video.description.trim()) {
          Divider().color($r('app.color.subtle'))
          Row() {
            Text('剧集简介').fontWeight(FontWeight.Bold).fontSize($r('app.float.hui_font_size_body')).fontColor($r('app.color.ink'))
            Blank()
            this.descriptionIcon()
          }.height($r('app.float.hui_control_compact')).width('100%')
            .accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
            .onClick(() => { this.panel = '简介'; })
          Text(this.video.description).fontSize($r('app.float.hui_font_size_section')).fontColor($r('app.color.secondary')).lineHeight($r('app.float.hui_line_height_compact'))
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        this.links()
      }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l'),
          top: $r('app.float.hui_space_l'), bottom: this.clearance })
    }.scrollBar(BarState.Off).layoutWeight(1).align(Alignment.Top)
      .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
  }

  @Builder
  descriptionIcon() {
    SymbolGlyph($r('sys.symbol.chevron_right')).fontSize($r('app.float.hui_font_size_body'))
      .fontColor([$r('app.color.secondary')]).accessibilityText('查看完整简介')
  }

  @Builder
  intro(wide: boolean) {
    Column({ space: $r('app.float.hui_space_dense') }) {
      if (wide || !this.detailPane) {
        Row({ space: $r('app.float.hui_space_dense') }) {
          Image(this.video.avatar).width($r('app.float.hui_choice_compact')).height($r('app.float.hui_choice_compact')).borderRadius($r('app.float.hui_radius_round_18'))
            .onClick(() => this.author(String(this.video.creator), this.video.author))
          Text(this.video.author).constraintSize({ minHeight: $r('app.float.hui_tap_target_size') }).onClick(() => this.author(String(this.video.creator), this.video.author)).fontSize($r('app.float.hui_font_size_compact')).fontColor(this.ui.accent).fontWeight(FontWeight.Medium)
            .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.uid !== String(this.video.creator)) {
            HuiButton({ theme: this.ui, label: this.social.followed ? '已关注' : '关注',
              compact: true, variant: this.social.followed ? AppButtonVariant.SECONDARY : AppButtonVariant.PRIMARY,
              disabled: this.social.writing, immersive: this.ui.immersive, onTap: () => this.social.follow() })
          }
        }
        Row({ space: $r('app.float.hui_space_dense') }) {
          Text(this.video.title).layoutWeight(1).fontSize($r('app.float.hui_font_size_title')).fontWeight(FontWeight.Bold).lineHeight($r('app.float.hui_line_height_title'))
            .fontColor($r('app.color.ink')).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          this.descriptionIcon()
        }.width('100%').accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
          .onClick(() => { this.panel = '简介'; })
        Text(count(this.video.views) + ' 播放    ' + count(this.video.comments) + ' 弹幕')
          .fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary'))
        Row({ space: $r('app.float.hui_space_s') }) {
          CountAction({ label: this.social.liked ? '取消点赞' : '点赞', count: count(this.social.likes),
            symbol: this.social.liked ? $r('sys.symbol.hand_thumbsup_fill') : $r('sys.symbol.hand_thumbsup'),
            active: this.social.liked, run: () => this.social.toggleLike() }).layoutWeight(1)
          CountAction({ label: this.social.donated ? '已投币' : '投币', count: count(this.social.coins),
            symbol: $r('sys.symbol.coins'), marked: this.social.donated > 0, active: this.social.donated > 0,
            run: () => this.social.openCoin() }).layoutWeight(1)
          CountAction({ label: this.social.favorite ? '管理收藏' : '收藏', count: count(this.social.favorites),
            symbol: this.social.favorite ? $r('sys.symbol.star_fill') : $r('sys.symbol.star'),
            active: this.social.favorite, run: () => this.social.openFolders() }).layoutWeight(1)
        }.width('100%').enabled(!this.social.writing)
      }
      if (!wide) { this.links() }
      if ((wide || !this.detailPane) && this.uid && !this.social.ready && !this.social.checking) {
        RetryAction({ message: '互动状态加载失败', run: () => this.social.check() })
      }
      if ((wide || !this.detailPane) && this.status && this.showDanmaku) {
        if (this.barrage.failed) {
          RetryAction({ message: this.status, label: '重试弹幕', run: () => { this.status = ''; this.barrage.reset(); } })
        } else {
          Text(this.status).fontSize($r('app.float.hui_font_size_label')).fontColor($r('app.color.secondary'))
        }
      }
      if (!wide && this.video.parts.length > 1) {
        Row() {
          Text('P' + (this.part + 1) + '  ' + this.video.parts[this.part].part).layoutWeight(1)
            .fontSize($r('app.float.hui_font_size_section')).fontColor(this.ui.accent).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text('共 ' + this.video.parts.length + ' 集').fontColor($r('app.color.secondary')).fontSize($r('app.float.hui_font_size_caption'))
        }.width('100%').backgroundColor(this.ui.tint).borderRadius($r('app.float.hui_radius_media')).padding($r('app.float.hui_space_m'))
          .onClick(() => { this.panel = '选集'; })
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding({ top: $r('app.float.hui_space_m') })
  }

  @Builder
  tab(label: string, comments: boolean) {
    Column({ space: $r('app.float.hui_space_xs') }) {
      Text(label).fontSize($r('app.float.hui_font_size_body')).fontWeight(FontWeight.Medium)
        .fontColor(this.social.showComments === comments ? this.ui.accent : $r('app.color.secondary'))
      Row().width($r('app.float.hui_size_24')).height($r('app.float.hui_indicator_height')).borderRadius($r('app.float.hui_radius_indicator'))
        .backgroundColor(this.social.showComments === comments ? this.ui.accent : Color.Transparent)
    }.height($r('app.float.hui_control_small')).justifyContent(FlexAlign.Center).accessibilityRole(AccessibilityRoleType.BUTTON)
      .onClick(() => {
        if (comments) { this.social.enterComments(); }
        else { this.social.showComments = false; }
      })
  }

  @Builder
  videoInfo() {
    Row({ space: $r('app.float.hui_space_xxl') }) {
      this.tab('简介', false)
      this.tab('评论  ' + count(this.social.total), true)
    }.width('100%').padding({ left: $r('app.float.hui_space_l') })
    Divider().color($r('app.color.subtle'))
    Stack() {
      Recommendations({ clearance: this.clearance, data: this.suggestions, bvid: this.video.bvid, open: (v: VideoInfo) => this.visit({ bvid: v.bvid, title: v.title, pic: v.pic }),
        intro: () => { this.intro(false) } }).visibility(this.social.showComments ? Visibility.None : Visibility.Visible)
      Discussion({ model: this.social }).padding({ bottom: this.insets.bottom }).visibility(this.social.showComments ? Visibility.Visible : Visibility.None)
    }.width('100%').layoutWeight(1)
  }

  build() {
    Stack() {
      // Keep one surface and one detail subtree while the container changes direction.
      Flex({ direction: this.detailPane && !this.fullscreen ? FlexDirection.Row : FlexDirection.Column }) {
        Column() {
          if (!this.fullscreen && (this.plan.remaining || this.plan.endAfter || this.player.preview)) {
            Text(this.plan.remaining ? timeLabel(this.plan.remaining) : this.plan.endAfter ? '播完关闭' : '试看')
              .fontColor($r('app.color.secondary')).fontSize($r('app.float.hui_font_size_caption'))
          }
          this.screen()
          if (!this.fullscreen) {
            this.danmakuBar()
            if (this.detailPane) {
              Scroll() {
                Column({ space: $r('app.float.hui_space_dense') }) {
                  if (this.video.seasonId) { this.seriesHeading() }
                  else { this.intro(true) }
                }.width('100%').alignItems(HorizontalAlign.Start)
                  .padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l'),
                    top: $r('app.float.hui_space_m'), bottom: this.clearance })
              }.width('100%').layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Off)
                .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
            }
          }
        }.width(this.detailPane && !this.fullscreen ? 'calc(100% - ' + (this.detailPane + PANE_GAP) + 'vp)' : '100%')
          .height(this.fullscreen || this.detailPane ? '100%' : undefined).flexShrink(0)
        Column() {
          if (this.video.seasonId) { this.seriesInfo() }
          else { this.videoInfo() }
        }.width(this.detailPane ? this.detailPane : '100%').height(this.detailPane ? '100%' : undefined)
          .margin({ left: this.detailPane ? PANE_GAP : 0 }).flexGrow(this.detailPane ? 0 : 1)
          .flexBasis(this.detailPane ? this.detailPane : 0).visibility(this.fullscreen ? Visibility.None : Visibility.Visible)
      }.width('100%').height('100%').backgroundColor(this.fullscreen ? Color.Black : $r('app.color.start'))
        .onSizeChange((_old: SizeOptions, size: SizeOptions) => {
          const ui = this.getUIContext();
          this.pageHeight = Number(size.height);
          this.detailPane = detailWidth(Number(size.width), this.pageHeight, ui.px2vp(ui.fp2px(16)) / 16);
        })
      if (this.panel === '截图预览') {
        Stack({ alignContent: Alignment.TopEnd }) {
          Image(this.previewUri).width('100%').height('100%').objectFit(ImageFit.Contain)
            .onClick(() => { this.panel = ''; })
          Row() {
            IconAction({ label: '分享截图', symbol: $r('sys.symbol.share'), overVideo: true,
              run: () => {
                shareFrame(this.getUIContext().getHostContext() as common.UIAbilityContext, this.previewUri)
                  .catch(() => this.social.toast('分享截图失败'));
              } })
            IconAction({ label: '关闭预览', symbol: $r('sys.symbol.xmark'), overVideo: true,
              run: () => { this.panel = ''; } })
          }.margin({ top: this.insets.top, right: this.insets.right })
        }.width('100%').height('100%').backgroundColor(Color.Black)
      }
      if (this.panel === '评论图片') {
        ActionSheet({ model: this.social, panel: this.$panel, login: this.login })
      }
      HuiTextDialog({ theme: this.ui, visible: this.panel === '简介',
        title: this.video.seasonId ? '剧集简介' : '视频简介', subtitle: this.video.title, text: this.video.description,
        onDismiss: () => { if (this.panel === '简介') { this.panel = ''; } } })
      HuiSheet({ theme: this.ui,
        keyboardMode: this.panel === '发弹幕' || this.panel === '发表评论' ?
          SheetKeyboardAvoidMode.RESIZE_ONLY : SheetKeyboardAvoidMode.TRANSLATE_AND_RESIZE,
        visible: !!this.panel && this.panel !== '截图预览' && this.panel !== '评论图片' && this.panel !== '简介', side: this.fullscreen, sideWidth: PANEL_WIDTH,
        floatingSide: true, sideInsets: this.insets, onBack: this.backFromCaptions,
        initialSize: this.panelHeight(), showClose: false, locked: this.panelLocked(),
        onDismiss: () => { this.panel = ''; } }) {
        Column() {
          if (this.sheetKind === '倍速' || this.sheetKind === '视频合集' || this.sheetKind === '视频章节' || this.sheetKind === '画质' || this.sheetKind === '选集') {
            this.picker()
          } else if (this.sheetKind === '字幕与画面') {
            CaptionSheet({ captions: this.captions, look: this.look, back: this.backFromCaptions,
              panel: this.$panel, ratio: $ratio, apply: () => {
                clearTimeout(this.captionTimer);
                this.captionTimer = setTimeout(() => this.saveCaptionStyle(), 250);
              }
            })
          } else if (this.sheetKind === '空降助手') {
            SegmentSheet({ panel: this.$panel, uid: this.uid, recent: this.recent, playback: true,
              status: this.segments.status, clips: this.markers, changed: () => this.refreshRules(),
              retry: () => this.loadClips(true), locate: (ms: number) => {
                this.segmentRun.inspect(ms);
                this.player.seek(ms);
              } })
          } else if (this.sheetKind === '播放设置') {
            PlaySheet({ community: !this.video.seasonId && !this.video.parts[this.part]?.epId, panel: this.$panel, plan: this.plan, backgroundPlay: $backgroundPlay,
              animeMode: this.player.animeMode, fallback: this.player.animeFallback,
              canChange: this.player.ready && !this.player.switchingAnime && !this.changing,
              selectAnime: (mode: number) => {
                if (!this.player.ready || this.player.switchingAnime || this.changing) { return; }
                this.recent.saveOption(this.uid, 'anime4k', mode);
                this.player.selectAnime(mode);
              },
              multiple: this.multiple(), choose: (mode: number) => {
                this.plan.mode = mode;
                this.recent.saveMode(this.uid, !!this.video.seasonId, mode);
              },
              pip: () => {
                if (!this.player.ready) { this.feedback('请等待视频加载'); return; }
                if (this.mini) { this.system.closeMini(); }
                else { this.system.enter(this.surface); }
              }
            })
          } else if (this.sheetKind === '发弹幕' || this.sheetKind === '弹幕设置') {
            DanmakuSheet({ model: this.dm, composer: this.composer, panel: this.$panel,
              title: this.sheetKind, inlineSend: this.fullscreen,
              uid: this.uid, login: () => { this.fullscreen = false; this.login(); },
              apply: () => this.updateStyle(),
              reset: () => {
                this.dm = resetDisplay(this.dm);
                this.updateStyle();
              },
              sent: () => {
                if (this.panel === '发弹幕') { this.panel = ''; }
                this.feedback('弹幕已发送');
              }
            })
          } else if (this.sheetKind && this.sheetKind !== '评论图片') {
            ActionSheet({ model: this.social, panel: this.$panel, login: this.login })
          }
        }.width('100%').height('100%')
      }
    }.width('100%').height('100%')
  }
}
