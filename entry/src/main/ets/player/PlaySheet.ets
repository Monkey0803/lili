import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { HuiSheetHeader, HuiTheme, HuiButton, HuiChoiceChip } from '@yostar/harmony-ui';
import { SwitchControl } from '../ui/Appearance';
import { MINUTES, MODES, PlayPlan } from './PlayPlan';
import { timeLabel } from '../data/Bili';

@Component
export struct PlaySheet {
  @Consume ui: HuiTheme;
  @ObjectLink plan: PlayPlan;
  @Prop multiple: boolean;
  @Link panel: string;
  @Link backgroundPlay: boolean;
  choose: (mode: number) => void = () => {};
  pip: () => void = () => {};

  @Builder
  chip(label: string, selected: () => boolean, press: () => void) {
    HuiChoiceChip({ theme: this.ui, compact: true, label: label, selected: selected(), onPick: press })
      .margin({ right: $r('app.float.hui_space_compact'), bottom: $r('app.float.hui_space_compact') })
  }

  build() {
    Column() {
      HuiSheetHeader({ theme: this.ui, title: '播放设置',
        close: () => { this.panel = ''; } })
      Scroll() {
        Column({ space: $r('app.float.hui_space_dense') }) {
          Row() {
            HuiButton({ theme: this.ui, showIcon: true, icon: $r('sys.symbol.smal_window_playback'), label: '画中画',
              compact: true, onTap: () => { this.panel = ''; this.pip(); } })
            Blank()
            Text('后台播放').fontSize($r('app.float.hui_font_size_compact')).fontColor($r('app.color.ink')).margin({ right: $r('app.float.hui_space_dense') })
            SwitchControl({ label: '后台播放', checked: this.backgroundPlay,
              change: (value: boolean) => { this.backgroundPlay = value; } })
          }.width('100%')
          Text('开启后可在锁屏或切换应用时继续播放').fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary'))
          Divider().color($r('app.color.subtle'))
          Text('播放模式').fontSize($r('app.float.hui_font_size_compact')).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(MODES, (name: string, i: number) => {
              if (this.multiple || i === 0 || i === 2) {
                this.chip(name, () => this.plan.mode === i, () => this.choose(i))
              }
            })
          }.width('100%')
          Row() {
            Text('定时关闭').fontSize($r('app.float.hui_font_size_compact')).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
            Blank()
            Text(this.plan.remaining ? '剩余 ' + timeLabel(this.plan.remaining) : this.plan.endAfter ? '本集结束后停止' : '')
              .fontColor(this.ui.accent).fontSize($r('app.float.hui_font_size_section'))
          }.width('100%')
          Flex({ wrap: FlexWrap.Wrap }) {
            this.chip('关闭', () => !this.plan.remaining && !this.plan.endAfter, () => this.plan.schedule(0))
            this.chip('播完本集', () => this.plan.endAfter, () => this.plan.schedule(-1))
            ForEach(MINUTES, (n: number) => {
              this.chip(n + ' 分钟', () => this.plan.minutes === n, () => this.plan.schedule(n))
            })
          }.width('100%')
        }.width('100%').alignItems(HorizontalAlign.Start).padding({ bottom: $r('app.float.hui_space_m') })
      }.layoutWeight(1).align(Alignment.Top)
        .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
    }.width('100%').height('100%').padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') })
  }
}
