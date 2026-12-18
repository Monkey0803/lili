import { COLORS, Composer, DanmakuStyle } from './Danmaku';
import { timeLabel } from '../data/Bili';

const PINK: string = '#E93669';
const INK: string = '#191D2A';

@Component
export struct DanmakuSheet {
  @ObjectLink model: DanmakuStyle;
  @ObjectLink composer: Composer;
  @Prop fullscreen: boolean;
  @Prop uid: string;
  @Link panel: string;
  @State keyword: string = '';
  @State warning: string = '';
  apply: () => void = () => {};
  reset: () => void = () => {};
  sent: () => void = () => {};
  login: () => void = () => {};

  private async send(): Promise<void> {
    if (await this.composer.send(this.uid, this.model)) { this.sent(); }
  }

  private add(): void {
    const word = this.keyword.trim();
    if (!word) { return; }
    if (this.model.blocked.some((s: string) => s.toLowerCase() === word.toLowerCase())) {
      this.warning = '已屏蔽该关键词';
      return;
    }
    if (this.model.blocked.length >= 50) { this.warning = '最多添加 50 个关键词'; return; }
    this.model.blocked = this.model.blocked.concat([word]);
    this.keyword = '';
    this.warning = '';
    this.apply();
  }

  @Builder
  adjust(name: string, value: () => number, min: number, max: number, step: number, unit: string, update: (n: number) => void) {
    Row() {
      Text(name).fontSize(14).fontColor(INK).width(64)
      Slider({ value: value(), min: min, max: max, step: step }).layoutWeight(1).selectedColor(PINK)
        .blockSize({ width: 16, height: 16 }).onChange((n: number) => { update(Math.round(n)); this.apply(); })
      Text(value() + unit).width(48).fontSize(13).fontColor(PINK).textAlign(TextAlign.End)
    }.width('100%').height(42)
  }

  @Builder
  settings() {
    Row() {
      Text('只显示白色弹幕').fontSize(14).fontColor(INK)
      Blank()
      Toggle({ type: ToggleType.Switch, isOn: this.model.white }).selectedColor(PINK)
        .onChange((v: boolean) => { this.model.white = v; this.apply(); })
    }.height(40).width('100%')
    this.adjust('字号', () => this.model.size, 12, 28, 2, ' vp', (n: number) => { this.model.size = n; })
    this.adjust('透明度', () => 100 - this.model.opacity, 0, 90, 5, '%', (n: number) => { this.model.opacity = 100 - n; })
    this.adjust('显示区域', () => this.model.area, 20, 100, 10, '%', (n: number) => { this.model.area = n; })
    this.adjust('滚动速度', () => this.model.speed, 50, 200, 10, '%', (n: number) => { this.model.speed = n; })
    Divider().color('#ECEEF4')
    Row() {
      Text('关键词屏蔽').fontWeight(FontWeight.Medium).fontColor(INK).fontSize(15)
      Blank()
      Text('重置显示').fontColor(PINK).height(36).fontSize(13).onClick(this.reset)
    }.width('100%')
    Row({ space: 8 }) {
      TextInput({ text: this.keyword, placeholder: '输入关键词，忽略英文大小写' }).height(38)
        .fontSize(14).layoutWeight(1).maxLength(30)
        .onChange((s: string) => { this.keyword = s; this.warning = ''; }).onSubmit(() => this.add())
      Button('添加').height(36).fontSize(14).backgroundColor(PINK).enabled(!!this.keyword.trim()).onClick(() => this.add())
    }.width('100%')
    if (this.warning) { Text(this.warning).fontColor(PINK).fontSize(13) }
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(this.model.blocked, (word: string) => {
        Text(word + '  ×').fontSize(14).fontColor('#5C6375').padding(9).borderRadius(12)
          .backgroundColor('#EFF1F6').margin({ right: 6, top: 6 }).onClick(() => {
            this.model.blocked = this.model.blocked.filter((s: string) => s !== word);
            this.warning = '';
            this.apply();
          })
      }, (s: string) => s)
    }.width('100%')
  }

  @Builder
  compose() {
    TextInput({ text: this.composer.draft, placeholder: '在 ' + timeLabel(this.composer.at / 1000) + ' 发送弹幕' })
      .height(42).fontSize(15).maxLength(100).enabled(!this.composer.busy)
      .onChange((s: string) => { this.composer.draft = s; this.composer.error = ''; })
    Text(this.composer.draft || '弹幕预览').fontColor(this.model.color).fontSize(this.model.small ? 14 : 18)
      .fontWeight(FontWeight.Bold).backgroundColor('#202431').height(48).width('100%').borderRadius(10)
      .maxLines(1).padding({ left: 12, right: 12 }).textOverflow({ overflow: TextOverflow.Ellipsis })
    Row() {
      ForEach(COLORS, (color: string) => {
        Text(this.model.color === color ? '✓' : '').fontColor('#202431').textAlign(TextAlign.Center)
          .width(29).height(29).borderRadius(15).backgroundColor(color)
          .border({ width: 1, color: '#CCD1DE' }).onClick(() => { this.model.color = color; this.apply(); })
      })
    }.width('100%').justifyContent(FlexAlign.SpaceBetween).height(42).enabled(!this.composer.busy)
    Row({ space: 14 }) {
      Text('标准').fontColor(this.model.small ? INK : PINK).height(40)
        .onClick(() => { this.model.small = false; this.apply(); })
      Text('小字').fontColor(this.model.small ? PINK : INK).height(40)
        .onClick(() => { this.model.small = true; this.apply(); })
      Blank()
      Text(timeLabel(this.composer.at / 1000)).fontColor('#697185').fontSize(13)
      if (this.uid) {
        Button(this.composer.busy ? '发送中' : '发送').backgroundColor(PINK).height(36).fontSize(14)
          .enabled(!!this.composer.draft.trim()).onClick(() => this.send())
      } else {
        Button('去登录').backgroundColor(PINK).height(36).fontSize(14)
          .onClick(() => { this.panel = ''; this.login(); })
      }
    }.width('100%').enabled(!this.composer.busy)
    if (!this.uid || this.composer.error) {
      Text(this.composer.error || '登录后可发送，前往登录将退出播放并清除草稿。')
        .fontColor('#697185').fontSize(13).width('100%')
    }
  }

  build() {
    Stack({ alignContent: this.fullscreen ? Alignment.End : Alignment.Bottom }) {
      Row().width('100%').height('100%').backgroundColor('#22000000').onClick(() => { this.panel = ''; })
      Column() {
        Row() {
          Text(this.panel).fontColor(INK).fontWeight(FontWeight.Bold).fontSize(18)
          Blank()
          Text('完成').height(42).fontColor(PINK).fontSize(15).onClick(() => { this.panel = ''; })
        }.width('100%')
        Scroll() {
          Column({ space: 6 }) {
            if (this.panel === '发弹幕') { this.compose() }
            else { this.settings() }
          }.width('100%').padding({ bottom: 14 })
        }.layoutWeight(1).width('100%').align(Alignment.Top)
      }.width(this.fullscreen ? 330 : '100%').height(this.fullscreen ? '100%' : this.panel === '发弹幕' ? 318 : 480)
        .constraintSize({ maxHeight: this.fullscreen ? '100%' : '70%' })
        .padding({ left: 16, right: 16, top: 6 }).borderRadius(18).backgroundColor(Color.White)
    }.width('100%').height('100%')
  }
}
