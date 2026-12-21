import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { HuiSheetHeader, HuiTheme, HuiSlider, HuiButton, HuiChoiceChip, HuiTextInput } from 'harmony_ui';
import { ColorChoice, IconAction, SwitchControl } from '../ui/Appearance';
import { COLORS, Composer, DanmakuStyle } from './Danmaku';
import { timeLabel } from '../data/Bili';

@Component
export struct DanmakuSheet {
  @Consume ui: HuiTheme;
  @ObjectLink model: DanmakuStyle;
  @ObjectLink composer: Composer;
  @Prop uid: string;
  @Link panel: string;
  @Prop title: string = '弹幕设置';
  @Prop inlineSend: boolean = false;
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
      Text(name).fontSize($r('app.float.hui_font_size_section')).fontColor($r('app.color.ink')).width($r('app.float.hui_size_64'))
      HuiSlider({ theme: this.ui, value: value(), min: min, max: max, step: step,
        config: { selectedColor: this.ui.accent, immersive: this.ui.immersive },
        onChange: (n: number) => { update(Math.round(n)); this.apply(); } }).layoutWeight(1)
      Text(value() + unit).width($r('app.float.hui_tap_target_size')).fontSize($r('app.float.hui_font_size_caption')).fontColor(this.ui.accent).textAlign(TextAlign.End)
    }.width('100%').height($r('app.float.hui_size_42'))
  }

  @Builder
  settings() {
    Row() {
      Text('弹幕显示').fontWeight(FontWeight.Medium).fontColor($r('app.color.ink')).fontSize($r('app.float.hui_font_size_compact'))
      Blank()
      Text('重置显示').fontColor(this.ui.accent).height($r('app.float.hui_control_small')).accessibilityRole(AccessibilityRoleType.BUTTON).fontSize($r('app.float.hui_font_size_caption')).onClick(this.reset)
    }.width('100%')
    Row() {
      Text('只显示白色弹幕').fontSize($r('app.float.hui_font_size_section')).fontColor($r('app.color.ink'))
      Blank()
      SwitchControl({ label: '只显示白色弹幕', checked: this.model.white,
        change: (v: boolean) => { this.model.white = v; this.apply(); } })
    }.height($r('app.float.hui_control_compact')).width('100%')
    this.adjust('字号', () => this.model.size, 12, 28, 2, ' vp', (n: number) => { this.model.size = n; })
    this.adjust('透明度', () => 100 - this.model.opacity, 0, 90, 5, '%', (n: number) => { this.model.opacity = 100 - n; })
    this.adjust('显示区域', () => this.model.area, 20, 100, 10, '%', (n: number) => { this.model.area = n; })
    this.adjust('滚动速度', () => this.model.speed, 50, 200, 10, '%', (n: number) => { this.model.speed = n; })
    Divider().color($r('app.color.subtle'))
    Text('关键词屏蔽').width('100%').fontWeight(FontWeight.Medium).fontColor($r('app.color.ink')).fontSize($r('app.float.hui_font_size_compact'))
    Row({ space: $r('app.float.hui_space_s') }) {
      HuiTextInput({ theme: this.ui, text: this.keyword, placeholder: '输入关键词，忽略英文大小写', limit: 30,
        onChange: (s: string) => { this.keyword = s; this.warning = ''; }, onSubmit: () => this.add() }).layoutWeight(1)
      IconAction({ glass: false, label: '添加屏蔽词', symbol: $r('sys.symbol.plus'), disabled: !this.keyword.trim(), run: () => this.add() })
    }.width('100%')
    if (this.warning) { Text(this.warning).fontColor(this.ui.accent).fontSize($r('app.float.hui_font_size_caption')) }
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(this.model.blocked, (word: string) => {
        Row({ space: $r('app.float.hui_space_compact') }) {
          Text(word).fontSize($r('app.float.hui_font_size_section')).fontColor($r('app.color.secondary'))
          SymbolGlyph($r('sys.symbol.xmark')).fontSize($r('app.float.hui_icon_14')).fontColor([$r('app.color.secondary')])
        }.accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
          .accessibilityText('移除屏蔽词 ' + word).padding($r('app.float.hui_space_s')).borderRadius($r('app.float.hui_radius_media'))
          .backgroundColor($r('app.color.subtle')).margin({ right: $r('app.float.hui_space_compact'), top: $r('app.float.hui_space_compact') }).onClick(() => {
            this.model.blocked = this.model.blocked.filter((s: string) => s !== word);
            this.warning = '';
            this.apply();
          })
      }, (s: string) => s)
    }.width('100%')
  }

  @Builder
  sendButton() {
    IconAction({ glass: false, label: '发送', symbol: $r('sys.symbol.paperplane_fill'), busy: this.composer.busy,
      disabled: !this.composer.draft.trim(), run: () => this.send() })
  }

  @Builder
  compose() {
    Row({ space: $r('app.float.hui_space_s') }) {
      HuiTextInput({ theme: this.ui, text: this.composer.draft, placeholder: '在 ' + timeLabel(this.composer.at / 1000) + ' 发送弹幕',
        limit: 100, disabled: this.composer.busy, onChange: (s: string) => { this.composer.draft = s; this.composer.error = ''; } })
        .layoutWeight(1)
      if (this.inlineSend && this.uid) { this.sendButton() }
    }.width('100%').enabled(!this.composer.busy)
    Text(this.composer.draft || '弹幕预览').fontColor(this.model.color).fontSize(this.model.small ? 14 : 18)
      .fontWeight(FontWeight.Bold).backgroundColor($r('app.color.hui_overlay_danmaku_preview')).height($r('app.float.hui_tap_target_size')).width('100%').borderRadius($r('app.float.hui_radius_media'))
      .maxLines(1).padding({ left: $r('app.float.hui_space_m'), right: $r('app.float.hui_space_m') }).textOverflow({ overflow: TextOverflow.Ellipsis })
    Row() {
      ForEach(COLORS, (color: string, index: number) => {
        ColorChoice({ value: color, chosen: this.model.color === color,
          name: ['白色', '红色', '橙色', '黄色', '绿色', '蓝色', '紫色', '粉色'][index],
          run: () => { this.model.color = color; this.apply(); } })
      })
    }.width('100%').justifyContent(FlexAlign.SpaceBetween).height($r('app.float.hui_size_42')).enabled(!this.composer.busy)
    Row({ space: $r('app.float.hui_space_compact') }) {
      HuiChoiceChip({ theme: this.ui, label: '标准', selected: !this.model.small, compact: true,
        onPick: () => { this.model.small = false; this.apply(); } })
      HuiChoiceChip({ theme: this.ui, label: '小字', selected: this.model.small, compact: true,
        onPick: () => { this.model.small = true; this.apply(); } })
      Blank()
      Text(timeLabel(this.composer.at / 1000)).fontColor($r('app.color.secondary')).fontSize($r('app.float.hui_font_size_caption'))
      if (this.uid) {
        if (!this.inlineSend) { this.sendButton() }
      } else {
        HuiButton({ theme: this.ui, label: '去登录',
          compact: true, onTap: () => { this.panel = ''; this.login(); } })
      }
    }.width('100%').enabled(!this.composer.busy)
    if (!this.uid || this.composer.error) {
      Text(this.composer.error || '登录后可发送，前往登录将退出播放并清除草稿。')
        .fontColor($r('app.color.secondary')).fontSize($r('app.float.hui_font_size_caption')).width('100%')
    }
  }

  build() {
    Column() {
      HuiSheetHeader({ theme: this.ui, title: this.title, locked: this.composer.busy,
        close: () => { this.panel = ''; } })
      Scroll() {
        Column({ space: $r('app.float.hui_space_compact') }) {
          if (this.title === '发弹幕') { this.compose() }
          else { this.settings() }
        }.width('100%').padding({ bottom: $r('app.float.hui_space_m') })
      }.scrollBar(BarState.Off).layoutWeight(1).width('100%').align(Alignment.Top)
        .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
    }.width('100%').height('100%').padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') })
  }
}
