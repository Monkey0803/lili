import { HuiSurface, HuiMaterial, HuiTheme } from '@yostar/harmony-ui';
import { panelMotion, IconAction, SwitchControl } from '../ui/Appearance';
import { MINUTES, MODES, PlayPlan } from './PlayPlan';
import { timeLabel } from '../data/Bili';

@Component
export struct PlaySheet {
  @Consume ui: HuiTheme;
  @ObjectLink plan: PlayPlan;
  @Prop fullscreen: boolean;
  @Prop multiple: boolean;
  @Link panel: string;
  @Link backgroundPlay: boolean;
  choose: (mode: number) => void = () => {};
  pip: () => void = () => {};

  @Builder
  chip(label: string, selected: () => boolean, press: () => void) {
    Text(label).fontSize(14).fontColor(selected() ? this.ui.accent : $r('app.color.ink')).height(36)
      .padding({ left: 11, right: 11 }).borderRadius(12).margin({ right: 6, bottom: 8 })
      .backgroundColor(selected() ? this.ui.tint : $r('app.color.subtle')).onClick(press)
  }

  build() {
    Stack({ alignContent: this.fullscreen ? Alignment.End : Alignment.Bottom }) {
      Row().width('100%').height('100%').backgroundColor('#33000000').onClick(() => { this.panel = ''; })
      Column() {
        Row() {
          Text('播放设置').fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
          Blank()
          IconAction({ label: '完成', symbol: $r('sys.symbol.checkmark'), run: () => { this.panel = ''; } })
        }.width('100%')
        Scroll() {
          Column({ space: 10 }) {
            Row() {
              Button('画中画').height(36).fontSize(14).backgroundColor(this.ui.fill)
                .onClick(() => { this.panel = ''; this.pip(); })
              Blank()
              Text('后台播放').fontSize(15).fontColor($r('app.color.ink')).margin({ right: 10 })
              SwitchControl({ label: '后台播放', checked: this.backgroundPlay,
                change: (value: boolean) => { this.backgroundPlay = value; } })
            }.width('100%')
            Text('开启后可在锁屏或切换应用时继续播放').fontSize(13).fontColor($r('app.color.secondary'))
            Divider().color($r('app.color.subtle'))
            Text('播放模式').fontSize(15).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(MODES, (name: string, i: number) => {
                if (this.multiple || i === 0 || i === 2) {
                  this.chip(name, () => this.plan.mode === i, () => this.choose(i))
                }
              })
            }.width('100%')
            Row() {
              Text('定时关闭').fontSize(15).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
              Blank()
              Text(this.plan.remaining ? '剩余 ' + timeLabel(this.plan.remaining) : this.plan.endAfter ? '本集结束后停止' : '')
                .fontColor(this.ui.accent).fontSize(14)
            }.width('100%')
            Flex({ wrap: FlexWrap.Wrap }) {
              this.chip('关闭', () => !this.plan.remaining && !this.plan.endAfter, () => this.plan.schedule(0))
              this.chip('播完本集', () => this.plan.endAfter, () => this.plan.schedule(-1))
              ForEach(MINUTES, (n: number) => {
                this.chip(n + ' 分钟', () => this.plan.minutes === n, () => this.plan.schedule(n))
              })
            }.width('100%')
          }.width('100%').alignItems(HorizontalAlign.Start).padding({ bottom: 12 })
        }.layoutWeight(1).align(Alignment.Top)
      }.width(this.fullscreen ? 360 : '100%').height(this.fullscreen ? '100%' : 412)
        .constraintSize({ maxHeight: this.fullscreen ? '100%' : '72%' }).backgroundColor($r('app.color.surface'))
        .borderRadius(18).padding({ left: 16, right: 16, top: 6 })
        .attributeModifier(new HuiSurface(HuiMaterial.glass(this.ui.immersive)))
        .transition(panelMotion(this.fullscreen))
    }.width('100%').height('100%')
  }
}
