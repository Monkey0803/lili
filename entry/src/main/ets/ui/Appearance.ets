import { HuiTheme, HuiToggle, HuiIconButton } from '@yostar/harmony-ui';

export function appearance(blue: boolean, glass: boolean): HuiTheme {
  return new HuiTheme(blue ? $r('app.color.blue') : $r('app.color.rose'),
    blue ? $r('app.color.blue_fill') : $r('app.color.rose_fill'),
    blue ? $r('app.color.blue_tint') : $r('app.color.rose_tint'), glass, glass, glass);
}

@Component
export struct IconAction {
  @Consume ui: HuiTheme;
  @Prop label: string;
  @Prop symbol: Resource;
  @Prop compact: boolean = false;
  @Prop glass: boolean = true;
  @Prop overVideo: boolean = false;
  @Prop disabled: boolean = false;
  @Prop busy: boolean = false;
  @Prop busyLabel: string = '发送中';
  @Prop selected: boolean = false;
  run: () => void = () => {};

  private isCompact(): boolean {
    return this.compact || (this.glass && !this.overVideo);
  }

  build() {
    HuiIconButton({ compact: this.isCompact(), theme: this.ui, label: this.busy ? this.busyLabel : this.label,
      selected: this.selected,
      disabled: this.disabled || this.busy, glass: this.glass && !this.overVideo && this.ui.immersive, onTap: this.run }) {
      if (this.busy) {
        LoadingProgress().width(20).height(20).color(this.ui.accent)
      } else {
        SymbolGlyph(this.symbol).fontSize(this.isCompact() ? 20 : 21)
          .fontColor([this.overVideo ? Color.White : this.disabled ? $r('app.color.secondary') : this.ui.accent])
          .backgroundColor(this.selected && this.overVideo ? this.ui.accent : Color.Transparent)
          .borderRadius(5)
      }
    }
  }
}

@Component
export struct RetryAction {
  @Consume ui: HuiTheme;
  @Prop message: string;
  @Prop label: string = '重试';
  run: () => void = () => {};

  build() {
    Row({ space: 10 }) {
      Text(this.message).fontColor($r('app.color.secondary')).fontSize(13).flexShrink(1)
      SymbolGlyph($r('sys.symbol.arrow_clockwise')).fontSize(20).fontColor([this.ui.accent])
        .width(44).height(44)
    }.width('100%').justifyContent(FlexAlign.Center)
      .accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
      .accessibilityText(this.message + '，' + this.label).onClick(this.run)
  }
}

@Component
export struct CountAction {
  @Consume ui: HuiTheme;
  @Prop label: string;
  @Prop count: string;
  @Prop symbol: Resource;
  @Prop active: boolean;
  @Prop marked: boolean = false;
  run: () => void = () => {};

  build() {
    Row({ space: 6 }) {
      SymbolGlyph(this.symbol).fontSize(20)
        .fontColor([this.active ? this.ui.accent : $r('app.color.secondary')])
      if (this.marked) {
        SymbolGlyph($r('sys.symbol.checkmark')).fontSize(12).fontColor([this.ui.accent])
      }
      Text(this.count).fontSize(13).maxLines(1).fontColor(this.active ? this.ui.accent : $r('app.color.secondary'))
    }.height(44).justifyContent(FlexAlign.Center)
      .accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
      .accessibilityText(this.label + ' ' + this.count).accessibilitySelected(this.active)
      .onClick(this.run)
  }
}

@Component
export struct ColorChoice {
  @Prop value: string;
  @Prop chosen: boolean;
  @Prop name: string;
  run: () => void = () => {};

  build() {
    Stack() {
      Row().width(26).height(26).borderRadius(13).backgroundColor(this.value)
        .border({ width: 1, color: '#BBC0CA' })
      if (this.chosen) {
        SymbolGlyph($r('sys.symbol.checkmark')).fontSize(16).fontColor([Color.Black])
          .backgroundColor('#CCFFFFFF').borderRadius(9).width(18).height(18)
      }
    }.height(42).width(32).accessibilityText(this.name).accessibilitySelected(this.chosen)
      .accessibilityRole(AccessibilityRoleType.BUTTON).onClick(this.run)
  }
}

@Component
export struct SwitchControl {
  @Consume ui: HuiTheme;
  @Prop checked: boolean;
  @Prop label: string;
  change: (value: boolean) => void = () => {};

  build() {
    HuiToggle({ theme: this.ui, isOn: this.checked, accessibilityLabel: this.label,
      config: { immersive: this.ui.immersive }, onChange: this.change })
  }
}
