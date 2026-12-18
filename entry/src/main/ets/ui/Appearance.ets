import { uiMaterial } from '@kit.ArkUI';
import { deviceInfo } from '@kit.BasicServicesKit';
import { HuiMaterialCapability, HuiTheme, HuiMaterial, HuiSurface, HuiIconButton } from '@yostar/harmony-ui';

// 系统设置可能在应用退到后台时改变。
export function materialEnabled(): boolean {
  if (!deviceInfo.apiAvailable('26.0.0') || !HuiMaterialCapability.glassSupported()) { return false; }
  try { return uiMaterial.getMaterialInfo().state !== uiMaterial.MaterialState.DISABLE; }
  catch (_) { return false; }
}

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
  @Prop overVideo: boolean = false;
  @Prop disabled: boolean = false;
  @Prop busy: boolean = false;
  run: () => void = () => {};

  build() {
    HuiIconButton({ theme: this.ui, label: this.busy ? '发送中' : this.label,
      disabled: this.disabled || this.busy, glass: false, onTap: this.run }) {
      if (this.busy) {
        LoadingProgress().width(20).height(20).color(this.ui.accent)
      } else {
        SymbolGlyph(this.symbol).fontSize(21)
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

// API 26 上 HuiToggle 会在一次触摸中连续回报新旧值。保留原生开关，复用主题和系统材质。
@Component
export struct SwitchControl {
  @Consume ui: HuiTheme;
  @Prop checked: boolean;
  @Prop label: string;
  change: (value: boolean) => void = () => {};

  build() {
    Toggle({ type: ToggleType.Switch, isOn: this.checked })
      .selectedColor(this.ui.fill)
      .attributeModifier(new HuiSurface(HuiMaterial.toggle(this.ui.immersive)))
      .accessibilityText(this.label)
      .onChange((value: boolean) => {
        if (value !== this.checked) { this.change(value); }
      })
  }
}
