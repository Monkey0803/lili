import { HuiSurface, HuiMaterial, HuiTheme, HuiSlider, HuiButton, HuiTextInput } from '@yostar/harmony-ui';
import { ColorChoice, panelMotion, IconAction, SwitchControl } from '../ui/Appearance';
import { COLORS, Composer, DanmakuStyle } from './Danmaku';
import { timeLabel } from '../data/Bili';

@Component
export struct DanmakuSheet {
  @Consume ui: HuiTheme;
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
      Text(name).fontSize(14).fontColor($r('app.color.ink')).width(64)
      HuiSlider({ theme: this.ui, value: value(), min: min, max: max, step: step,
        config: { selectedColor: this.ui.accent, immersive: this.ui.immersive },
        onChange: (n: number) => { update(Math.round(n)); this.apply(); } }).layoutWeight(1)
      Text(value() + unit).width(48).fontSize(13).fontColor(this.ui.accent).textAlign(TextAlign.End)
    }.width('100%').height(42)
  }

  @Builder
  settings() {
    Row() {
      Text('只显示白色弹幕').fontSize(14).fontColor($r('app.color.ink'))
      Blank()
      SwitchControl({ label: '只显示白色弹幕', checked: this.model.white,
        change: (v: boolean) => { this.model.white = v; this.apply(); } })
    }.height(40).width('100%')
    this.adjust('字号', () => this.model.size, 12, 28, 2, ' vp', (n: number) => { this.model.size = n; })
    this.adjust('透明度', () => 100 - this.model.opacity, 0, 90, 5, '%', (n: number) => { this.model.opacity = 100 - n; })
    this.adjust('显示区域', () => this.model.area, 20, 100, 10, '%', (n: number) => { this.model.area = n; })
    this.adjust('滚动速度', () => this.model.speed, 50, 200, 10, '%', (n: number) => { this.model.speed = n; })
    Divider().color($r('app.color.subtle'))
    Row() {
      Text('关键词屏蔽').fontWeight(FontWeight.Medium).fontColor($r('app.color.ink')).fontSize(15)
      Blank()
      Text('重置显示').fontColor(this.ui.accent).height(36).fontSize(13).onClick(this.reset)
    }.width('100%')
    Row({ space: 8 }) {
      HuiTextInput({ theme: this.ui, text: this.keyword, placeholder: '输入关键词，忽略英文大小写', limit: 30,
        onChange: (s: string) => { this.keyword = s; this.warning = ''; }, onSubmit: () => this.add() }).layoutWeight(1)
      IconAction({ glass: false, label: '添加屏蔽词', symbol: $r('sys.symbol.plus'), disabled: !this.keyword.trim(), run: () => this.add() })
    }.width('100%')
    if (this.warning) { Text(this.warning).fontColor(this.ui.accent).fontSize(13) }
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(this.model.blocked, (word: string) => {
        Row({ space: 6 }) {
          Text(word).fontSize(14).fontColor($r('app.color.secondary'))
          SymbolGlyph($r('sys.symbol.xmark')).fontSize(13).fontColor([$r('app.color.secondary')])
        }.accessibilityText('移除屏蔽词 ' + word).padding(9).borderRadius(12)
          .backgroundColor($r('app.color.subtle')).margin({ right: 6, top: 6 }).onClick(() => {
            this.model.blocked = this.model.blocked.filter((s: string) => s !== word);
            this.warning = '';
            this.apply();
          })
      }, (s: string) => s)
    }.width('100%')
  }

  @Builder
  compose() {
    HuiTextInput({ theme: this.ui, text: this.composer.draft, placeholder: '在 ' + timeLabel(this.composer.at / 1000) + ' 发送弹幕',
      limit: 100, disabled: this.composer.busy, onChange: (s: string) => { this.composer.draft = s; this.composer.error = ''; } })
    Text(this.composer.draft || '弹幕预览').fontColor(this.model.color).fontSize(this.model.small ? 14 : 18)
      .fontWeight(FontWeight.Bold).backgroundColor('#202431').height(48).width('100%').borderRadius(10)
      .maxLines(1).padding({ left: 12, right: 12 }).textOverflow({ overflow: TextOverflow.Ellipsis })
    Row() {
      ForEach(COLORS, (color: string, index: number) => {
        ColorChoice({ value: color, chosen: this.model.color === color,
          name: ['白色', '红色', '橙色', '黄色', '绿色', '蓝色', '紫色', '粉色'][index],
          run: () => { this.model.color = color; this.apply(); } })
      })
    }.width('100%').justifyContent(FlexAlign.SpaceBetween).height(42).enabled(!this.composer.busy)
    Row({ space: 14 }) {
      Text('标准').fontColor(this.model.small ? $r('app.color.ink') : this.ui.accent).height(40)
        .onClick(() => { this.model.small = false; this.apply(); })
      Text('小字').fontColor(this.model.small ? this.ui.accent : $r('app.color.ink')).height(40)
        .onClick(() => { this.model.small = true; this.apply(); })
      Blank()
      Text(timeLabel(this.composer.at / 1000)).fontColor($r('app.color.secondary')).fontSize(13)
      if (this.uid) {
        IconAction({ glass: false, label: '发送', symbol: $r('sys.symbol.paperplane_fill'), busy: this.composer.busy,
              disabled: !this.composer.draft.trim(), run: () => this.send() })
      } else {
        HuiButton({ theme: this.ui, label: '去登录',
          compact: true, onTap: () => { this.panel = ''; this.login(); } })
      }
    }.width('100%').enabled(!this.composer.busy)
    if (!this.uid || this.composer.error) {
      Text(this.composer.error || '登录后可发送，前往登录将退出播放并清除草稿。')
        .fontColor($r('app.color.secondary')).fontSize(13).width('100%')
    }
  }

  build() {
    Stack({ alignContent: this.fullscreen ? Alignment.End : Alignment.Bottom }) {
      Row().width('100%').height('100%').backgroundColor('#22000000').onClick(() => { this.panel = ''; })
      Column() {
        Row() {
          Text(this.panel).fontColor($r('app.color.ink')).fontWeight(FontWeight.Bold).fontSize(18)
          Blank()
          IconAction({ glass: false, label: '完成', symbol: $r('sys.symbol.checkmark'), run: () => { this.panel = ''; } })
        }.width('100%')
        Scroll() {
          Column({ space: 6 }) {
            if (this.panel === '发弹幕') { this.compose() }
            else { this.settings() }
          }.width('100%').padding({ bottom: 14 })
        }.layoutWeight(1).width('100%').align(Alignment.Top)
      }.width(this.fullscreen ? 330 : '100%').height(this.fullscreen ? '100%' : this.panel === '发弹幕' ? 318 : 480)
        .constraintSize({ maxHeight: this.fullscreen ? '100%' : '70%' })
        .padding({ left: 16, right: 16, top: 6 }).borderRadius(18).backgroundColor($r('app.color.surface'))
        .attributeModifier(new HuiSurface(HuiMaterial.glass(this.ui.immersive)))
        .transition(panelMotion(this.fullscreen))
    }.width('100%').height('100%')
  }
}
