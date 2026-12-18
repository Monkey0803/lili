import { choiceMenu } from '../ui/Menu';
import { NavigationPage } from '../ui/NavigationPage';
import { emptyEdges } from '../ui/SafeArea';
import { HuiEdges, HuiMenu, HuiSheet, HuiSheetHeader, HuiTheme, HuiSlider, HuiSurface, HuiMaterial, HuiButton, AppButtonVariant, HuiChoiceChip } from '@yostar/harmony-ui';
import { CountAction, IconAction, RetryAction } from '../ui/Appearance';
import { Toast } from '@monkey0803/toast-kit';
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
import { copyLink, shareLink } from './ShareVideo';
import { CollectionItem, VideoInfo, Part, count, timeLabel, qualityLabel, QUALITIES, CODECS } from '../data/Bili';
import { Playback, RATES } from './Playback';
import { DanmakuSheet } from './DanmakuSheet';
import { Composer, DanmakuStyle, styleFrom, resetDisplay } from './Danmaku';
import { Barrage } from './Barrage';
import { PlayerWindow } from './PlayerWindow';

const PANEL_WIDTH: number = 350;

@Component
export struct WatchPage {
  @Consume ui: HuiTheme;
  @Prop video: VideoInfo;
  @Prop insets: HuiEdges = emptyEdges();
  @State controlsHeight: number = 88;

  recent: Recent = new Recent();
  resume: number = 0;
  resumeCid: number = 0;
  navigate: (id: string, cid: number, fromCid: number, ms: number) => void = () => {};
  @State suggestions: Suggestions = new Suggestions();
  @State relatedTab: boolean = false;
  @State points: Point[] = [];
  @State chapterError: boolean = false;
  @State queued: boolean = false;
  @State queueBusy: boolean = false;
  @Prop uid: string = '';
  author: (uid: string, name: string) => void = () => {};
  login: () => void = () => {};
  @State social: Community = new Community();
  @Prop @Watch('visibilityChanged') active: boolean;
  @Link @Watch('modeChanged') fullscreen: boolean;
  page: NavigationPage = new NavigationPage();
  @Link @Watch('panelChanged') panel: string;
  panelChanged(): void {
    if (this.fullscreen && !this.panel) { this.reveal(); }
  }
  savePosition: (cid: number, ms: number) => void = () => {};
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
  private rateMenuOpen: boolean = false;
  private hideTimer: number = -1;
  @State widthVp: number = 360;
  @State heightVp: number = 202;
  private panKind: string = '';
  private initial: number = 0;

  private initialOpen: boolean = true;
  private resumeEnabled: boolean = true;

  aboutToAppear(): void {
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
    this.page.blocksDismiss = () => this.panelLocked();
    this.social.sheet = (name: string) => { this.panel = name; };
    this.social.toast = (message: string) => {
      Toast.showIn(this.getUIContext(), message);
    };
    if (!this.video.parts[0]?.epId) { this.social.init(this.video, this.uid); }
    this.displayWindow.attach(this.getUIContext());
    this.skip = this.recent.setting(this.uid, 'skip', false);
    this.plan.mode = this.recent.playbackMode(this.uid, !!this.video.seasonId);
    if (this.video.parts.length <= 1 && this.plan.mode !== 2) { this.plan.mode = 0; }
    this.player.paused = () => this.record();
    this.player.completed = () => {
      this.record(true);
      const timed = this.plan.endAfter;
      const next = this.plan.after(this.part, this.video.parts.length, this.player.preview);
      if (timed) { this.finishTimer(); }
      else if (!this.panelLocked() && this.system.canPlay() && next >= 0) {
        this.panel = '';
        this.part = next;
        this.start();
      } else { this.system.sync(true); }
    };
    this.system.change = (delta: number) => {
      const target = this.part + delta;
      if (target < 0 || target >= this.video.parts.length || !this.system.canPlay()) { return; }
      this.record();
      this.part = target;
      this.start();
    };
    this.system.denied = () => {
      this.backgroundPlay = false;
      this.feedback('后台播放不可用');
    };
    this.player.changed = (force: boolean) => this.system.sync(force);
    const host = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.system.miniChanged = (active: boolean) => { this.mini = active; };
    this.system.attach(host, this.video.parts.length > 1, this.video.pic);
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
          this.showDanmaku && !this.mini && this.player.ready, this.player.rate);
      }
    }, 32);
  }

  aboutToDisappear(): void {
    this.rateMenuOpen = false;
    this.page.blocksDismiss = () => false;
    if (this.player.ready) { this.savePosition(this.currentCid(), this.player.position); }
    this.record();
    clearInterval(this.timer);
    clearInterval(this.progressTimer);
    clearTimeout(this.hideTimer);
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
    this.player.stop();
  }

  visibilityChanged(): void {
    if (!this.active) { this.record(); }
    this.system.visibility(this.active);
  }

  allowBackground(): void { this.system.allow(this.backgroundPlay); }

  private finishTimer(): void {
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
    try {
      await later(this.video.aid, true);
      this.queued = true;
      this.social.toast('已加入稍后再看');
    } catch (e) { this.social.toast((e as Error).message); }
    finally { this.queueBusy = false; }
  }
  modeChanged(): void {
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

  private start(): void {
    this.composer.reset();
    clearTimeout(this.hintTimer);
    this.hint = '';
    this.status = '';
    this.drag = -1;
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
      this.resume, episode?.epId, !this.initialOpen || this.recent.setting(this.uid, 'startPlay', true));
    this.captions.discover();
    this.initialOpen = false;
    this.resume = 0;
  }

  private reveal(): void {
    this.controls = true;
    clearTimeout(this.hideTimer);
    if (this.fullscreen && !this.rateMenuOpen) {
      this.hideTimer = setTimeout(() => {
        if (this.player.playing && this.drag < 0 && !this.panel) { this.controls = false; }
      }, 4000);
    }
  }

  private feedback(message: string): void {
    clearTimeout(this.hintTimer);
    this.hint = message;
    this.hintTimer = setTimeout(() => { this.hint = ''; }, 1300);
  }

  private updatePan(event: GestureEvent): void {
    if (!this.player.ready) { return; }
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
    if (this.drag >= 0) { this.player.seek(this.drag); }
    console.info('Lili gesture ' + this.hint);
    this.drag = -1;
    this.panKind = '';
    this.reveal();
  }

  @Builder
  rateMenu() {
    HuiMenu(choiceMenu(RATES.map((rate: number) => rate + '×'), RATES.indexOf(this.player.rate),
      (index: number) => {
        if (this.player.ready) { this.player.setRate(RATES[index]); }
      }).inWindow(this.getUIContext()), this.ui)
  }

  @Builder
  action(label: () => string, callback: () => void) {
    Text(label()).fontColor(Color.White).fontSize(13).fontWeight(FontWeight.Medium)
      .accessibilityRole(AccessibilityRoleType.BUTTON).height(40).padding({ left: 5, right: 5 }).onClick(() => { this.reveal(); callback(); })
  }

  @Builder
  timeBar() {
    Row({ space: 5 }) {
      IconAction({ label: this.player.playing ? '暂停' : '播放', overVideo: true,
        symbol: this.player.playing ? $r('sys.symbol.pause_fill') : $r('sys.symbol.play_fill'),
        run: () => { this.reveal(); this.player.toggle(); } })
      HuiSlider({ theme: this.ui, value: this.drag >= 0 ? this.drag : this.player.position, min: 0, max: Math.max(1, this.player.duration),
        config: { selectedColor: this.ui.accent, trackColor: '#858A99', blockColor: Color.White, immersive: this.ui.immersive },
        onChange: (value: number, mode: SliderChangeMode) => {
          if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
            this.drag = -1;
            this.player.seek(value);
            this.reveal();
          } else { this.drag = value; }
        } }).layoutWeight(1)
      Text(timeLabel((this.drag >= 0 ? this.drag : this.player.position) / 1000) + ' / ' +
        timeLabel(this.player.duration / 1000)).fontSize(11).fontColor(Color.White)
      IconAction({ label: this.fullscreen ? '退出全屏' : '全屏', overVideo: true,
        symbol: this.fullscreen ? $r('sys.symbol.arrow_down_right_and_arrow_up_left') : $r('sys.symbol.arrow_up_left_and_arrow_down_right'),
        run: () => { this.reveal(); this.fullscreen = !this.fullscreen; } })
    }.padding({ left: 10, right: 10 }).width('100%')
  }

  @Builder
  options() {
    Row() {
      IconAction({ label: this.showDanmaku ? '关闭弹幕' : '开启弹幕', overVideo: true, selected: this.showDanmaku,
        symbol: this.showDanmaku ? $r('sys.symbol.barrage_on') : $r('sys.symbol.barrage_off'),
        run: () => { this.reveal(); this.showDanmaku = !this.showDanmaku; } })
      this.action(() => '发弹幕', () => {
        if (!this.player.ready) { this.feedback('请等待视频加载'); return; }
        this.composer.target(this.video.parts[this.part]?.aid || this.video.aid, this.currentCid(), this.player.position);
        this.panel = '发弹幕';
      })
      IconAction({ label: '弹幕设置', symbol: $r('sys.symbol.barrage_setting'), overVideo: true,
        run: () => { this.reveal(); this.panel = '弹幕设置'; } })
      Blank()
      this.action(() => qualityLabel(this.player.quality), () => { if (this.player.ready) { this.panel = '画质'; } })
      Text(this.player.rate + '×').fontColor(Color.White).fontSize(13).fontWeight(FontWeight.Medium)
        .height(40).padding({ left: 5, right: 5 }).enabled(this.player.ready)
        .accessibilityText('倍速 ' + this.player.rate + '×').accessibilityRole(AccessibilityRoleType.BUTTON)
        .bindMenu(this.rateMenu(), {
          onWillAppear: () => { this.rateMenuOpen = true; clearTimeout(this.hideTimer); },
          onDidDisappear: () => {
            if (this.rateMenuOpen) { this.rateMenuOpen = false; this.reveal(); }
          }
        })
      if (this.video.parts.length > 1) {
        this.action(() => (this.video.parts[this.part]?.epId ? '选集 ' : '选集 P') + (this.part + 1), () => { this.panel = '选集'; })
      }
    }.padding({ left: 10, right: 10 }).width('100%')
  }

  private captionPadding(): Padding {
    const preferred = this.heightVp * this.look.bottom / 100;
    if (!this.fullscreen) { return { bottom: preferred }; }
    return { left: this.insets.left, right: this.insets.right,
      bottom: Math.max(preferred, this.insets.bottom, this.controls ? this.controlsHeight : 0) };
  }

  @Builder
  subtitle(content: () => string, secondary: boolean) {
    Text(content()).fontColor(this.look.color).fontSize(this.look.size - (secondary ? 2 : 0))
      .fontWeight(this.look.bold ? FontWeight.Bold : FontWeight.Medium)
      .textShadow({ radius: 2, color: Color.Black, offsetY: 1 }).textAlign(TextAlign.Center)
      .maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
  }

  @Builder
  screen() {
    Stack() {
      XComponent({ id: 'surface', type: XComponentType.SURFACE, controller: this.surface })
        .width(frameWidth(this.ratio, this.widthVp, this.heightVp))
        .height(frameHeight(this.ratio, this.widthVp, this.heightVp)).onLoad(() => this.start())
      Canvas(this.barrage.canvas).width('100%').height('100%').hitTestBehavior(HitTestMode.None)
      Row().width('100%').height('100%')
        .gesture(GestureGroup(GestureMode.Exclusive,
          PanGesture({ distance: 8 }).onActionStart(() => { this.panKind = ''; })
            .onActionUpdate((event: GestureEvent) => this.updatePan(event))
            .onActionEnd(() => this.finishPan()).onActionCancel(() => { this.drag = -1; this.panKind = ''; }),
          TapGesture({ count: 2 }).onAction(() => {
            this.player.toggle();
            this.reveal();
            this.feedback(this.player.playing ? '暂停' : '播放');
          }),
          TapGesture().onAction(() => {
            if (this.fullscreen && this.controls) { this.controls = false; } else { this.reveal(); }
          })
        ))
      if (!this.mini && this.player.ready && (this.captions.first || this.captions.second)) {
        Column() {
          Blank()
          Column({ space: 2 }) {
            if (this.captions.first) { this.subtitle(() => this.captions.first, false) }
            if (this.captions.second) { this.subtitle(() => this.captions.second, true) }
          }.constraintSize({ maxWidth: '94%' }).padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .borderRadius(4).backgroundColor('rgba(0,0,0,' + this.look.shade / 100 + ')')
        }.width('100%').height('100%').hitTestBehavior(HitTestMode.None)
          .padding(this.captionPadding())
      }
      if (this.mini) {
        HuiButton({ theme: this.ui, label: '画中画播放中 · 返回播放器',
          onTap: () => this.system.closeMini() })
      } else if (this.player.error) {
        HuiButton({ theme: this.ui, label: this.player.error,
          onTap: () => this.player.manualRetry() })
      } else if (this.player.reconnecting) {
        Text(this.player.reconnecting).fontSize(15).fontColor(Color.White).backgroundColor('#C020202A')
          .padding(12).borderRadius(10)
      } else if (!this.player.ready) {
        LoadingProgress().width(40).height(40).color(Color.White)
      }
      if (!this.player.playing && this.player.ready && !this.mini && this.controls) {
        IconAction({ label: '播放', symbol: $r('sys.symbol.play_fill'), overVideo: true, run: () => this.player.setPlaying(true) })
          .backgroundColor('#A0191D2A').borderRadius(22)
          .attributeModifier(new HuiSurface(HuiMaterial.glassInteractive(this.ui.immersive, this.ui)))
      }
      if (this.hint) {
        Text(this.hint).fontColor(Color.White).fontSize(15).backgroundColor('#C020202A')
          .padding(12).borderRadius(10).hitTestBehavior(HitTestMode.None)
      }
      if (this.fullscreen && this.controls && !this.mini) {
        Column() {
          Row({ space: 14 }) {
            IconAction({ label: '返回', symbol: $r('sys.symbol.chevron_left'), overVideo: true, run: () => { this.fullscreen = false; } })
            Text(this.video.parts.length > 1 ? (this.video.parts[this.part].epId ? '' : 'P' + (this.part + 1) + '  ') + this.video.parts[this.part].part : this.video.title)
              .fontSize(15).fontColor(Color.White).maxLines(1).layoutWeight(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            this.action(() => '字幕与画面', () => { this.panel = '字幕与画面'; })
            IconAction({ label: '播放设置', symbol: $r('sys.symbol.gearshape'), overVideo: true, run: () => { this.panel = '播放设置'; } })
          }.backgroundColor('#95000000').attributeModifier(new HuiSurface(HuiMaterial.glass(this.ui.immersive)))
            .padding({ top: this.insets.top, left: Math.max(28, this.insets.left),
              right: Math.max(28, this.insets.right) }).width('100%')
          Blank().hitTestBehavior(HitTestMode.None)
          Column() {
            this.timeBar()
            this.options()
          }.backgroundColor('#B512121A').attributeModifier(new HuiSurface(HuiMaterial.glass(this.ui.immersive)))
            .padding({ left: Math.max(20, this.insets.left), right: Math.max(20, this.insets.right),
              bottom: Math.max(6, this.insets.bottom) })
            .onAreaChange((_old: Area, area: Area) => {
              const height = Number(area.height);
              if (height > 0) { this.controlsHeight = height; }
            })
        }.height('100%').width('100%').hitTestBehavior(HitTestMode.Transparent)
      }
    }.width('100%').height(this.fullscreen ? '100%' : undefined).aspectRatio(this.fullscreen ? undefined : 16 / 9)
      .backgroundColor(Color.Black).clip(true).onAreaChange((_old: Area, area: Area) => {
        this.widthVp = Math.max(1, Number(area.width));
        this.heightVp = Math.max(1, Number(area.height));
      })
  }

  @Builder
  choice(label: string, current: boolean, pick: () => void) {
    Row({ space: 10 }) {
      Text(label).fontSize(15).fontColor(current ? this.ui.accent : $r('app.color.ink')).layoutWeight(1).maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      if (current) { SymbolGlyph($r('sys.symbol.checkmark')).fontSize(17).fontColor([this.ui.accent]) }
    }.padding({ left: 14, right: 14 }).height(50).width('100%').borderRadius(10)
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

  private visit(id: string, cid: number = 0): void {
    if (id === this.video.bvid) {
      const index = this.video.parts.findIndex((p: Part) => p.cid === cid);
      if (index >= 0 && index !== this.part) { this.record(); this.part = index; this.start(); }
      return;
    }
    this.navigate(id, cid, this.currentCid(), this.player.position);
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
    Row({ space: 16 }) {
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
      Row({ space: 8 }) {
        if (this.video.collection.length) {
          Text('合集 · ' + this.video.collectionTitle + '  (' + this.video.collection.length + ')')
            .layoutWeight(1).fontColor(this.ui.accent).height(40).fontSize(14).padding({ left: 10, right: 10 })
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).backgroundColor(this.ui.tint).borderRadius(10)
            .onClick(() => { this.panel = '视频合集'; })
        }
        if (this.points.length || this.chapterError) {
          if (this.chapterError && this.captions.discovering) {
            LoadingProgress().width(24).height(24).color(this.ui.accent)
          } else if (this.chapterError) {
            RetryAction({ message: '章节加载失败', label: '重试章节', run: () => this.captions.discover(true) })
              .layoutWeight(1)
          } else {
            Text('视频章节 · ' + this.points.length)
              .fontColor($r('app.color.secondary')).height(40).fontSize(14).padding({ left: 12, right: 12 })
              .backgroundColor($r('app.color.subtle')).borderRadius(10).onClick(() => { this.panel = '视频章节'; })
          }
        }
      }.width('100%')
    }
  }

  @Builder
  picker() {
    Column() {
      HuiSheetHeader({ theme: this.ui, title: this.panel === '视频合集' ? this.video.collectionTitle :
        this.panel === '选集' ? '选集 · ' + this.video.parts.length : this.panel,
        close: () => { this.panel = ''; this.reveal(); } })
      List({ initialIndex: this.initialRow() }) {
        if (this.panel === '视频章节') {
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
        } else if (this.panel === '视频合集') {
          ForEach(this.video.collection, (item: CollectionItem, i: number) => {
            ListItem() {
              Column() {
                if (item.section && (i === 0 || this.video.collection[i - 1].section !== item.section)) {
                  Text(item.section).fontColor($r('app.color.secondary')).fontSize(13).height(32).padding({ left: 12 })
                }
                this.choice((i + 1) + '   ' + item.title, item.bvid === this.video.bvid &&
                  (!item.cid || item.cid === this.currentCid() || this.video.parts.length <= 1),
                  () => this.visit(item.bvid, item.cid))
              }.alignItems(HorizontalAlign.Start)
            }
          }, (item: CollectionItem) => item.bvid + ':' + item.cid)
        } else if (this.panel === '选集') {
          ForEach(this.video.parts, (item: Part, index: number) => {
            ListItem() {
              this.choice((item.epId ? '' : 'P' + item.page + '   ') + item.part + '   ·   ' + timeLabel(item.duration), index === this.part, () => {
                if (this.part !== index) { this.record(); this.part = index; this.start(); }
              })
            }
          }, (item: Part) => String(item.epId || item.cid))
        } else {
          ListItem() {
            Column({ space: 8 }) {
              Text('视频编码 · 当前 ' + CODECS[this.player.codec]).fontSize(14).fontColor($r('app.color.secondary'))
              Row({ space: 6 }) {
                ForEach(CODECS, (label: string, index: number) => {
                  HuiChoiceChip({ theme: this.ui, label: label, block: true, compact: true,
                    selected: this.player.preferred === index, disabled: !!index && !this.player.codecs.includes(index),
                    onPick: () => { this.panel = ''; this.player.selectCodec(index); this.reveal(); } }).layoutWeight(1)
                })
              }.width('100%')
              Text('仅显示当前可用画质，灰色编码受片源或设备限制').fontColor($r('app.color.secondary')).fontSize(12)
            }.width('100%').padding(8).alignItems(HorizontalAlign.Start)
          }
          ForEach(this.player.choices, (id: number) => {
            ListItem() { this.choice(qualityLabel(id), this.player.quality === id, () => this.player.selectQuality(id)) }
          })
        }
      }.width('100%').layoutWeight(1)
    }.width('100%').height('100%').padding({ left: 16, right: 16, bottom: 12 })
  }

  private panelLocked(): boolean {
    if (this.panel === '发弹幕') { return this.composer.busy; }
    return (this.panel === '发表评论' || this.panel === '收藏到' || this.panel === '投币' ||
      this.panel === '取消关注') && this.social.writing;
  }

  private panelHeight(): number {
    switch (this.panel) {
      case '画质': return Math.min(560, 190 + this.player.choices.length * 50);
      case '发弹幕': return 318;
      case '字幕与画面': return 510;
      case '弹幕设置': return 480;
      case '登录':
      case '取消关注': return 238;
      case '投币': return 300;
      default: return 430;
    }
  }

  build() {
    Stack() {
      Column() {
        if (!this.fullscreen && (this.plan.remaining || this.plan.endAfter || this.player.preview)) {
          Text(this.plan.remaining ? timeLabel(this.plan.remaining) : this.plan.endAfter ? '播完关闭' : '试看')
            .fontColor($r('app.color.secondary')).fontSize(13)
        }
        this.screen()
        if (!this.fullscreen) {
          Column() {
            this.timeBar()
            this.options()
          }.backgroundColor('#151620').attributeModifier(new HuiSurface(HuiMaterial.batchBar(this.ui.immersive, this.ui)))
          if (this.video.parts[this.part]?.epId) {
            Scroll() {
              Column({ space: 12 }) {
                Text(this.video.title).fontSize(19).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
                Text(this.video.parts[this.part].part + ' · 选集').fontColor(this.ui.accent).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).height(44)
                  .onClick(() => { this.panel = '选集'; })
                Row({ space: 10 }) {
                  HuiButton({ theme: this.ui, label: MODES[this.plan.mode],
                    compact: true, variant: AppButtonVariant.ACCENT_SOFT, onTap: () => { this.panel = '播放设置'; } })
                  HuiButton({ theme: this.ui, label: this.skip ? '跳过片头片尾 · 开' : '跳过片头片尾 · 关',
                    compact: true, variant: this.skip ? AppButtonVariant.ACCENT_SOFT : AppButtonVariant.SECONDARY, onTap: () => {
                      this.skip = !this.skip;
                      this.recent.setSetting(this.uid, 'skip', this.skip);
                    } })
                }
                if (this.skip && !this.video.parts[this.part].skip?.op?.end && !this.video.parts[this.part].skip?.ed?.end) {
                  Text('本集暂无片头片尾标记').fontSize(12).fontColor($r('app.color.secondary'))
                }
                this.links()
                Text(this.video.description).fontSize(14).fontColor($r('app.color.ink')).lineHeight(22)
              }.width('100%').alignItems(HorizontalAlign.Start).padding(16)
            }.layoutWeight(1).align(Alignment.Top)
          } else {
            Row({ space: 24 }) {
              Text('简介').fontSize(16).fontWeight(FontWeight.Bold).height(44)
                .fontColor(this.social.showComments || this.relatedTab ? $r('app.color.secondary') : this.ui.accent).onClick(() => { this.relatedTab = false; this.social.showComments = false; })
              Text('评论  ' + count(this.social.total)).fontSize(16).height(44).fontWeight(FontWeight.Bold)
                .fontColor(this.social.showComments ? this.ui.accent : $r('app.color.secondary')).onClick(() => { this.relatedTab = false; this.social.enterComments(); })
              Text('相关推荐').fontSize(16).fontWeight(FontWeight.Bold).height(44)
                .fontColor(this.relatedTab ? this.ui.accent : $r('app.color.secondary')).onClick(() => {
                  this.social.showComments = false;
                  this.relatedTab = true;
                })
            }.width('100%').padding({ left: 16 })
            Divider().color($r('app.color.subtle'))
            if (this.relatedTab) {
              Recommendations({ data: this.suggestions, bvid: this.video.bvid,
                open: (id: string) => this.visit(id) }).layoutWeight(1)
            } else if (this.social.showComments) {
              Discussion({ model: this.social }).layoutWeight(1)
            } else {
              Scroll() {
                Column({ space: 12 }) {
                  Text(this.video.title).fontSize(19).fontWeight(FontWeight.Bold).lineHeight(28).fontColor($r('app.color.ink'))
                  Text(count(this.video.views) + ' 播放    ' + count(this.video.comments) + ' 弹幕')
                    .fontSize(13).fontColor($r('app.color.secondary'))
                  Row({ space: 8 }) {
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
                  this.links()
                  if (this.uid && !this.social.ready && !this.social.checking) {
                    RetryAction({ message: '互动状态加载失败', run: () => this.social.check() })
                  }
                  if (this.status && this.showDanmaku) {
                    if (this.barrage.failed) {
                      RetryAction({ message: this.status, label: '重试弹幕', run: () => { this.status = ''; this.barrage.reset(); } })
                    } else {
                      Text(this.status).fontSize(12).fontColor($r('app.color.secondary'))
                    }
                  }
                  if (this.video.parts.length > 1) {
                    Row() {
                      Text('P' + (this.part + 1) + '  ' + this.video.parts[this.part].part).layoutWeight(1)
                        .fontSize(14).fontColor(this.ui.accent).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                      Text('共 ' + this.video.parts.length + ' 集').fontColor($r('app.color.secondary')).fontSize(13)
                    }.width('100%').backgroundColor(this.ui.tint).borderRadius(12).padding(12)
                      .onClick(() => { this.panel = '选集'; })
                  }
                  Row({ space: 10 }) {
                    Image(this.video.avatar).width(36).height(36).borderRadius(18)
                      .onClick(() => this.author(String(this.video.creator), this.video.author))
                    Text(this.video.author).height(42).onClick(() => this.author(String(this.video.creator), this.video.author)).fontSize(15).fontColor(this.ui.accent).fontWeight(FontWeight.Medium)
                      .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                    if (this.uid !== String(this.video.creator)) {
                      HuiButton({ theme: this.ui, label: this.social.followed ? '已关注' : '关注',
                        compact: true, variant: this.social.followed ? AppButtonVariant.SECONDARY : AppButtonVariant.PRIMARY,
                        disabled: this.social.writing, immersive: this.ui.immersive, onTap: () => this.social.follow() })
                    }
                  }
                  Text(this.video.description).fontColor($r('app.color.ink')).fontSize(14).lineHeight(22)
                }.width('100%').padding(16).alignItems(HorizontalAlign.Start)
              }.layoutWeight(1).align(Alignment.Top)
            }
          }
        }
      }.width('100%').height('100%').backgroundColor(this.fullscreen ? Color.Black : $r('app.color.start'))
      if (this.panel === '评论图片') {
        ActionSheet({ model: this.social, panel: $panel, login: this.login })
      }
      HuiSheet({ theme: this.ui, keyboardMode: SheetKeyboardAvoidMode.TRANSLATE_AND_RESIZE,
        visible: !!this.panel && this.panel !== '评论图片', side: this.fullscreen, sideWidth: PANEL_WIDTH,
        initialSize: this.panelHeight(), showClose: false, locked: this.panelLocked(),
        onDismiss: () => { this.panel = ''; } }) {
        Column() {
          if (this.panel === '视频合集' || this.panel === '视频章节' || this.panel === '画质' || this.panel === '选集') {
            this.picker()
          } else if (this.panel === '字幕与画面') {
            CaptionSheet({ captions: this.captions, look: this.look,
              panel: $panel, ratio: $ratio, apply: () => {
                clearTimeout(this.captionTimer);
                this.captionTimer = setTimeout(() => this.saveCaptionStyle(), 250);
              }
            })
          } else if (this.panel === '播放设置') {
            PlaySheet({ panel: $panel, plan: this.plan, backgroundPlay: $backgroundPlay,
              multiple: this.video.parts.length > 1, choose: (mode: number) => {
                this.plan.mode = mode;
                this.recent.saveMode(this.uid, !!this.video.seasonId, mode);
              },
              pip: () => {
                if (!this.player.ready) { this.feedback('请等待视频加载'); return; }
                if (this.mini) { this.system.closeMini(); }
                else { this.system.enter(this.surface); }
              }
            })
          } else if (this.panel === '发弹幕' || this.panel === '弹幕设置') {
            DanmakuSheet({ model: this.dm, composer: this.composer, panel: $panel,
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
          } else if (this.panel && this.panel !== '评论图片') {
            ActionSheet({ model: this.social, panel: $panel, login: this.login })
          }
        }.width('100%').height('100%')
          .padding(this.fullscreen ? { top: this.insets.top, bottom: this.insets.bottom,
            left: Math.max(0, this.insets.left - Math.max(0, this.widthVp - PANEL_WIDTH)), right: this.insets.right } : 0)
      }
    }.width('100%').height('100%')
  }
}
