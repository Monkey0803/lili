import { MINUTES, MODES, PlayPlan } from './PlayPlan';
import { timeLabel } from '../data/Bili';

const PINK: string = '#E93669';
const INK: string = '#191D2A';
@Component
export struct PlaySheet {
  @ObjectLink plan: PlayPlan;
  @Prop fullscreen: boolean;
  @Prop multiple: boolean;
  @Link panel: string;
  @Link backgroundPlay: boolean;
  choose: (mode: number) => void = () => {};
  pip: () => void = () => {};

  @Builder
  chip(label: string, selected: () => boolean, press: () => void) {
    Text(label).fontSize(14).fontColor(selected() ? PINK : INK).height(36)
      .padding({ left: 11, right: 11 }).borderRadius(12).margin({ right: 6, bottom: 8 })
      .backgroundColor(selected() ? '#FFEAF0' : '#F1F3F8').onClick(press)
  }

  build() {
    Stack({ alignContent: this.fullscreen ? Alignment.End : Alignment.Bottom }) {
      Row().width('100%').height('100%').backgroundColor('#33000000').onClick(() => { this.panel = ''; })
      Column() {
        Row() {
          Text('播放设置').fontSize(18).fontWeight(FontWeight.Bold).fontColor(INK)
          Blank()
          Text('完成').height(44).fontColor(PINK).onClick(() => { this.panel = ''; })
        }.width('100%')
        Scroll() {
          Column({ space: 10 }) {
            Row() {
              Button('画中画').height(36).fontSize(14).backgroundColor(PINK)
                .onClick(() => { this.panel = ''; this.pip(); })
              Blank()
              Text('后台播放').fontSize(15).fontColor(INK).margin({ right: 10 })
              Toggle({ type: ToggleType.Switch, isOn: this.backgroundPlay }).selectedColor(PINK)
                .onChange((value: boolean) => { this.backgroundPlay = value; })
            }.width('100%')
            Text('开启后可在锁屏或切换应用时继续播放').fontSize(13).fontColor('#697185')
            Divider().color('#ECEEF4')
            Text('播放模式').fontSize(15).fontWeight(FontWeight.Medium).fontColor(INK)
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(MODES, (name: string, i: number) => {
                if (this.multiple || i === 0 || i === 2) {
                  this.chip(name, () => this.plan.mode === i, () => this.choose(i))
                }
              })
            }.width('100%')
            Row() {
              Text('定时关闭').fontSize(15).fontWeight(FontWeight.Medium).fontColor(INK)
              Blank()
              Text(this.plan.remaining ? '剩余 ' + timeLabel(this.plan.remaining) : this.plan.endAfter ? '本集结束后停止' : '')
                .fontColor(PINK).fontSize(14)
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
        .constraintSize({ maxHeight: this.fullscreen ? '100%' : '72%' }).backgroundColor(Color.White)
        .borderRadius(18).padding({ left: 16, right: 16, top: 6 })
    }.width('100%').height('100%')
  }
}
