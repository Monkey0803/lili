import { Wallpaper } from '../data/Wallpaper';
import { SelectionPulse, countChange } from '../motion/Feedback';
import { Motion, MotionStyle } from 'harmony_motion';
import { preferences } from '@kit.ArkData';
import { PreferenceStore } from '../data/PreferenceStore';
import { HuiModeStore, HuiAppearance, HuiMaterialCapability, HuiTheme, HuiToggle, HuiIconButton } from 'harmony_ui';

export function appearanceStore(context: Context): HuiModeStore {
  return HuiAppearance.preference((): preferences.Preferences =>
    PreferenceStore.open(context));
}

export function appearance(blue: boolean, level: string, enabled: boolean = true): HuiTheme {
  const effects = HuiMaterialCapability.effects(level, enabled);
  const theme = new HuiTheme(blue ? $r('app.color.blue') : $r('app.color.rose'),
    blue ? $r('app.color.blue_fill') : $r('app.color.rose_fill'),
    blue ? $r('app.color.blue_tint') : $r('app.color.rose_tint'), effects.immersive, effects.light, effects.point);
  theme.materialEnabled = enabled;
  theme.materialLevel = level;
  return theme;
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
        LoadingProgress().width($r('app.float.hui_size_20')).height($r('app.float.hui_size_20')).color(this.ui.accent)
      } else {
        SymbolGlyph(this.symbol).fontSize(this.isCompact() ? $r('app.float.hui_icon_20') : $r('app.float.hui_icon_size'))
          .fontColor([this.overVideo ? Color.White : this.disabled ? $r('app.color.secondary') : this.ui.accent])
          .backgroundColor(this.selected && this.overVideo ? this.ui.accent : Color.Transparent)
          .borderRadius($r('app.float.hui_radius_badge'))
          .transition(Motion.state(MotionStyle.Quick))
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
    Row({ space: $r('app.float.hui_space_dense') }) {
      Text(this.message).fontColor($r('app.color.secondary')).fontSize($r('app.float.hui_font_size_caption')).flexShrink(1)
      SymbolGlyph($r('sys.symbol.arrow_clockwise')).fontSize($r('app.float.hui_icon_20')).fontColor([this.ui.accent])
        .width($r('app.float.hui_control_small')).height($r('app.float.hui_control_small'))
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
    Row({ space: $r('app.float.hui_space_compact') }) {
      SelectionPulse({ selected: this.active }) {
        SymbolGlyph(this.symbol).fontSize($r('app.float.hui_icon_20'))
          .fontColor([this.active ? this.ui.accent : $r('app.color.secondary')])
      }
      if (this.marked) {
        SymbolGlyph($r('sys.symbol.checkmark')).fontSize($r('app.float.hui_icon_12')).fontColor([this.ui.accent])
      }
      Stack() {
        ForEach([this.count], (value: string) => {
          Text(value).fontSize($r('app.float.hui_font_size_caption')).maxLines(1)
            .fontColor(this.active ? this.ui.accent : $r('app.color.secondary'))
            .transition(countChange())
        }, (value: string) => value)
      }.clip(true)
    }.height($r('app.float.hui_control_small')).justifyContent(FlexAlign.Center)
      .accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
      .stateStyles({
        pressed: { .opacity(0.72) },
        normal: { .opacity(1) }
      })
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
      Row().width($r('app.float.hui_size_26')).height($r('app.float.hui_size_26')).borderRadius($r('app.float.hui_radius_round_13')).backgroundColor(this.value)
        .border({ width: 1, color: $r('app.color.hui_overlay_knob_edge') })
      if (this.chosen) {
        SymbolGlyph($r('sys.symbol.checkmark')).fontSize($r('app.float.hui_icon_16')).fontColor([Color.Black])
          .backgroundColor($r('app.color.hui_overlay_knob')).borderRadius($r('app.float.hui_radius_thumbnail')).width($r('app.float.hui_size_18')).height($r('app.float.hui_size_18'))
      }
    }.height($r('app.float.hui_size_42')).width($r('app.float.hui_size_32')).accessibilityText(this.name).accessibilitySelected(this.chosen)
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

export function wallpaperSurface(visible: boolean): ResourceColor {
  return visible ? $r('app.color.wallpaper_surface') : $r('app.color.surface');
}

export function wallpaperInset(visible: boolean): ResourceColor {
  return visible ? $r('app.color.wallpaper_inset') : $r('app.color.start');
}

// Only the reading area needs a contrast layer. Keep existing unpainted surfaces clear without a wallpaper.
export function readingSurface(visible: boolean): ResourceColor {
  return visible ? $r('app.color.wallpaper_reading') : Color.Transparent;
}

export function wallpaperPadding(visible: boolean, bottom: boolean = false): Padding {
  if (!visible) { return {}; }
  return { left: $r('app.float.hui_space_s'), right: $r('app.float.hui_space_s'),
    bottom: bottom ? $r('app.float.hui_space_s') : 0 };
}

@Component
export struct WallpaperBackground {
  @Prop uri: string;
  @Prop transparency: number;
  @Prop coverHeight: number = 0;

  build() {
    if (this.uri) {
      Image(this.uri).objectFit(ImageFit.Cover).width('100%').height(this.coverHeight || '100%')
        .opacity((100 - this.transparency) / 100)
        .draggable(false).hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
    }
  }
}

@Component
export struct PageWallpaper {
  @Consume wallpaper: Wallpaper;
  @Consume wallpaperHeight: number;

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      WallpaperBackground({ uri: this.wallpaper.uri, transparency: this.wallpaper.transparency,
        coverHeight: this.wallpaperHeight })
    }.width('100%').height('100%').clip(true)
      .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
  }
}
