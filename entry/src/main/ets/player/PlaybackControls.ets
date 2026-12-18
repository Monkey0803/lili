import { HuiEdges, HuiSlider, HuiTheme } from '@yostar/harmony-ui';
import { IconAction } from '../ui/Appearance';
import { qualityLabel, timeLabel } from '../data/Bili';
import { Playback } from './Playback';

@Component
export struct PlaybackControls {
  @Consume ui: HuiTheme;
  @ObjectLink player: Playback;
  @Link drag: number;
  @Link fullscreen: boolean;
  @Link panel: string;
  @Link controlsHeight: number;
  @Prop insets: HuiEdges;
  @Prop title: string;
  @Prop part: number;
  @Prop total: number;
  @BuilderParam barrageActions: () => void;
  reveal: () => void = () => {};
  next: () => void = () => {};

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
      HuiSlider({ theme: this.ui, value: this.drag >= 0 ? this.drag : (this.player.ready ? this.player.position : 0), min: 0, max: Math.max(1, this.player.duration),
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
  quickChoices() {
    this.action(() => qualityLabel(this.player.quality), () => { if (this.player.ready) { this.panel = '画质'; } })
    this.action(() => this.player.rate + '×', () => { if (this.player.ready) { this.panel = '倍速'; } })
    if (this.total > 1) {
      this.action(() => '选集', () => { this.panel = '选集'; })
    }
  }

  build() {
    Column() {
      if (this.fullscreen) {
        Row({ space: 14 }) {
          IconAction({ label: '返回', symbol: $r('sys.symbol.chevron_left'), overVideo: true, run: () => { this.fullscreen = false; } })
          Text(this.title)
            .fontSize(15).fontColor(Color.White).maxLines(1).layoutWeight(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          TextClock().format('HH:mm').fontColor(Color.White).fontSize(13)
          this.action(() => '字幕与画面', () => { this.panel = '字幕与画面'; })
          IconAction({ label: '播放设置', symbol: $r('sys.symbol.gearshape'), overVideo: true, run: () => { this.panel = '播放设置'; } })
        }.linearGradient({ direction: GradientDirection.Bottom, colors: [['#C0000000', 0], ['#00000000', 1]] })
          .padding({ top: this.insets.top, bottom: 16, left: Math.max(28, this.insets.left),
            right: Math.max(28, this.insets.right) }).width('100%')
      } else {
        Row({ space: 6 }) {
          Blank().hitTestBehavior(HitTestMode.None)
          this.quickChoices()
        }.width('100%').padding({ right: 12 })
          .linearGradient({ direction: GradientDirection.Bottom, colors: [['#A8000000', 0], ['#00000000', 1]] })
      }
      Blank().hitTestBehavior(HitTestMode.None)
      Column() {
        this.timeBar()
        if (this.fullscreen) {
          Row({ space: 8 }) {
            if (this.part + 1 < this.total) {
              this.action(() => '下一集', () => this.next())
            }
            Row() { this.barrageActions() }.width('44%').constraintSize({ maxWidth: 360 })
            Blank()
            this.quickChoices()
          }.width('100%').padding({ left: 14, right: 16 })
        }
      }.linearGradient({ direction: GradientDirection.Bottom, colors: [['#00000000', 0], ['#B0000000', 0.6], ['#CC000000', 1]] })
        .padding(this.fullscreen ? { top: 10, left: Math.max(20, this.insets.left), right: Math.max(20, this.insets.right),
          bottom: Math.max(6, this.insets.bottom) } : { top: 10 })
        .onAreaChange((_old: Area, area: Area) => {
          const height = Number(area.height);
          if (height > 0) { this.controlsHeight = height; }
        })
    }.height('100%').width('100%').hitTestBehavior(HitTestMode.Transparent)
      .transition(TransitionEffect.OPACITY.animation({ duration: 160 }))
  }
}
