import { Timeline, parsePosition } from './Timeline';
import { TimelineOverlay } from './TimelineOverlay';
import { separateSeek } from '../ui/Responsive';
import { Motion, MotionStyle } from 'harmony_motion';
import { HuiButton, HuiTextInput, HuiEdges, HuiVideoSeekBar, HuiTheme, HuiMenu, huiMenuOptions, MenuSpec } from 'harmony_ui';
import { IconAction } from '../ui/Appearance';
import { qualityLabel, timeLabel } from '../data/Bili';
import { Clip } from './Segments';
import { CLIP_COLORS } from './SegmentSheet';
import { choiceMenu } from '../ui/Menu';
import { Playback, RATES, RATE_LABELS } from './Playback';

@Component
export struct PlaybackControls {
  @Consume ui: HuiTheme;
  @ObjectLink timeline: Timeline;
  @State jump: string = '';
  @ObjectLink player: Playback;
  @Prop markers: Clip[] = [];
  @Link drag: number;
  @Prop fullscreen: boolean;
  setFullscreen: (full: boolean) => void = () => {};
  @Link panel: string;
  @Link quickMenu: string;
  @Link controlsHeight: number;
  @Prop insets: HuiEdges;
  @Prop title: string;
  @Prop multiple: boolean = false;
  @Prop previousEnabled: boolean = false;
  @Prop nextEnabled: boolean = false;
  @Prop total: number;
  @BuilderParam capture: () => void;
  @BuilderParam barrageActions: () => void;
  reveal: () => void = () => {};
  change: (delta: number) => void = () => {};

  @Builder
  action(label: () => string, callback: () => void) {
    Text(label()).fontColor(Color.White).fontSize($r('app.float.hui_font_size_caption')).fontWeight(FontWeight.Medium)
      .accessibilityRole(AccessibilityRoleType.BUTTON).height($r('app.float.hui_control_compact')).padding({ left: $r('app.float.hui_space_xs'), right: $r('app.float.hui_space_xs') }).onClick(() => { this.reveal(); callback(); })
  }

  @State barWidth: number = 0;
  @State labelWidth: number = 0;

  private dragSplit?: boolean;

  private previewSeek(value: number): void {
    // Keep the active slider mounted until End or Cancel, even when the time label grows.
    if (value < 0) { this.dragSplit = undefined; }
    else if (this.drag < 0) { this.dragSplit = this.splitSeek(); }
    this.drag = value;
  }

  private splitSeek(): boolean {
    if (this.drag >= 0 && this.dragSplit !== undefined) { return this.dragSplit; }
    return this.barWidth > 0 && separateSeek(this.barWidth, this.fullscreen && this.multiple ? 4 : 2, this.labelWidth);
  }

  @Builder
  seekTrack() {
    Stack() {
      if (this.player.duration > 0) {
        Column() {
          TimelineOverlay({ timeline: this.timeline, duration: this.player.duration })
        }.width('100%').padding({ left: 10, right: 10 }).hitTestBehavior(HitTestMode.None)
      }
      HuiVideoSeekBar({ theme: this.ui, preview: this.drag, currentTime: this.player.ready ? this.player.position : 0,
      duration: this.player.duration, config: { selectedColor: this.ui.accent, trackColor: $r('app.color.hui_overlay_track'),
        blockColor: Color.White, immersive: this.ui.immersive, enabled: this.player.ready && this.player.duration > 0 },
      onPreview: (value: number) => { this.previewSeek(value); },
      onSeek: (value: number) => { this.player.seek(value); this.reveal(); } })
      if (this.player.duration > 0 && this.markers.length) {
        Stack({ alignContent: Alignment.Start }) {
          ForEach(this.markers, (c: Clip) => {
            if (c.action !== 'full') {
              Row().height(c.action === 'poi' ? 7 : 3).borderRadius($r('app.float.hui_radius_indicator'))
                .width(c.action === 'poi' ? 3 : (c.end - c.start) * 100 / this.player.duration + '%')
                .constraintSize({ minWidth: 2 }).backgroundColor(CLIP_COLORS[c.kind])
                .position({ x: c.start * 100 / this.player.duration + '%', y: 0 })
            }
          }, (c: Clip) => c.key + ':' + c.end)
        }.height($r('app.float.hui_space_s')).width('100%').padding({ left: 10, right: 10 }).translate({ y: 7 })
          .hitTestBehavior(HitTestMode.None)
      }
    }.width('100%')
  }

  private jumpTo(): void {
    const target = parsePosition(this.jump, this.player.duration);
    if (target < 0 || !this.player.ready) { return; }
    this.quickMenu = '';
    this.player.seek(target);
    this.reveal();
  }

  @Builder
  jumpForm() {
    Row({ space: $r('app.float.hui_space_s') }) {
      HuiTextInput({ theme: this.ui, text: this.jump, placeholder: '秒 / 分:秒 / 时:分:秒', limit: 13,
        onChange: (text: string) => { this.jump = text; }, onSubmit: () => this.jumpTo() }).layoutWeight(1)
      HuiButton({ theme: this.ui, label: '跳转', disabled: parsePosition(this.jump, this.player.duration) < 0,
        onTap: () => this.jumpTo() })
    }.padding($r('app.float.hui_space_m')).width($r('app.float.jump_form_width'))
  }

  @Builder
  timeBar() {
    if (this.splitSeek()) { this.seekTrack() }
    Row({ space: $r('app.float.hui_space_xs') }) {
      if (this.fullscreen && this.multiple) {
        IconAction({ label: '上一集', symbol: $r('sys.symbol.backward_end_fill'), overVideo: true,
          disabled: !this.previousEnabled, run: () => { this.reveal(); this.change(-1); } })
      }
      IconAction({ label: this.player.playing ? '暂停' : '播放', overVideo: true,
        symbol: this.player.playing ? $r('sys.symbol.pause_fill') : $r('sys.symbol.play_fill'),
        run: () => { this.reveal(); this.player.toggle(); } })
      if (this.fullscreen && this.multiple) {
        IconAction({ label: '下一集', symbol: $r('sys.symbol.forward_end_fill'), overVideo: true,
          disabled: !this.nextEnabled, run: () => { this.reveal(); this.change(1); } })
      }
      if (!this.splitSeek()) {
        Column() { this.seekTrack() }.layoutWeight(1)
      } else {
        Blank()
      }
      Text(timeLabel((this.drag >= 0 ? this.drag : this.player.position) / 1000) + ' / ' +
        timeLabel(this.player.duration / 1000)).fontSize($r('app.float.hui_font_size_metadata')).fontColor(Color.White)
        .accessibilityDescription('点击输入时间跳转')
        .onClick(() => {
          if (this.player.ready) { this.jump = ''; this.quickMenu = '跳转'; }
        })
        .bindPopup(this.quickMenu === '跳转', { builder: this.jumpForm, placement: Placement.Top,
          onStateChange: (event: PopupStateChangeParam) => {
            if (!event.isVisible && this.quickMenu === '跳转') { this.quickMenu = ''; this.reveal(); }
          } })
        .onSizeChange((_old: SizeOptions, size: SizeOptions) => { this.labelWidth = Number(size.width); })
      IconAction({ label: this.fullscreen ? '退出全屏' : '全屏', overVideo: true,
        symbol: this.fullscreen ? $r('sys.symbol.arrow_down_right_and_arrow_up_left') : $r('sys.symbol.arrow_up_left_and_arrow_down_right'),
        run: () => { this.reveal(); this.setFullscreen(!this.fullscreen); } })
    }.padding({ left: $r('app.float.hui_space_dense'), right: $r('app.float.hui_space_dense') }).width('100%')
      .onSizeChange((_old: SizeOptions, size: SizeOptions) => { this.barWidth = Number(size.width); })
  }

  private menuSpec(kind: string): MenuSpec {
    const player = this.player;
    const speed = kind === '倍速';
    const values = speed ? RATES : player.choices.slice();
    const labels = speed ? RATE_LABELS : values.map((id: number) => qualityLabel(id));
    return choiceMenu(labels, values.indexOf(speed ? player.rate : player.quality),
      player.bindStreamChoice((index: number) => {
        // Close the controlled menu before the selection changes its anchor's width.
        this.dismissQuickMenu(kind);
        if (speed) { player.setRate(values[index]); }
        else { player.selectQuality(values[index]); }
      }));
  }

  private dismissQuickMenu(kind: string): void {
    if (this.quickMenu !== kind) { return; }
    this.quickMenu = '';
    this.reveal();
  }

  @Builder
  options(kind: string) {
    HuiMenu(this.menuSpec(kind).inWindow(this.getUIContext()), this.ui)
  }

  @Builder
  quickAction(kind: string, label: () => string) {
    Row() {
      this.action(label, () => {
        if (this.player.ready && (kind !== '画质' || this.player.choices.length > 0)) {
          this.quickMenu = kind;
        }
      })
    }.accessibilityGroup(true).accessibilityText(kind + ' ' + label()).accessibilityRole(AccessibilityRoleType.BUTTON)
      .bindMenu(this.quickMenu === kind, this.options(kind), huiMenuOptions(this.ui, {
        placement: this.fullscreen ? Placement.TopRight : Placement.BottomRight,
        onDisappear: () => this.dismissQuickMenu(kind)
      }))
  }

  @Builder
  quickChoices() {
    if (!this.player.audioOnly) { this.quickAction('画质', () => qualityLabel(this.player.quality)) }
    this.quickAction('倍速', () => String(this.player.rate))
    if (this.fullscreen && this.multiple && this.total <= 1) {
      this.action(() => '合集', () => { this.panel = '视频合集'; })
    } else if (this.total > 1) {
      this.action(() => '选集', () => { this.panel = '选集'; })
    }
  }

  build() {
    Column() {
      if (this.fullscreen) {
        Row({ space: $r('app.float.hui_space_m') }) {
          IconAction({ label: '返回', symbol: $r('sys.symbol.chevron_left'), overVideo: true, run: () => { this.setFullscreen(false); } })
          Text(this.title)
            .fontSize($r('app.float.hui_font_size_compact')).fontColor(Color.White).maxLines(1).layoutWeight(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          TextClock().format('HH:mm').fontColor(Color.White).fontSize($r('app.float.hui_font_size_caption'))
          this.capture()
          IconAction({ label: '播放设置', symbol: $r('sys.symbol.gearshape'), overVideo: true, run: () => { this.panel = '播放设置'; } })
        }.linearGradient({ direction: GradientDirection.Bottom, colors: [[$r('app.color.hui_overlay_gradient_top'), 0], ['#00000000', 1]] })
          .padding({ top: this.insets.top, bottom: $r('app.float.hui_space_l'), left: Math.max(28, this.insets.left),
            right: Math.max(28, this.insets.right) }).width('100%')
      } else {
        Row({ space: $r('app.float.hui_space_compact') }) {
          Blank().hitTestBehavior(HitTestMode.None)
          this.capture()
          this.quickChoices()
        }.width('100%').padding({ right: $r('app.float.hui_space_m') })
          .linearGradient({ direction: GradientDirection.Bottom, colors: [[$r('app.color.hui_overlay_gradient_header'), 0], ['#00000000', 1]] })
      }
      Blank().hitTestBehavior(HitTestMode.None)
      Column() {
        this.timeBar()
        if (this.fullscreen) {
          Row({ space: $r('app.float.hui_space_s') }) {
            Row() { this.barrageActions() }.width('44%').constraintSize({ maxWidth: 360 })
            Blank()
            this.quickChoices()
          }.width('100%').padding({ left: $r('app.float.hui_space_m'), right: $r('app.float.hui_space_l') })
        }
      }.linearGradient({ direction: GradientDirection.Bottom, colors: [['#00000000', 0], [$r('app.color.hui_overlay_gradient_lower'), 0.6], [$r('app.color.hui_overlay_gradient_bottom'), 1]] })
        .padding(this.fullscreen ? { top: 10, left: Math.max(20, this.insets.left), right: Math.max(20, this.insets.right),
          bottom: Math.max(6, this.insets.bottom) } : { top: 10 })
        .onAreaChange((_old: Area, area: Area) => {
          const height = Number(area.height);
          if (height > 0) { this.controlsHeight = height; }
        })
    }.height('100%').width('100%').hitTestBehavior(HitTestMode.Transparent)
      .transition(TransitionEffect.asymmetric(Motion.fade(), Motion.fade(MotionStyle.Quick)))
  }
}
