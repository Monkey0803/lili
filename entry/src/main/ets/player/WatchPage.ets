import { Timeline } from './Timeline';
import { TimelineThumbnail } from './TimelineOverlay';
import { accessibility } from '@kit.AccessibilityKit';
import { RestoreFrame } from '../ui/ListPositions';
import { SpeedFeedback } from './SpeedFeedback';
import { LevelFeedback } from './LevelFeedback';
import { GestureHint } from './GestureHint';
import { Motion, MotionStyle, NativeTransition, MotionPolicy, Tempo } from 'harmony_motion';
import { PHONE_ROTATION, PhoneRotation } from './PhoneRotation';
import { Pose, rotationMode } from './VideoRotation';
import { AVVolumePanel } from '@kit.AudioKit';
import { MediaVolumeGesture } from './MediaVolumeGesture';
import { SeriesInfo } from './SeriesInfo';
import { DanmakuBar } from './DanmakuBar';
import { WatchInfoTabs } from './WatchInfoTabs';
import { WatchInfo } from './WatchInfo';
import { WatchActions } from './WatchActions';
import { WatchPicker } from './WatchPicker';
import { resumePoint, watchProgress } from './WatchProgress';
import { pulse } from './GestureFeedback';
import { AspectChoice, HoldPath, Swipe, ratioKey, verticalZone, panPosition, panLevel } from './WatchGesture';
import { detailWidth, PANE_GAP, PLAYER_FOOTER } from '../ui/Responsive';
import { EpisodeWalk, collectionOrder, hasNeighbor } from './EpisodeOrder';
import { startup } from './Startup';
import { EDITOR_SHEET_HEIGHT, SHORT_SCROLL } from '../ui/ScrollNavigation';
import { SegmentSheet } from './SegmentSheet';
import { Clip, LABELS, Rules, SegmentRun, draftError, SegmentPreview } from './Segments';
import { SegmentService, readRules } from './SegmentService';
import { PlaybackControls } from './PlaybackControls';
import { Updates } from '../series/Updates';
import { FollowButton } from '../series/FollowButton';
import { VideoRoute, VideoTarget } from './VideoRoute';
import { emptyEdges } from '../ui/SafeArea';
import { HuiCustomDialog, HuiVideoPlayer, HuiVideoControlsTimer, HuiEdges, HuiSheet, HuiTheme, HuiSurface, HuiMaterial, HuiButton } from 'harmony_ui';
import { IconAction } from '../ui/Appearance';
import { Toast } from 'toast_kit';
import { common } from '@kit.AbilityKit';
import { CaptionSheet } from './CaptionSheet';
import { RATIOS, Captions, CaptionStyle, readStyle, frameWidth, frameHeight } from './Captions';
import { PlayPlan } from './PlayPlan';
import { PlaySheet } from './PlaySheet';
import { SystemPlayer } from './SystemPlayer';
import { inRange } from '../series/Progress';
import { EntryItem } from '../data/LibraryEntry';
import { Recent } from '../data/Recent';
import { later } from '../data/WatchLater';
import { Community } from '../social/Community';
import { Discussion } from '../social/Discussion';
import { ActionSheet } from '../social/ActionSheet';
import { Recommendations } from './Recommendations';
import { chapters, Point, publicLink, Suggestions } from './VideoDetails';
import { VideoShot } from './VideoShot';
import { copyLink, shareLink, shareFrame } from './ShareVideo';
import { Line, detail, VideoUnavailable, CollectionItem, VideoInfo, Part, count, timeLabel, QUALITIES } from '../data/Bili';
import { Playback, RATES, HOLD_RATES } from './Playback';
import { DanmakuSheet } from './DanmakuSheet';
import { Composer, DanmakuStyle, styleFrom, resetDisplay } from './Danmaku';
import { Barrage } from './Barrage';
import { PlayerWindow } from './PlayerWindow';

const PANEL_WIDTH: number = 350;

// Shared vertical distance in vp for a unit gain swipe.
const LEVEL_TRAVEL: number = 360;

@Component
export struct WatchPage {
  // Keep nested comments and recommendations on the plain theme without changing other routes.
  @Provide({ allowOverride: 'wallpaperVisible' }) wallpaperVisible: boolean = false;
  @Prop clearance: number = 0;
  @Prop portraitTop: number = 0;
  @Consume ui: HuiTheme;
  @Prop video: VideoInfo;
  @Prop insets: HuiEdges = emptyEdges();
  @State controlsHeight: number = 88;

  screenId: string = '';
  @State private viewport: number = 0;
  measured: (width: number) => void = () => {};
  @Prop cover: string = '';
  @Prop flying: boolean = false;
  @State private awaitingFrame: boolean = true;
  revealFrame: () => void = () => {};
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

  @State private clipPreview: SegmentPreview | undefined = undefined;

  private previewClip(clip?: Clip): void {
    if (!clip) { this.restoreClip(); return; }
    if (this.clipPreview || !this.player.ready || this.changing || this.player.preview ||
      draftError(clip, this.player.duration, this.segments.rows)) {
      this.social.toast('当前片段无法预览');
      return;
    }
    const preview = new SegmentPreview(this.currentCid(), this.player.position, this.player.playing, clip.end);
    this.clipPreview = preview;
    this.manualClip = undefined;
    this.player.segmentMute(false);
    this.player.seek(clip.start, (success: boolean) => {
      if (preview !== this.clipPreview || preview.restoring) { return; }
      if (success) { this.player.setPlaying(true); }
      else { this.clipPreview = undefined; this.social.toast('预览定位失败'); }
    });
  }

  private restoreClip(): void {
    const preview = this.clipPreview;
    if (!preview || preview.restoring) { return; }
    if (!this.player.ready || preview.cid !== this.currentCid() || this.changing) {
      this.clipPreview = undefined;
      return;
    }
    preview.restoring = true;
    this.player.setPlaying(false);
    this.segmentRun.inspect(preview.position);
    this.player.seek(preview.position, (success: boolean) => {
      if (preview !== this.clipPreview) { return; }
      this.clipPreview = undefined;
      if (success && preview.playing && this.active) { this.player.setPlaying(true); }
      if (!success) { this.social.toast('恢复原进度失败'); }
    });
  }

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
    if (this.clipPreview) {
      if (ms >= this.clipPreview.end) { this.restoreClip(); }
      return;
    }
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
    this.refreshRotation();
    this.rules = readRules(this.recent, this.uid);
    this.segmentRun = new SegmentRun();
    this.loadClips();
  }
  author: (uid: string, name: string) => void = () => {};
  login: () => void = () => {};
  @State social: Community = new Community();
  @Prop @Watch('visibilityChanged') active: boolean;
  @Link @Watch('modeChanged') fullscreen: boolean;
  @Link restoringPortrait: boolean;
  searchSelection: (term: string) => void = () => {};
  @State selectedDescription: string = '';
  page: VideoRoute = { clicked: 0, cid: 0, ms: 0, blocksDismiss: () => false };
  @Link @Watch('panelChanged') panel: string;
  backFromCaptions: () => boolean = () => false;
  // Keep the outgoing card's content mounted until HuiSheet finishes sliding out.
  @State sheetKind: string = '';
  panelChanged(): void {
    if (this.panel !== '空降助手') { this.restoreClip(); }
    if (this.panel !== '截图预览' && this.previewUri) {
      this.previewUri = '';
      this.shot.endPreview();
    }
    if (this.panel) {
      if (this.panel !== '简介' && this.panel !== '截图预览' && this.panel !== '评论图片') {
        this.sheetKind = this.panel;
      }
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
  @State ratio: number = 0;
  private captionTimer: number = -1;
  @State mini: boolean = false;
  @State plan: PlayPlan = new PlayPlan();
  @State @Watch('allowBackground') backgroundPlay: boolean = false;
  private system: SystemPlayer = new SystemPlayer(this.player);
  private sleepTimer: number = -1;
  @State skip: boolean = false;
  @State part: number = 0;
  @State hintLevel: number = -1;
  @State hint: string = '';
  @State controls: boolean = true;
  private surface: XComponentController = new XComponentController();
  private barrage: Barrage = new Barrage();
  private rotation = new PhoneRotation((pose: Pose) => this.applyPose(pose));
  private automaticPose?: Pose;
  private rotationReady: boolean = false;
  private displayWindow: PlayerWindow = new PlayerWindow();
  private timer: number = -1;
  private progressTimer: number = -1;
  private hintTimer: number = -1;
  @State locked: boolean = false;
  private wasPlaying: boolean = false;
  @State timeline: Timeline = new Timeline();
  @State quickMenu: string = '';
  private hideTimer: HuiVideoControlsTimer = new HuiVideoControlsTimer();
  @State detailPane: number = 0;
  @State pageHeight: number = 0;
  @State chromeProgress: number = 1;
  @State private awaitingLayout: boolean = false;
  private layoutRequest: number = 0;
  private fadingOut: boolean = false;
  private resizing: boolean = false;
  private heldScale: number = 1;
  @State private surfaceShort: number = 0;
  @State private surfaceLong: number = 0;
  private layoutMotion: NativeTransition = new NativeTransition();
  private restoreControls: boolean = false;
  @State private enteringLandscape: boolean = false;
  private restorePortrait: boolean = false;
  private chromeMotion: NativeTransition = new NativeTransition();
  private detailMotion: NativeTransition = new NativeTransition();
  @State private detailProgress: number = 1;
  private detailMounted: boolean = false;
  @State widthVp: number = 360;
  @State heightVp: number = 202;
  private mediaVolume: MediaVolumeGesture = new MediaVolumeGesture();
  @State volumePanelId: number = 0;
  @State requestedVolume: number | undefined = undefined;
  @State panKind: string = '';
  private verticalOffset: number = 0;
  private initial: number = 0;

  private initialOpen: boolean = true;
  private explicitStart: boolean = false;
  private resumeEnabled: boolean = true;

  aboutToAppear(): void {
    if (this.page.recommendations) {
      this.suggestions.rows = this.page.recommendations;
      this.suggestions.loaded = true;
      this.page.recommendations = undefined;
    }
    this.sheetKind = this.panel;
    this.mediaVolume.attach((level: number | undefined) => {
      // Updating a mounted AVVolumePanel with undefined or -1 can mute Bluetooth output.
      // Recreate the panel without a request when its last target becomes stale.
      if (level === undefined && this.requestedVolume !== undefined) { this.volumePanelId++; }
      this.requestedVolume = level;
    }, (text: string, percent?: number) => {
      if (this.active && !this.mini && !this.panel && !this.locked && !this.player.boosting &&
        (!this.panKind || this.panKind === '音量')) { this.feedback(text, percent); }
    });
    if (this.flying && !MotionPolicy.reduced) { this.detailProgress = 0; }
    this.shot.saved = () => { this.thumbnail = true; };
    this.shot.notify = (message: string) => this.feedback(message);
    if (this.recent.option(this.uid, 'playerBackend', [0, 1], 0) === 1) { this.surface = this.player.useMpv(); }
    this.player.cacheDir = this.getUIContext().getHostContext()?.cacheDir ?? '';
    this.player.animeMode = this.player.usingMpv ? 0 : this.recent.option(this.uid, 'anime4k', [0, 1, 2], 0);
    this.player.preferred = this.recent.option(this.uid, 'codec', [0, 1, 2, 3], 0);
    this.plan.qualities(this.recent.playbackQuality(this.uid, false, QUALITIES),
      this.recent.playbackQuality(this.uid, true, QUALITIES));
    this.player.networkQuality = (mobile: boolean) => this.plan.quality(mobile);
    this.player.holdRate = this.recent.option(this.uid, 'holdRate', HOLD_RATES, 2);
    this.player.defaults(this.plan.quality(false), this.recent.option(this.uid, 'rate', RATES, 1));
    this.showDanmaku = this.recent.setting(this.uid, 'showDm', true);
    this.captions.autoSelect = this.recent.setting(this.uid, 'showSub', false);
    this.resumeEnabled = this.recent.setting(this.uid, 'resume', true);
    const point = resumePoint(this.video, this.resumeEnabled, this.resumeCid, this.resume,
      () => this.recent.read(this.uid), this.page.target?.explicitSeconds);
    this.explicitStart = this.page.target?.explicitSeconds !== undefined;
    if (this.page.target) { this.page.target.explicitSeconds = undefined; }
    this.part = point.part;
    this.resume = point.position;
    this.player.loading = (waiting: boolean) => startup.buffering(waiting);
    this.player.prime();
    this.page.blocksDismiss = () => this.panelLocked();
    this.page.unlockPlayer = () => {
      if (!this.locked) { return false; }
      this.setLock(false);
      return true;
    };
    const laterOrder = this.page.target?.laterOrder;
    this.order = laterOrder?.includes(this.video.bvid) ? laterOrder : collectionOrder(this.video);
    this.initSocial();
    this.displayWindow.onRotationFailed = () => {
      if (this.enteringLandscape && this.fullscreen) { this.fullscreen = false; }
      else if (this.restoringPortrait) { this.resetChrome(); }
    };
    this.displayWindow.attach(this.getUIContext());
    this.skip = this.recent.setting(this.uid, 'skip', false);
    this.plan.mode = laterOrder?.length ? 1 : this.recent.playbackMode(this.uid, !!this.video.seasonId);
    if (!this.multiple() && this.plan.mode !== 2) { this.plan.mode = 0; }
    this.player.frameShown = () => {
      this.awaitingFrame = false;
      this.revealFrame();
    };
    this.player.durationChanged = () => {
      if (this.segments.rows.length && this.clipDuration !== this.player.duration) { this.updateClips(); }
    };
    this.player.confirmed = (ms: number) => this.checkClips(ms);
    this.player.paused = () => this.record();
    this.player.completed = () => {
      if (this.clipPreview) { this.restoreClip(); return; }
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
      if (this.interacting && (!this.player.ready || (!this.panKind && !this.player.boosting))) { this.cancelGesture(); }
      this.syncKeepAwake();
      if (!this.player.ready && this.quickMenu) { this.quickMenu = ''; }
      if (this.player.ready || this.player.reconnecting) { this.automatic = undefined; }
      if (this.wasPlaying !== this.player.playing) {
        this.wasPlaying = this.player.playing;
        if (this.controls || !this.wasPlaying) { this.reveal(); }
      }
      this.system.sync(force);
    };
    const host = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.system.miniChanged = (active: boolean) => {
      this.cancelGesture();
      this.mini = active;
      this.syncKeepAwake();
      if (active) { this.resetChrome(); }
      else if (this.active && this.controls) { this.reveal(); }
      this.refreshRotation();
    };
    this.system.attach(host, this.multiple(), this.video.pic);
    this.rotationReady = true;
    this.refreshRotation();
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
    this.barrage.surface = () => this.surface.getXComponentSurfaceId();
    this.composer.posted = (line: Line) => this.barrage.sent(line);
    this.barrage.status = (message: string) => { this.status = message; };
    this.progressTimer = setInterval(() => {
      if (this.player.playing) { this.record(); }
    }, this.video.seasonId ? 5000 : 15000);
    this.timer = setInterval(() => {
      if (this.active) {
        if (this.player.ready && !this.player.preview && !this.clipPreview) {
          const part = this.video.parts[this.part];
          this.timeline.update(part?.aid || this.video.aid, this.currentCid(), part?.bvid || this.video.bvid,
            this.player.duration, this.player.position, this.player.playing && this.drag < 0, this.player.rate);
        }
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
    this.cancelGesture();
    this.detailMotion.cancel();
    this.resetChrome();
    this.rotationReady = false;
    this.rotation.stop();
    this.mediaVolume.detach();
    this.cancelSwitch();
    this.page.unlockPlayer = undefined;
    this.page.blocksDismiss = () => false;
    if (this.player.ready) { this.savePosition(this.currentCid(), this.clipPreview?.position ?? this.player.position); }
    this.record();
    this.clipPreview = undefined;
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
    this.player.frameShown = () => {};
    this.player.durationChanged = () => {};
    this.player.confirmed = () => {};
    this.shot.close();
    this.player.stop();
  }

  private syncKeepAwake(): void {
    this.displayWindow.keepAwake(this.active && !this.mini && this.player.playing && !this.player.audioOnly);
  }

  visibilityChanged(): void {
    this.syncKeepAwake();
    if (!this.active) { this.restoreClip(); this.resetChrome(); this.displayWindow.restoreBack(); this.cancelGesture(); this.record(); }
    if (this.active) {
      this.refreshRules();
      if (this.controls && !this.mini) { this.reveal(); }
    }
    this.system.visibility(this.active);
    this.refreshRotation();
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
    if (this.clipPreview) { return; }
    const player = this.player;
    const value = watchProgress(player.ready, player.position, player.duration, player.preview, done);
    if (value !== undefined) { this.recent.save(this.uid, this.video, this.currentCid(), value); }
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
      this.social.confirmVisible('已加入稍后再看', 'queue');
    } catch (e) { if (this.video === video) { this.social.toast((e as Error).message); } }
    finally { if (this.video === video) { this.queueBusy = false; } }
  }
  private refreshRotation(): void {
    if (!this.rotationReady || !this.active || this.mini || this.locked) {
      this.rotation.stop();
      return;
    }
    const host = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.rotation.start(host, rotationMode(this.recent, this.uid));
  }

  private resetChrome(): void {
    ++this.layoutRequest;
    this.layoutMotion.cancel();
    this.resizing = false;
    this.fadingOut = false;
    const interrupted = this.awaitingLayout;
    this.enteringLandscape = false;
    if (this.restoringPortrait) {
      this.restoringPortrait = false;
      this.updateDetailPane();
    }
    this.awaitingLayout = false;
    this.chromeMotion.cancel();
    this.chromeProgress = 1;
    if (interrupted && this.active && !this.mini && this.restoreControls) { this.reveal(); }
  }

  // Window orientation stays under DisplayWindow. Only sample the UI above the existing surface.
  private settleChrome(): void {
    if (!this.active || this.mini || MotionPolicy.reduced) { this.resetChrome(); return; }
    this.chromeMotion.run(this.getUIContext(), Motion.options(Tempo.Feedback), () => {
      this.chromeProgress = 1;
    });
  }

  // Window and player measurements may arrive in either order. On return,
  // ignore the temporary player constrained by the previous landscape height.
  private settleLayout(): void {
    if (!this.awaitingLayout || this.fadingOut || this.resizing || this.viewport <= 1 || this.pageHeight <= 1) { return; }
    if (this.enteringLandscape || this.restoringPortrait) { return; }
    const pane = !this.fullscreen && this.detailPane ? this.detailPane + PANE_GAP : 0;
    const available = this.viewport - pane;
    const height = this.fullscreen ? this.pageHeight :
      Math.min(available * 9 / 16, pane ? this.pageHeight - PLAYER_FOOTER : this.pageHeight * 0.55);
    if (Math.abs(this.heightVp - height) > 1 || Math.abs(this.widthVp - (this.fullscreen ? available : height * 16 / 9)) > 1) {
      return;
    }
    this.awaitingLayout = false;
    this.controls = this.restoreControls;
    if (this.controls) { this.reveal(); }
    this.settleChrome();
    console.info('Lili motion-angle full=' + this.fullscreen + ' area=' + this.widthVp + 'x' + this.heightVp +
      ' request=' + this.layoutRequest + ' controls=' + this.controls + ' surface=' + this.surface.getXComponentSurfaceId() +
      ' rect=' + JSON.stringify(this.surface.getXComponentSurfaceRect()));
  }

  private applyPose(pose: Pose): void {
    const full = pose !== 'portrait';
    if (full === this.fullscreen) {
      if (full) { this.displayWindow.rotate(pose === 'right'); }
      return;
    }
    this.automaticPose = pose;
    this.fullscreen = full;
  }

  modeChanged(): void {
    this.quickMenu = '';
    const pose = this.automaticPose;
    this.automaticPose = undefined;
    if (!pose) { this.rotation.manual(); }
    this.locked = false;
    this.cancelGesture();
    if (this.stableFrame()) {
      this.heldScale = Math.min(this.widthVp / this.player.width, this.heightVp / this.player.height) / this.sourceScale();
    }
    const request = ++this.layoutRequest;
    this.layoutMotion.cancel();
    this.resizing = false;
    const portrait = this.viewport > 1 && this.viewport < this.pageHeight;
    if (this.fullscreen && !this.restoringPortrait) { this.restorePortrait = portrait; }
    this.enteringLandscape = this.fullscreen && portrait && PHONE_ROTATION;
    this.restoringPortrait = !this.fullscreen && this.restorePortrait && !portrait && PHONE_ROTATION;
    console.info('Lili rotation request=' + request + ' full=' + this.fullscreen +
      ' viewport=' + this.viewport + 'x' + this.pageHeight + ' controls=' + this.controls);
    if (!this.awaitingLayout) { this.restoreControls = this.controls; }
    this.hideTimer.cancel();
    this.awaitingLayout = true;
    this.chromeMotion.cancel();
    this.fadingOut = !MotionPolicy.reduced && this.chromeProgress > 0 && this.active && !this.mini;
    if (this.fadingOut) {
      this.chromeMotion.run(this.getUIContext(), Motion.options(Tempo.Feedback, MotionStyle.Quick), () => {
        this.chromeProgress = 0;
      }, () => {
        if (request !== this.layoutRequest) { return; }
        this.fadingOut = false;
        this.settleLayout();
      });
    } else { this.chromeProgress = 0; }
    this.displayWindow.setFull(this.fullscreen, pose === 'right');
    // A wide window may already have the requested dimensions.
    this.getUIContext().postFrameCallback(new RestoreFrame(() => {
      if (request === this.layoutRequest) { this.settleLayout(); }
    }));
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

  private applyAspect(base: number, fill: boolean): boolean {
    const mode = fill ? 1 : base;
    if (!this.player.setRatio(mode)) { return false; }
    this.aspect.base = base;
    this.aspect.fill = fill;
    this.ratio = mode;
    if (this.aspectKey) { this.recent.saveOption(this.uid, this.aspectKey, this.aspect.encoded()); }
    return true;
  }

  private saveCaptionStyle(): void {
    this.captionTimer = -1;
    this.recent.saveCaptionStyle(this.uid, JSON.stringify(this.look));
  }

  private visibleControls: Set<string> = new Set<string>();

  private resultVisibility(control: string, visible: boolean): void {
    if (visible) { this.visibleControls.add(control); }
    else { this.visibleControls.delete(control); }
  }

  private initSocial(): void {
    this.social.sheet = (name: string) => { this.panel = name; };
    this.social.confirmVisible = (message: string, control: string) => {
      if (!this.active || this.mini) { return; }
      try {
        if (this.visibleControls.has(control) && !this.fullscreen && !this.panel &&
          !accessibility.isScreenReaderOpenSync()) { return; }
      } catch (_) { /* Retain text feedback when accessibility is unavailable. */ }
      this.social.toast(message);
    };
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
    this.page.recommendationOffset = 0;
    this.page.video = video;
    this.page.target = { bvid: video.bvid, title: video.title, pic: video.pic, laterOrder: this.page.target?.laterOrder };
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
    this.restoreAspect();
    this.clipPreview = undefined;
    this.timeline = new Timeline();
    this.quickMenu = '';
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
    if (episode?.epId && this.resumeEnabled && !this.explicitStart) {
      const saved = this.recent.episodes(this.uid, this.video.seasonId).find((e: EntryItem) => e.epId === episode.epId);
      this.resume = Math.max(0, saved?.progress ?? 0) * 1000;
    }
    this.system.describe(this.currentCid(), this.video.title, episode?.part || this.video.author || 'Lili');
    if (!this.initialOpen) { this.awaitingFrame = false; }
    this.player.start(episode?.bvid || this.video.bvid, this.currentCid(), this.surface.getXComponentSurfaceId(),
      this.resume, episode?.epId, !this.initialOpen || this.recent.setting(this.uid, 'startPlay', true),
      this.initialOpen ? this.page.clicked : 0);
    this.resetSegments();
    this.page.clicked = 0;
    this.captions.discover();
    this.initialOpen = false;
    this.explicitStart = false;
    this.resume = 0;
  }

  private path: HoldPath = new HoldPath();
  private swipe: Swipe = new Swipe();
  private touchX: number = -1;
  private touchStart: number = 0;
  private touchTop: number = 0;
  private offsetX: number = 0;
  private multi: boolean = false;
  private distance: number = 0;
  private blocked: boolean = false;
  private previousControls: boolean = false;
  private interacting: boolean = false;
  private aspect: AspectChoice = new AspectChoice();
  private aspectKey: string = '';
  @State wheel: boolean = false;
  @State confirming: boolean = false;
  @State fine: boolean = false;
  @State levelSide: string = '';

  private hideForGesture(): void {
    if (this.interacting) { return; }
    this.interacting = true;
    this.previousControls = this.controls;
    this.hideTimer.cancel();
    this.controls = false;
    this.hint = '';
    clearTimeout(this.hintTimer);
  }

  private restoreAfterGesture(): void {
    if (!this.interacting) { return; }
    this.interacting = false;
    if (this.previousControls && !this.panel && !this.locked && this.active && !this.mini) { this.reveal(); }
  }

  private cancelGesture(): void {
    this.blocked = true;
    this.distance = 0;
    if (this.panKind || this.hintLevel >= 0) { this.hint = ''; }
    this.mediaVolume.reset();
    this.player.boost(false);
    this.drag = -1;
    this.panKind = '';
    this.wheel = false;
    this.confirming = false;
    this.levelSide = '';
    this.restoreAfterGesture();
  }

  private available(): boolean {
    return this.active && !this.locked && !this.panel && !this.mini && !this.changing &&
      !this.awaitingLayout && this.player.ready;
  }

  private unlockSpeed(): void {
    if (this.available() && this.player.unlockRate()) { pulse(); }
  }

  private beginHold(): void {
    if (!this.available() || this.blocked || this.multi || this.panKind) { return; }
    if (this.player.rateLocked) { this.unlockSpeed(); this.blocked = true; return; }
    this.player.boost(true);
    if (!this.player.boosting) { return; }
    this.hideForGesture();
    this.path.begin(this.touchStart, this.touchTop, RATES.indexOf(this.player.rate), this.heightVp);
    pulse();
    console.info('Lili gesture hold ' + this.player.rate);
  }

  private moveHold(point: TouchObject): void {
    this.path.move(point.windowX, point.windowY, RATES.length - 1);
    this.wheel = this.path.expanded;
    if (this.confirming !== this.path.confirm) {
      this.confirming = this.path.confirm;
      if (this.confirming) { pulse(); }
    }
    const next = RATES[this.path.index];
    if (this.player.rate !== next) {
      if (this.player.scrubRate(next)) { pulse(18); }
      else { this.path.index = RATES.indexOf(this.player.rate); }
    }
  }

  private restoreAspect(): void {
    this.aspectKey = ratioKey(this.video.bvid, this.video.seasonId, this.video.collectionId);
    this.aspect.restore(this.recent.option(this.uid, this.aspectKey, AspectChoice.values, 0));
    this.ratio = this.aspect.mode();
    this.player.setRatio(this.ratio);
  }

  private pinch(points: TouchObject[]): void {
    const distance = Math.hypot(points[0].windowX - points[1].windowX, points[0].windowY - points[1].windowY);
    if (!this.multi) {
      this.multi = true;
      this.cancelGesture();
      this.distance = distance;
      return;
    }
    if (!this.distance || !this.available() || this.player.audioOnly) { return; }
    const delta = distance - this.distance;
    if (Math.abs(delta) < 24) { return; }
    this.distance = 0;
    if (delta > 0 && this.ratio === 1) { return; }
    if (delta < 0 && this.ratio !== 1) { return; }
    const base = this.aspect.base === 1 ? 0 : this.aspect.base;
    if (!this.applyAspect(base, delta > 0)) { return; }
    this.feedback(RATIOS[this.ratio]);
    pulse();
  }

  // LongPress and Pan are exclusive in HuiVideoPlayer. Track the winning hold
  // through raw input so a system cancellation can never confirm a lock.
  private surfaceTouch(event: TouchEvent): void {
    const points = event.touches;
    if (event.type === TouchType.Cancel) { this.cancelGesture(); return; }
    if (event.type === TouchType.Down && points.length === 1) {
      this.multi = false;
      this.blocked = false;
      this.touchStart = points[0].windowX;
      this.touchTop = points[0].windowY;
      this.touchX = this.player.mirrored && !this.player.audioOnly ? this.widthVp - points[0].x : points[0].x;
      this.offsetX = 0;
      return;
    }
    if (points.length >= 2) { this.pinch(points); return; }
    if (this.multi || this.blocked) { return; }
    if (event.type === TouchType.Move && points.length === 1) {
      this.offsetX = points[0].windowX - this.touchStart;
      if (this.player.boosting) { this.moveHold(points[0]); }
    } else if (event.type === TouchType.Up && this.player.boosting) {
      const lock = this.confirming && this.available();
      this.player.finishBoost(lock);
      if (lock) { pulse(80); }
      console.info('Lili gesture release ' + this.player.rate + ' locked=' + this.player.rateLocked);
      this.wheel = false;
      this.confirming = false;
      this.restoreAfterGesture();
    }
  }

  private setLock(value: boolean): void {
    this.cancelGesture();
    this.locked = value;
    this.refreshRotation();
    this.reveal();
  }

  private reveal(): void {
    if (this.awaitingLayout) { return; }
    this.controls = true;
    this.hideTimer.schedule(4000,
      () => (this.player.playing || this.locked) && this.drag < 0 && !this.panel && !this.quickMenu && !this.panKind,
      () => { this.controls = false; });
  }

  private feedback(message: string, level: number = -1): void {
    this.hintLevel = level;
    clearTimeout(this.hintTimer);
    this.hint = message;
    if (!this.panKind || (level < 0 && this.panKind !== '进度')) {
      this.hintTimer = setTimeout(() => { this.hint = ''; }, 1300);
    }
  }

  private updatePan(event: GestureEvent): void {
    if (!this.available() || this.multi || this.blocked || this.player.boosting) { return; }
    if (!this.panKind) {
      const x = Math.abs(event.offsetX);
      const y = Math.abs(event.offsetY);
      if (Math.max(x, y) < Math.min(x, y) * 1.2) { return; }
      this.panKind = x > y ? '进度' : verticalZone(this.touchX, this.widthVp);
      if (!this.panKind) { this.blocked = true; return; }
      this.hideForGesture();
      this.hintLevel = -1;
      this.swipe = new Swipe();
      this.initial = this.player.position;
      if (this.panKind === '进度') { this.drag = this.initial; }
      else {
        this.levelSide = this.panKind;
        this.verticalOffset = 0;
        if (this.panKind === '亮度') { this.initial = this.displayWindow.brightness; }
        else { this.mediaVolume.begin(); }
      }
    }
    if (this.panKind === '进度') {
      const dx = this.swipe.delta(this.offsetX, event.velocityX);
      this.drag = panPosition(this.drag, dx, this.widthVp, this.player.duration);
      this.fine = this.swipe.fine;
      this.feedback(timeLabel(this.drag / 1000) + ' / ' + timeLabel(this.player.duration / 1000));
    } else {
      this.verticalOffset += this.swipe.delta(event.offsetY, event.velocityY);
      if (this.panKind === '亮度') {
        const value = panLevel(this.initial, this.verticalOffset, LEVEL_TRAVEL);
        this.verticalOffset = (this.initial - value) * LEVEL_TRAVEL;
        this.displayWindow.adjust(value);
        this.feedback('亮度 ' + Math.round(value * 100) + '%', Math.round(value * 100));
      } else { this.verticalOffset = this.mediaVolume.move(this.verticalOffset, LEVEL_TRAVEL); }
    }
  }

  private finishPan(): void {
    if (!this.panKind) { return; }
    if (!this.available() || this.multi) { this.cancelGesture(); return; }
    if (this.panKind === '进度') { this.player.seek(this.drag); }
    if (this.panKind === '音量') { this.mediaVolume.end(); }
    console.info('Lili gesture ' + this.hint);
    if (this.hintLevel >= 0 || this.panKind === '进度') { this.hint = ''; }
    this.drag = -1;
    this.panKind = '';
    this.restoreAfterGesture();
  }

  private compose(): void {
    if (!this.player.ready) { this.feedback('请等待视频加载'); return; }
    this.composer.target(this.video.parts[this.part]?.aid || this.video.aid, this.currentCid(), this.player.position);
    this.panel = '发弹幕';
  }

  private captionDragStart: number = 0;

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
      IconAction({ label: '视频截图', symbol: $r('sys.symbol.arrow_down_to_line'), overVideo: true,
        run: () => {
          this.shot.save(this.getUIContext().getHostContext() as common.UIAbilityContext,
            this.surface.getXComponentSurfaceId());
        } })
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) {
            this.reveal();
            this.shot.press(this.surface.getXComponentSurfaceId());
          } else if (event.type === TouchType.Cancel) { this.shot.cancel(); }
        })
    }
  }

  @Builder
  danmakuActions() {
    DanmakuBar({ showDanmaku: $showDanmaku, fullscreen: this.fullscreen, panel: this.$panel, compose: () => this.compose() })
  }

  private fullLayout(): boolean { return this.restoringPortrait || (this.fullscreen && !this.enteringLandscape); }

  private updateDetailPane(): void {
    const ui = this.getUIContext();
    this.detailPane = detailWidth(this.viewport, this.pageHeight, ui.px2vp(ui.fp2px(16)) / 16);
  }

  private updateViewport(width: number, height: number): void {
    if (width <= 1 || height <= 1) { return; }
    if (PHONE_ROTATION && !this.surfaceShort && !this.mini) {
      this.surfaceShort = Math.min(width, height);
      this.surfaceLong = Math.max(width, height + (width < height ? this.portraitTop : 0));
    }
    this.viewport = width;
    this.pageHeight = height;
    if (this.awaitingLayout) {
      console.info('Lili rotation viewport request=' + this.layoutRequest + ' size=' + width + 'x' + height);
    }
    const targetReached = width < height ? this.restoringPortrait : this.enteringLandscape;
    if (!targetReached) { return; }
    // Retarget only the live player when the window axes swap. Keep chrome hidden
    // until both the layout animation and the surface measurement have completed.
    const request = this.layoutRequest;
    this.resizing = true;
    this.layoutMotion.run(this.getUIContext(), Motion.options(Tempo.Panel, MotionStyle.Quick), () => {
      this.enteringLandscape = false;
      this.restoringPortrait = false;
    }, () => {
      if (request !== this.layoutRequest) { return; }
      this.resizing = false;
      this.settleLayout();
    });
  }

  // Fixed ratios need the target dimensions before the player's area callback.
  private frameBoxWidth(): number {
    return this.fullscreen && this.fullLayout() && this.viewport > 1 ? this.viewport : this.widthVp;
  }

  private frameBoxHeight(): number {
    return this.fullscreen && this.fullLayout() && this.pageHeight > 1 ? this.pageHeight : this.heightVp;
  }

  // Size the decoder output once per source. Only its display transform changes
  // during phone rotation, so a resize cannot expose an empty decoder buffer.
  private stableFrame(): boolean {
    return this.surfaceShort > 0 && !this.mini && this.ratio === 0 &&
      this.player.width > 0 && this.player.height > 0;
  }

  private sourceScale(): number {
    const wide = this.player.width >= this.player.height;
    return Math.min((wide ? this.surfaceLong : this.surfaceShort) / this.player.width,
      (wide ? this.surfaceShort : this.surfaceLong) / this.player.height);
  }

  private displayScale(): number {
    if (!this.stableFrame()) { return 1; }
    if (this.enteringLandscape || this.restoringPortrait) { return this.heldScale; }
    const portrait = this.awaitingLayout && !this.fullLayout() && !this.enteringLandscape &&
      !this.detailPane && this.viewport > 1 && this.viewport < this.pageHeight;
    const width = portrait ? this.viewport : this.frameBoxWidth();
    const height = portrait ? Math.min(width * 9 / 16, this.pageHeight * 0.55) : this.frameBoxHeight();
    return Math.min(width / this.player.width, height / this.player.height) / this.sourceScale();
  }

  private holdingCover(): boolean {
    return !!this.cover && this.awaitingFrame && !this.mini && !this.fullscreen;
  }

  @Builder
  screen() {
    Stack() {
      HuiVideoPlayer({ surfaceKey: 'surface', controller: this.surface,
        surfaceScale: this.displayScale(),
        scaleAnimation: this.awaitingLayout && this.stableFrame() && !MotionPolicy.reduced ?
          Motion.options(Tempo.Panel, MotionStyle.Quick) : undefined,
        frameWidth: this.stableFrame() ? this.player.width * this.sourceScale() :
          frameWidth(this.ratio, this.frameBoxWidth(), this.frameBoxHeight()),
        frameHeight: this.stableFrame() ? this.player.height * this.sourceScale() :
          frameHeight(this.ratio, this.frameBoxWidth(), this.frameBoxHeight()),
        onReady: () => this.start(),
        loading: !this.holdingCover() && !this.mini && !this.player.error && !this.player.reconnecting &&
          (!this.player.ready || (this.player.playing && this.player.buffering)),
        onPan: (event: GestureEvent) => this.updatePan(event),
        onPanEnd: (cancelled: boolean) => {
          if (cancelled) { if (this.panKind) { this.cancelGesture(); } }
          else { this.finishPan(); }
        },
        onHold: (active: boolean) => { if (active) { this.beginHold(); } },
        onToggle: () => {
          if (!this.available() || this.multi || this.blocked) { return; }
          this.displayWindow.guardDoubleTap();
          const resume = !this.player.playing;
          this.player.toggle();
          if (resume) {
            this.hideTimer.cancel();
            this.controls = false;
            this.feedback('▶');
          } else { this.hint = ''; this.reveal(); }
        },
        onTap: () => {
          if (this.multi || this.blocked) { return; }
          if (this.awaitingLayout) { this.resetChrome(); this.reveal(); return; }
          if (this.controls) { this.controls = false; } else { this.reveal(); }
        } }).scale({ x: this.player.mirrored && !this.player.audioOnly ? -1 : 1, y: 1 })
        .onTouch((event: TouchEvent) => this.surfaceTouch(event))
      if (this.player.audioOnly && this.player.ready) {
        Text('仅音频').fontColor(Color.White).fontSize($r('app.float.hui_font_size_section'))
          .position({ top: '25%', left: '50%' }).markAnchor({ x: '50%' }).hitTestBehavior(HitTestMode.None)
      }
      if (this.holdingCover()) {
        if (this.flying) {
          Row().width('100%').height('100%').backgroundColor($r('app.color.start'))
            .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
        }
        Image(this.cover).objectFit(ImageFit.Cover).width('100%').height('100%')
          .opacity(this.flying ? 0 : 1).hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
          .transition(TransitionEffect.asymmetric(TransitionEffect.IDENTITY, Motion.fade(MotionStyle.Quick)))
        if (!this.flying && !this.player.error && !this.player.reconnecting &&
          (!this.player.ready || this.player.playing) && !this.changing) {
          LoadingProgress().width($r('app.float.hui_size_32')).height($r('app.float.hui_size_32'))
            .color(Color.White).accessibilityText('正在加载视频').hitTestBehavior(HitTestMode.None)
            .transition(Motion.fade(MotionStyle.Quick))
        }
      }
      Canvas(this.barrage.canvas).width('100%').height('100%').hitTestBehavior(HitTestMode.None)
      if (!this.mini && this.player.ready && (this.captions.first || this.captions.second)) {
        Column() {
          Blank()
          Column({ space: $r('app.float.hui_space_xxs') }) {
            if (this.captions.first) { this.subtitle(() => this.captions.first, false) }
            if (this.captions.second) { this.subtitle(() => this.captions.second, true) }
          }.constraintSize({ maxWidth: '94%' }).padding({ left: $r('app.float.hui_space_compact'), right: $r('app.float.hui_space_compact'), top: $r('app.float.hui_space_xxs'), bottom: $r('app.float.hui_space_xxs') })
            .borderRadius($r('app.float.hui_radius_badge')).backgroundColor('rgba(0,0,0,' + this.look.shade / 100 + ')')
            .hitTestBehavior(this.locked || !!this.panel ? HitTestMode.None : HitTestMode.Default)
            .gesture(PanGesture({ direction: PanDirection.Vertical })
              .onActionStart(() => { this.captionDragStart = this.look.bottom; })
              .onActionUpdate((event: GestureEvent) => {
                if (this.heightVp > 0) {
                  this.look.bottom = Math.max(0, Math.min(50,
                    Math.round(this.captionDragStart - event.offsetY * 100 / this.heightVp)));
                }
              })
              .onActionCancel(() => { this.look.bottom = this.captionDragStart; })
              .onActionEnd(() => { clearTimeout(this.captionTimer); this.saveCaptionStyle(); }))
        }.width('100%').height('100%').hitTestBehavior(HitTestMode.Transparent)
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
        IconAction({ label: '播放', symbol: $r('sys.symbol.play_fill'), overVideo: true, run: () => { this.controls = false; this.player.setPlaying(true); } })
          .opacity(this.chromeProgress).hitTestBehavior(this.awaitingLayout ? HitTestMode.None : HitTestMode.Default)
          .backgroundColor($r('app.color.hui_overlay_controls')).borderRadius($r('app.float.hui_radius_round_22'))
          .attributeModifier(new HuiSurface(HuiMaterial.glassInteractive(this.ui.immersive, this.ui)))
      }
      if (this.drag >= 0 && !this.mini && !this.panKind) {
        TimelineThumbnail({ timeline: this.timeline, ms: this.drag }).translate({ y: -14 })
      }
      if ((this.player.boosting || this.player.rateLocked) && !this.locked && !this.mini && !this.panel &&
        !this.panKind && this.player.ready) {
        SpeedFeedback({ rate: this.player.rate, wheel: this.wheel, confirming: this.confirming,
          locked: this.player.rateLocked, heightVp: this.heightVp,
          top: (this.fullLayout() ? this.insets.top : 0) + (this.controls ? 44 : 4),
          unlock: () => this.unlockSpeed() })
      }
      if (this.panKind === '进度' && this.drag >= 0) {
        Column({ space: $r('app.float.hui_space_xs') }) {
          if (this.timeline.board.times.length && this.timeline.board.sheet(this.drag)) {
            TimelineThumbnail({ timeline: this.timeline, ms: this.drag })
          }
          GestureHint({ label: this.hint + '   ' + (this.drag >= this.initial ? '+' : '−') +
            Math.round(Math.abs(this.drag - this.initial) / 1000) + 's', fine: this.fine,
            positionMs: this.drag, durationMs: this.player.duration })
        }.hitTestBehavior(HitTestMode.None).transition(Motion.fade(MotionStyle.Quick))
      } else if (this.hint && this.hintLevel >= 0 && this.levelSide && !this.locked && !this.mini) {
        // Leave room for the system media panel on the right edge.
        LevelFeedback({ isBrightness: this.levelSide === '亮度', level: this.hintLevel,
          travel: Math.max(24, Math.min(104, this.heightVp - 100)) })
          .position({ x: this.levelSide === '亮度' ? this.insets.left + 38 :
            this.widthVp - this.insets.right - 86, y: '50%' }).markAnchor({ x: '50%', y: '50%' })
      } else if (this.hint === '▶' && !this.locked) {
        SymbolGlyph($r('sys.symbol.play_fill')).fontSize($r('app.float.hui_font_size_large')).fontColor([Color.White])
          .hitTestBehavior(HitTestMode.None).transition(Motion.fade(MotionStyle.Quick))
      } else if (this.manualClip && !this.locked && !this.mini && this.drag < 0 && !this.panel && this.player.playing) {
        HuiButton({ theme: this.ui, compact: true, onTap: () => this.applyClip(),
          label: (this.manualClip.action === 'mute' ? '静音' : '跳过') + LABELS[this.manualClip.kind] })
          .position({ right: this.insets.right + 12, top: '35%' })
      } else if (this.hint) {
        GestureHint({ label: this.hint, level: this.hintLevel })
      }
      if (this.controls && !this.locked && !this.mini) {
        PlaybackControls({ timeline: this.timeline, quickMenu: $quickMenu, markers: this.markers, player: this.player,
          fullscreen: this.fullLayout(), setFullscreen: (full: boolean) => { this.fullscreen = full; }, panel: this.$panel, controlsHeight: $controlsHeight,
          insets: this.insets, drag: $drag, total: this.video.parts.length, multiple: this.multiple(),
          previousEnabled: this.canStep(-1), nextEnabled: this.canStep(1),
          title: this.video.parts.length > 1 ? (this.video.seasonId ? '' : 'P' + (this.part + 1) + '  ') +
            this.video.parts[this.part].part : this.video.title,
          reveal: () => this.reveal(), change: (delta: number) => this.step(delta),
          capture: () => { this.capture() }, barrageActions: () => { this.danmakuActions() } })
          .hitTestBehavior(this.awaitingLayout ? HitTestMode.None : HitTestMode.Transparent)
          .opacity(this.chromeProgress).translate({ y: 6 * (1 - this.chromeProgress) })
      }
      if (this.fullLayout() && this.controls && !this.mini) {
        Text(this.locked ? '解锁' : '锁定').fontSize($r('app.float.hui_font_size_caption')).fontColor(Color.White).height($r('app.float.hui_control_small')).width($r('app.float.hui_tap_target_size'))
          .textAlign(TextAlign.Center).backgroundColor($r('app.color.hui_overlay_hint')).borderRadius($r('app.float.hui_radius_round_22'))
          .accessibilityRole(AccessibilityRoleType.BUTTON).onClick(() => this.setLock(!this.locked))
          .opacity(this.chromeProgress).hitTestBehavior(this.awaitingLayout ? HitTestMode.None : HitTestMode.Default)
          .position({ left: this.insets.left + 32, top: '50%' }).markAnchor({ y: '50%' })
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
          .transition(Motion.state())
          // Leave 12vp between the 48vp lock target and the preview, even as controls hide.
          .position({ x: this.insets.left + (this.fullscreen ? 92 : 12), y: '50%' }).translate({ y: '-50%' })
      }
    }.id(this.screenId)
      // Keep the live surface at its measured size until the phone window turns.
      .width(this.enteringLandscape || this.restoringPortrait ? this.widthVp : '100%')
      .height(this.enteringLandscape || this.restoringPortrait ? this.heightVp : (this.fullscreen ? '100%' : undefined))
      .aspectRatio(this.fullscreen || this.restoringPortrait ? undefined : 16 / 9)
      .constraintSize({ maxHeight: this.fullscreen || this.restoringPortrait ? '100%' :
        (this.pageHeight > 0 ? (this.detailPane ? this.pageHeight - PLAYER_FOOTER : this.pageHeight * 0.55) : '55%') })
      .backgroundColor(Color.Black).clip(true).onAreaChange((_old: Area, area: Area) => {
        this.widthVp = Math.max(1, Number(area.width));
        this.heightVp = Math.max(1, Number(area.height));
        if (this.viewport > 0) { this.measured(this.viewport - (this.detailPane ? this.detailPane + PANE_GAP : 0)); }
        this.settleLayout();
      })
  }

  private visit(target: VideoTarget): void {
    if (target.bvid === this.video.bvid) {
      const index = this.video.parts.findIndex((p: Part) => p.cid === target.cid);
      this.selectPart(index);
      return;
    }
    this.cancelSwitch();
    this.navigate(target, this.currentCid(), this.clipPreview?.position ?? this.player.position);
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

  private panelLocked(): boolean {
    if (this.panel === '发弹幕') { return this.composer.busy; }
    return (this.panel === '发表评论' || this.panel === '收藏到' || this.panel === '投币' ||
      this.panel === '取消关注') && this.social.writing;
  }

  private panelHeight(): Length {
    switch (this.panel) {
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
  links() {
    WatchActions({ season: !!this.video.seasonId, queued: this.queued, queueBusy: this.queueBusy,
      collectionSize: this.video.collection.length, collectionTitle: this.video.collectionTitle,
      chapterCount: this.points.length, chapterError: this.chapterError, captions: this.captions,
      queueVisible: (shown: boolean) => this.resultVisibility('queue', shown),
      panel: this.$panel, enqueue: () => this.enqueue(), share: (copy: boolean) => this.share(copy) })
  }

  @Builder
  intro(wide: boolean) {
    WatchInfo({ wide: wide, detailPane: this.detailPane, video: this.video, uid: this.uid, part: this.part,
      status: this.status, showDanmaku: this.showDanmaku, failed: this.barrage.failed, social: this.social,
      panel: this.$panel, author: this.author, retry: () => { this.status = ''; this.barrage.reset(); },
      visibleResult: (type: string, shown: boolean) => this.resultVisibility(type, shown),
      links: () => { this.links() } })
  }

  @Builder
  videoInfo() {
    WatchInfoTabs({ social: this.social })
    Divider().color($r('app.color.subtle'))
    Stack() {
      Recommendations({ clearance: this.clearance, data: this.suggestions, bvid: this.video.bvid, scope: this.screenId,
        savedOffset: this.page.recommendationOffset ?? 0, open: (v: VideoInfo, anchor: string, offset: number) => {
          this.page.recommendations = this.suggestions.rows;
          this.page.recommendationOffset = offset;
          this.visit({ bvid: v.bvid, anchor: anchor, title: v.title, pic: v.pic });
        },
        intro: () => { this.intro(false) } }).visibility(this.social.showComments ? Visibility.None : Visibility.Visible)
      Discussion({ model: this.social }).padding({ bottom: this.insets.bottom }).visibility(this.social.showComments ? Visibility.Visible : Visibility.None)
    }.width('100%').layoutWeight(1)
  }

  private enterDetails(): void {
    if (this.detailMounted) { return; }
    this.detailMounted = true;
    if (this.detailProgress === 1) { return; }
    const delay = MotionPolicy.time(Tempo.Stagger);
    this.detailMotion.run(this.getUIContext(), Motion.options(Tempo.Panel, MotionStyle.Quick, delay), () => {
      this.detailProgress = 1;
    });
  }

  build() {
    Stack() {
      // Keep one surface and one detail subtree while the container changes direction.
      Flex({ direction: this.detailPane && !this.fullLayout() ? FlexDirection.Row : FlexDirection.Column }) {
        Column() {
          if (!this.fullLayout() && (this.plan.remaining || this.plan.endAfter || this.player.preview)) {
            Text(this.plan.remaining ? timeLabel(this.plan.remaining) : this.plan.endAfter ? '播完关闭' : '试看')
              .fontColor($r('app.color.secondary')).fontSize($r('app.float.hui_font_size_caption'))
          }
          this.screen()
          if (!this.fullLayout()) {
            Column() { this.danmakuActions() }
              .width('100%').opacity(this.chromeProgress)
              .hitTestBehavior(this.awaitingLayout ? HitTestMode.None : HitTestMode.Default)
            if (this.detailPane && !this.enteringLandscape) {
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
        }.width(this.detailPane && !this.fullLayout() ? 'calc(100% - ' + (this.detailPane + PANE_GAP) + 'vp)' : '100%')
          .height(this.fullLayout() || this.detailPane ? '100%' : undefined).flexShrink(0)
        Column() {
          if (this.video.seasonId) {
            SeriesInfo({ video: this.video, detailPane: this.detailPane, part: this.part, mode: this.plan.mode,
              skip: this.skip, clearance: this.clearance, panel: this.$panel,
              selectPart: (index: number) => this.selectPart(index),
              changeSkip: (value: boolean) => {
                this.skip = value;
                this.recent.setSetting(this.uid, 'skip', value);
              },
              seriesHeading: () => { this.seriesHeading() }, links: () => { this.links() } })
          }
          else { this.videoInfo() }
        }.width(this.detailPane ? this.detailPane : '100%').height(this.detailPane ? '100%' : undefined)
          .margin({ left: this.detailPane ? PANE_GAP : 0 }).flexGrow(this.detailPane ? 0 : 1)
          .hitTestBehavior(this.awaitingLayout ? HitTestMode.None : HitTestMode.Default)
          .opacity(this.chromeProgress * (0.45 + 0.55 * this.detailProgress))
          .translate({ y: 8 * (1 - this.chromeProgress) + 6 * (1 - this.detailProgress) })
          .onAppear(() => this.enterDetails())
          .flexBasis(this.detailPane ? this.detailPane : 0).visibility(this.fullLayout() ? Visibility.None : Visibility.Visible)
      }.width('100%').height('100%').backgroundColor(this.fullLayout() ? Color.Black : $r('app.color.start'))
        .padding({ top: this.enteringLandscape ? this.portraitTop : 0 })
        .onSizeChange((_old: SizeOptions, size: SizeOptions) => {
          if (Number(size.width) <= 1 || Number(size.height) <= 1) { return; }
          this.updateViewport(Number(size.width), Number(size.height));
          // Do not rebuild the hidden portrait intro as a split pane during rotation.
          if (!this.fullLayout() || !this.restorePortrait) {
            this.updateDetailPane();
          }
          if (!this.detailPane) { this.measured(this.viewport); }
          this.settleLayout();
        })
      if (this.active && !this.mini) {
        // The extension captures touches even with HitTestMode.None. Keep its host at the edge.
        Stack() {
          ForEach([this.volumePanelId], (_id: number) => {
            AVVolumePanel({ volumeLevel: this.requestedVolume })
          }, (id: number) => id.toString())
        }.width('3%').height('10%').position({ x: 0, y: '45%' }).hitTestBehavior(HitTestMode.None)
      }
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
          .transition(Motion.fade(MotionStyle.Quick))
      }
      if (this.panel === '评论图片') {
        ActionSheet({ model: this.social, panel: this.$panel, login: this.login })
      }
      HuiCustomDialog({ theme: this.ui, visible: this.panel === '简介',
        title: this.video.seasonId ? '剧集简介' : '视频简介',
        onDismiss: () => { this.selectedDescription = ''; if (this.panel === '简介') { this.panel = ''; } } }) {
        Column({ space: $r('app.float.hui_space_m') }) {
          Text(this.video.title).width('100%').fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
          Scroll() {
            Text(this.video.description).width('100%').fontColor($r('app.color.secondary'))
              .copyOption(CopyOptions.LocalDevice).onTextSelectionChange((start: number, end: number) => {
                this.selectedDescription = start >= 0 && end > start ? this.video.description.slice(start, end).trim() : '';
              })
          }.constraintSize({ maxHeight: '60%' }).edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
          if (this.selectedDescription) {
            HuiButton({ theme: this.ui, label: '搜索选中文字', onTap: () => {
              const term = this.selectedDescription;
              this.selectedDescription = '';
              this.panel = '';
              this.searchSelection(term);
            } })
          }
        }.width('100%')
      }
      HuiSheet({ theme: this.ui,
        keyboardMode: this.panel === '发弹幕' || this.panel === '发表评论' ?
          SheetKeyboardAvoidMode.RESIZE_ONLY : SheetKeyboardAvoidMode.TRANSLATE_AND_RESIZE,
        visible: !!this.panel && this.panel !== '截图预览' && this.panel !== '评论图片' && this.panel !== '简介', side: this.fullscreen, sideWidth: PANEL_WIDTH,
        floatingSide: true, sideInsets: this.insets, onBack: this.backFromCaptions,
        initialSize: this.panelHeight(), showClose: false, locked: this.panelLocked(),
        onDismiss: () => {
          // A delayed native dismiss must not close a new dialog or image preview.
          if (this.panel === this.sheetKind) { this.panel = ''; }
        } }) {
        Column() {
          if (this.sheetKind === '视频合集' || this.sheetKind === '视频章节' || this.sheetKind === '选集') {
            WatchPicker({ player: this.player, video: this.video, points: this.points, part: this.part,
              sheetKind: this.sheetKind, cid: this.currentCid(), panel: this.$panel,
              feedback: (message: string) => this.feedback(message), reveal: () => this.reveal(),
              pickCollection: (item: CollectionItem) => this.pickCollection(item),
              selectPart: (index: number) => this.selectPart(index) })
          } else if (this.sheetKind === '字幕与画面') {
            CaptionSheet({ captions: this.captions, look: this.look, back: this.backFromCaptions,
              duration: this.player.duration, notify: (text: string) => this.social.toast(text),
              locate: (ms: number) => {
                if (!this.player.ready || this.changing) { this.social.toast('请等待视频加载'); return; }
                this.panel = '';
                this.segmentRun.inspect(ms);
                this.player.seek(ms);
              },
              panel: this.$panel, ratio: $ratio, chooseRatio: (mode: number) => { this.applyAspect(mode, false); }, apply: () => {
                clearTimeout(this.captionTimer);
                this.captionTimer = setTimeout(() => this.saveCaptionStyle(), 250);
              }
            })
          } else if (this.sheetKind === '空降助手') {
            SegmentSheet({ panel: this.$panel, uid: this.uid, recent: this.recent, playback: true,
              service: this.segments, cid: this.currentCid(), duration: this.player.preview ? 0 : this.player.duration,
              currentTimeMs: () => this.player.position, previewing: !!this.clipPreview,
              preview: (clip?: Clip) => this.previewClip(clip),
              status: this.segments.status, clips: this.markers, changed: () => this.refreshRules(),
              retry: () => this.loadClips(true), locate: (ms: number) => {
                this.segmentRun.inspect(ms);
                this.player.seek(ms);
              } })
          } else if (this.sheetKind === '播放设置') {
            PlaySheet({ player: this.player, recent: this.recent, uid: this.uid, rotationChanged: () => this.refreshRotation(),
              community: !this.video.seasonId && !this.video.parts[this.part]?.epId, panel: this.$panel, plan: this.plan, backgroundPlay: $backgroundPlay,
              animeMode: this.player.animeMode, fallback: this.player.animeFallback,
              canChange: this.player.ready && !this.player.switchingAnime && !this.changing,
              selectAnime: (mode: number) => {
                if (!this.player.ready || this.player.switchingAnime || this.changing) { return; }
                if (this.player.usingMpv) { this.feedback('Anime4K 仅支持 AVPlayer'); return; }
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
              page: this.barrage.page, cid: this.currentCid(),
              ensure: () => this.barrage.ensure(this.currentCid(), this.player.position),
              seek: (ms: number) => { this.panel = ''; this.player.seek(ms); },
              removed: (id: string) => this.barrage.remove(id),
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
