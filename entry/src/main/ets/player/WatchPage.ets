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

const PINK: string = '#E93669';
const ACCENT: string = '#FF7297';

@Component
export struct WatchPage {
  @Prop video: VideoInfo;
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
  @Link panel: string;
  close: () => void = () => {};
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
    this.social.sheet = (name: string) => { this.panel = name; };
    this.social.toast = (message: string) => {
      try { this.getUIContext().getPromptAction().showToast({ message: message }); }
      catch (_) { this.feedback(message); }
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
      else if (this.system.canPlay() && next >= 0) {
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
    if (this.fullscreen) {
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
  action(label: () => string, callback: () => void, danmaku: boolean = false) {
    Text(label()).fontColor(danmaku && this.showDanmaku ? ACCENT : Color.White).fontSize(13).fontWeight(FontWeight.Medium)
      .height(40).padding({ left: 5, right: 5 }).onClick(() => { this.reveal(); callback(); })
  }

  @Builder
  timeBar() {
    Row({ space: 5 }) {
      this.action(() => this.player.playing ? '暂停' : '播放', () => { this.player.toggle(); })
      Slider({ value: this.drag >= 0 ? this.drag : this.player.position, min: 0, max: Math.max(1, this.player.duration) })
        .layoutWeight(1).selectedColor(ACCENT).trackColor('#888C9D').blockSize({ width: 12, height: 12 })
        .onChange((value: number, mode: SliderChangeMode) => {
          if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
            this.drag = -1;
            this.player.seek(value);
            this.reveal();
          } else { this.drag = value; }
        })
      Text(timeLabel((this.drag >= 0 ? this.drag : this.player.position) / 1000) + ' / ' +
        timeLabel(this.player.duration / 1000)).fontSize(11).fontColor(Color.White)
      this.action(() => this.fullscreen ? '退出全屏' : '全屏', () => { this.fullscreen = !this.fullscreen; })
    }.padding({ left: 10, right: 10 }).width('100%')
  }

  @Builder
  options() {
    Row() {
      this.action(() => this.showDanmaku ? '弹幕 开' : '弹幕 关', () => { this.showDanmaku = !this.showDanmaku; }, true)
      this.action(() => '发弹幕', () => {
        if (!this.player.ready) { this.feedback('请等待视频加载'); return; }
        this.composer.target(this.video.parts[this.part]?.aid || this.video.aid, this.currentCid(), this.player.position);
        this.panel = '发弹幕';
      })
      this.action(() => '设置', () => { this.panel = '弹幕设置'; })
      Blank()
      this.action(() => qualityLabel(this.player.quality), () => { if (this.player.ready) { this.panel = '画质'; } })
      this.action(() => this.player.rate + '× 倍速', () => { if (this.player.ready) { this.panel = '倍速'; } })
      if (this.video.parts.length > 1) {
        this.action(() => (this.video.parts[this.part]?.epId ? '选集 ' : '选集 P') + (this.part + 1), () => { this.panel = '选集'; })
      }
    }.padding({ left: 10, right: 10 }).width('100%')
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
          .padding({ bottom: Math.max(this.heightVp * this.look.bottom / 100, this.fullscreen && this.controls ? 88 : 0) })
      }
      if (this.mini) {
        Button('画中画播放中 · 返回播放器').fontSize(14).backgroundColor('#454754')
          .onClick(() => this.system.closeMini())
      } else if (this.player.error) {
        Button(this.player.error).backgroundColor(PINK).onClick(() => this.player.manualRetry())
      } else if (this.player.reconnecting) {
        Text(this.player.reconnecting).fontSize(15).fontColor(Color.White).backgroundColor('#C020202A')
          .padding(12).borderRadius(10)
      } else if (!this.player.ready) {
        LoadingProgress().width(40).height(40).color(Color.White)
      }
      if (!this.player.playing && this.player.ready && !this.mini && this.controls) {
        Button('▶  播放').fontSize(15).backgroundColor('#A0191D2A').onClick(() => this.player.setPlaying(true))
      }
      if (this.hint) {
        Text(this.hint).fontColor(Color.White).fontSize(15).backgroundColor('#C020202A')
          .padding(12).borderRadius(10).hitTestBehavior(HitTestMode.None)
      }
      if (this.fullscreen && this.controls && !this.mini) {
        Column() {
          Row({ space: 14 }) {
            this.action(() => '‹ 返回', () => { this.fullscreen = false; })
            Text(this.video.parts.length > 1 ? (this.video.parts[this.part].epId ? '' : 'P' + (this.part + 1) + '  ') + this.video.parts[this.part].part : this.video.title)
              .fontSize(15).fontColor(Color.White).maxLines(1).layoutWeight(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            this.action(() => '字幕与画面', () => { this.panel = '字幕与画面'; })
            this.action(() => '播放设置', () => { this.panel = '播放设置'; })
          }.backgroundColor('#95000000').padding({ left: 28, right: 28 }).width('100%')
          Blank().hitTestBehavior(HitTestMode.None)
          Column() {
            this.timeBar()
            this.options()
          }.backgroundColor('#B512121A').padding({ left: 20, right: 20, bottom: 6 })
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
      Text(label).fontSize(15).fontColor(current ? PINK : '#212431').layoutWeight(1).maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      if (current) { Text('✓').fontSize(17).fontColor(PINK) }
    }.padding({ left: 14, right: 14 }).height(50).width('100%').borderRadius(10)
      .backgroundColor(current ? '#FFF0F4' : Color.White)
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
        Text(this.queued ? '已加入稍后再看' : this.queueBusy ? '正在添加…' : '＋ 稍后再看')
          .height(38).fontSize(14).fontColor(PINK).onClick(() => this.enqueue())
      }
      Blank()
      Text('分享').height(38).fontSize(14).fontColor(PINK).onClick(() => this.share(false))
      Text('复制链接').height(38).fontSize(14).fontColor(PINK).onClick(() => this.share(true))
    }.width('100%')
    if (this.video.collection.length || this.points.length || this.chapterError) {
      Row({ space: 8 }) {
        if (this.video.collection.length) {
          Text('合集 · ' + this.video.collectionTitle + '  (' + this.video.collection.length + ')  ›')
            .layoutWeight(1).fontColor(PINK).height(40).fontSize(14).padding({ left: 10, right: 10 })
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).backgroundColor('#FFEAF0').borderRadius(10)
            .onClick(() => { this.panel = '视频合集'; })
        }
        if (this.points.length || this.chapterError) {
          Text(this.chapterError ? '重试章节' : '视频章节 · ' + this.points.length + '  ›')
            .fontColor('#515A70').height(40).fontSize(14).padding({ left: 12, right: 12 })
            .backgroundColor('#F1F3F8').borderRadius(10).onClick(() => {
              if (this.chapterError) { this.chapterError = false; this.captions.discover(true); }
              else { this.panel = '视频章节'; }
            })
        }
      }.width('100%')
    }
  }

  @Builder
  picker() {
    Stack({ alignContent: this.fullscreen ? Alignment.End : Alignment.Bottom }) {
      Row().width('100%').height('100%').backgroundColor('#66000000')
        .onClick(() => { this.panel = ''; this.reveal(); })
      Column() {
        Row() {
          Text(this.panel === '视频合集' ? this.video.collectionTitle :
            this.panel === '选集' ? '选集 · ' + this.video.parts.length : this.panel)
            .maxLines(1).layoutWeight(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .fontWeight(FontWeight.Bold).fontSize(19).fontColor('#191D2A')
          Blank()
          Text('关闭').fontSize(14).fontColor(PINK).height(44).onClick(() => { this.panel = ''; this.reveal(); })
        }.width('100%').padding({ left: 14, right: 14 })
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
                    Text(item.section).fontColor('#697185').fontSize(13).height(32).padding({ left: 12 })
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
          } else if (this.panel === '倍速') {
            ForEach(RATES, (rate: number) => {
              ListItem() { this.choice(rate + '×', rate === this.player.rate, () => this.player.setRate(rate)) }
            })
          } else {
            ListItem() {
              Column({ space: 8 }) {
                Text('视频编码 · 当前 ' + CODECS[this.player.codec]).fontSize(14).fontColor('#687188')
                Row({ space: 6 }) {
                  ForEach(CODECS, (label: string, index: number) => {
                    Button(label).fontSize(13).height(34).layoutWeight(1)
                      .backgroundColor(this.player.preferred === index ? PINK : '#EDF0F6')
                      .fontColor(this.player.preferred === index ? Color.White : '#34445A')
                      .enabled(!index || this.player.codecs.includes(index))
                      .onClick(() => { this.panel = ''; this.player.selectCodec(index); this.reveal(); })
                  })
                }.width('100%')
                Text('仅显示当前可用画质，灰色编码受片源或设备限制').fontColor('#687188').fontSize(12)
              }.width('100%').padding(8).alignItems(HorizontalAlign.Start)
            }
            ForEach(this.player.choices, (id: number) => {
              ListItem() { this.choice(qualityLabel(id), this.player.quality === id, () => this.player.selectQuality(id)) }
            })
          }
        }.width('100%').layoutWeight(1)
      }.padding(12).width(this.fullscreen ? 320 : '100%')
        .height(this.fullscreen ? '100%' : (this.panel === '画质' ? 190 + this.player.choices.length * 50 : 430))
        .constraintSize({ maxHeight: this.fullscreen ? '100%' : '75%' })
        .backgroundColor(Color.White).borderRadius(this.fullscreen ? 0 : 20)
    }.width('100%').height('100%')
  }

  @Builder
  interaction(label: () => string, selected: () => boolean, run: () => void) {
    Text(label()).fontSize(13).maxLines(1).height(40).textAlign(TextAlign.Center)
      .fontColor(selected() ? PINK : '#444F65').layoutWeight(1).borderRadius(12)
      .backgroundColor(selected() ? '#FFE9EF' : '#F1F3F8').onClick(run)
  }

  build() {
    Stack() {
      Column() {
        Row() {
          Text('‹  返回').fontSize(16).fontWeight(FontWeight.Medium).fontColor(PINK).height(44).onClick(this.close)
          Blank()
          Text(this.plan.remaining ? timeLabel(this.plan.remaining) : this.plan.endAfter ? '播完关闭' :
            this.player.preview ? '试看' : this.video.seasonId ? '剧集播放' : this.video.bvid)
            .fontColor('#666E81').fontSize(13).maxLines(1).margin({ right: 14 })
          Text('字幕与画面').fontColor(PINK).fontSize(15).height(44).margin({ right: 12 })
            .onClick(() => { this.panel = '字幕与画面'; })
          Text('播放设置').fontColor(PINK).fontSize(15).height(44).onClick(() => { this.panel = '播放设置'; })
        }.padding({ left: 16, right: 16 }).width('100%').height(48)
          .visibility(this.fullscreen ? Visibility.None : Visibility.Visible)
        this.screen()
        if (!this.fullscreen) {
          Column() {
            this.timeBar()
            this.options()
          }.backgroundColor('#151620')
          if (this.video.parts[this.part]?.epId) {
            Scroll() {
              Column({ space: 12 }) {
                Text(this.video.title).fontSize(19).fontWeight(FontWeight.Bold).fontColor('#171B28')
                Text(this.video.parts[this.part].part + '   ›  选集').fontColor(PINK).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).height(44)
                  .onClick(() => { this.panel = '选集'; })
                Row({ space: 10 }) {
                  Button(MODES[this.plan.mode]).fontSize(13).height(34)
                    .backgroundColor('#FFEAF0').fontColor(PINK).onClick(() => { this.panel = '播放设置'; })
                  Button(this.skip ? '跳过片头片尾 · 开' : '跳过片头片尾 · 关').fontSize(13).height(34)
                    .backgroundColor(this.skip ? '#FFEAF0' : '#EFF1F6').fontColor(this.skip ? PINK : '#52596C')
                    .onClick(() => {
                      this.skip = !this.skip;
                      this.recent.setSetting(this.uid, 'skip', this.skip);
                    })
                }
                if (this.skip && !this.video.parts[this.part].skip?.op?.end && !this.video.parts[this.part].skip?.ed?.end) {
                  Text('本集暂无片头片尾标记').fontSize(12).fontColor('#697185')
                }
                this.links()
                Text(this.video.description).fontSize(14).fontColor('#52596C').lineHeight(22)
              }.width('100%').alignItems(HorizontalAlign.Start).padding(16)
            }.layoutWeight(1).align(Alignment.Top)
          } else {
            Row({ space: 24 }) {
              Text('简介').fontSize(16).fontWeight(FontWeight.Bold).height(44)
                .fontColor(this.social.showComments || this.relatedTab ? '#657087' : PINK).onClick(() => { this.relatedTab = false; this.social.showComments = false; })
              Text('评论  ' + count(this.social.total)).fontSize(16).height(44).fontWeight(FontWeight.Bold)
                .fontColor(this.social.showComments ? PINK : '#657087').onClick(() => { this.relatedTab = false; this.social.enterComments(); })
              Text('相关推荐').fontSize(16).fontWeight(FontWeight.Bold).height(44)
                .fontColor(this.relatedTab ? PINK : '#657087').onClick(() => {
                  this.social.showComments = false;
                  this.relatedTab = true;
                })
            }.width('100%').padding({ left: 16 })
            Divider().color('#ECEEF4')
            if (this.relatedTab) {
              Recommendations({ data: this.suggestions, bvid: this.video.bvid,
                open: (id: string) => this.visit(id) }).layoutWeight(1)
            } else if (this.social.showComments) {
              Discussion({ model: this.social }).layoutWeight(1)
            } else {
              Scroll() {
                Column({ space: 12 }) {
                  Text(this.video.title).fontSize(19).fontWeight(FontWeight.Bold).lineHeight(28).fontColor('#171B28')
                  Text(count(this.video.views) + ' 播放    ' + count(this.video.comments) + ' 弹幕    ' + this.player.format + (this.player.ready ? ' · ' + CODECS[this.player.codec] : ''))
                    .fontSize(13).fontColor('#697185')
                  Row({ space: 8 }) {
                    this.interaction(() => (this.social.liked ? '已赞 ' : '点赞 ') + count(this.social.likes),
                      () => this.social.liked, () => this.social.toggleLike())
                    this.interaction(() => (this.social.donated ? '已投 ' : '投币 ') + count(this.social.coins),
                      () => this.social.donated > 0, () => this.social.openCoin())
                    this.interaction(() => (this.social.favorite ? '已收藏 ' : '收藏 ') + count(this.social.favorites),
                      () => this.social.favorite, () => this.social.openFolders())
                  }.width('100%').enabled(!this.social.writing)
                  this.links()
                  if (this.uid && !this.social.ready) {
                    Text(this.social.checking ? '正在同步互动状态…' : '互动状态不可用 · 点击刷新')
                      .width('100%').fontSize(13).fontColor(PINK).onClick(() => this.social.check())
                  }
                  if (this.status && this.showDanmaku) {
                    Text(this.status).fontSize(12).fontColor('#71788B').onClick(() => this.barrage.reset())
                  }
                  if (this.video.parts.length > 1) {
                    Row() {
                      Text('P' + (this.part + 1) + '  ' + this.video.parts[this.part].part).layoutWeight(1)
                        .fontSize(14).fontColor(PINK).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                      Text('共 ' + this.video.parts.length + ' 集  ›').fontColor('#697185').fontSize(13)
                    }.width('100%').backgroundColor('#FFF0F4').borderRadius(12).padding(12)
                      .onClick(() => { this.panel = '选集'; })
                  }
                  Row({ space: 10 }) {
                    Image(this.video.avatar).width(36).height(36).borderRadius(18)
                      .onClick(() => this.author(String(this.video.creator), this.video.author))
                    Text(this.video.author + '  ›').height(42).onClick(() => this.author(String(this.video.creator), this.video.author)).fontSize(15).fontColor(PINK).fontWeight(FontWeight.Medium)
                      .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                    if (this.uid !== String(this.video.creator)) {
                      Button(this.social.followed ? '已关注' : '＋ 关注').height(34).fontSize(14)
                        .backgroundColor(this.social.followed ? '#EFF1F6' : PINK)
                        .fontColor(this.social.followed ? '#576279' : Color.White)
                        .enabled(!this.social.writing).onClick(() => this.social.follow())
                    }
                  }
                  Text(this.video.description).fontColor('#52596C').fontSize(14).lineHeight(22)
                }.width('100%').padding(16).alignItems(HorizontalAlign.Start)
              }.layoutWeight(1).align(Alignment.Top)
            }
          }
        }
      }.width('100%').height('100%').backgroundColor(this.fullscreen ? Color.Black : '#FCFCFE')
      if (this.panel === '视频合集' || this.panel === '视频章节' || this.panel === '倍速' || this.panel === '画质' || this.panel === '选集') {
        this.picker()
      } else if (this.panel === '字幕与画面') {
        CaptionSheet({ captions: this.captions, look: this.look, fullscreen: this.fullscreen,
          panel: $panel, ratio: $ratio, apply: () => {
            clearTimeout(this.captionTimer);
            this.captionTimer = setTimeout(() => this.saveCaptionStyle(), 250);
          }
        })
      } else if (this.panel === '播放设置') {
        PlaySheet({ panel: $panel, plan: this.plan, backgroundPlay: $backgroundPlay, fullscreen: this.fullscreen,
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
        DanmakuSheet({ model: this.dm, composer: this.composer, panel: $panel, fullscreen: this.fullscreen,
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
      } else if (this.panel) {
        ActionSheet({ model: this.social, panel: $panel, login: this.login })
      }
    }.width('100%').height('100%')
  }
}
