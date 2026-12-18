import { HuiTheme, HuiToggle, HuiIconButton } from '@yostar/harmony-ui';

export function appearance(blue: boolean, glass: boolean): HuiTheme {
  return new HuiTheme(blue ? $r('app.color.blue') : $r('app.color.rose'),
    blue ? $r('app.color.blue_fill') : $r('app.color.rose_fill'),
    blue ? $r('app.color.blue_tint') : $r('app.color.rose_tint'), glass, glass, glass);
}

export function panelMotion(side: boolean): TransitionEffect {
  return TransitionEffect.move(side ? TransitionEdge.END : TransitionEdge.BOTTOM)
    .animation({ duration: 220, curve: Curve.EaseOut });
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
  run: () => void = () => {};

  private isCompact(): boolean {
    return this.compact || (this.glass && !this.overVideo);
  }

  build() {
    HuiIconButton({ compact: this.isCompact(), theme: this.ui, label: this.busy ? '发送中' : this.label,
      disabled: this.disabled || this.busy, glass: this.glass && !this.overVideo && this.ui.immersive, onTap: this.run }) {
      if (this.busy) {
        LoadingProgress().width(20).height(20).color(this.ui.accent)
      } else {
        SymbolGlyph(this.symbol).fontSize(this.isCompact() ? 20 : 21)
          .fontColor([this.overVideo ? Color.White : this.disabled ? $r('app.color.secondary') : this.ui.accent])
      }
    }
  }
}

@Component
export struct CountAction {
  @Consume ui: HuiTheme;
  @Prop label: string;
  @Prop count: string;
  @Prop symbol: Resource;
  @Prop active: boolean;
  run: () => void = () => {};

  build() {
    Row({ space: 6 }) {
      SymbolGlyph(this.symbol).fontSize(20)
        .fontColor([this.active ? this.ui.accent : $r('app.color.secondary')])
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
