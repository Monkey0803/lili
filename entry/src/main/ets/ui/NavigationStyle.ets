import { SymbolGlyphModifier } from '@kit.ArkUI';
import { HdsTabsAttribute, HdsNavigationTitleBarOptions, TitleBarContentOptions, ScrollEffectType } from '@kit.UIDesignKit';
import { huiFloatingTabs, HuiMaterialCapability, HuiTheme, huiTitleStyle } from '@yostar/harmony-ui';

export function bottomItem(icon: Resource, label: string, accent: ResourceColor): BottomTabBarStyle {
  const inactive = $r('app.color.secondary');
  const symbol: TabBarSymbol = {
    normal: new SymbolGlyphModifier(icon).fontColor([inactive]),
    selected: new SymbolGlyphModifier(icon).fontColor([accent])
  };
  return new BottomTabBarStyle(symbol, label).labelStyle({ selectedColor: accent, unselectedColor: inactive });
}

export class FloatingTabs implements AttributeModifier<HdsTabsAttribute> {
  private bottom: number;
  private glass: boolean;
  constructor(bottom: number, glass: boolean) { this.bottom = bottom; this.glass = glass; }

  applyNormalAttribute(tabs: HdsTabsAttribute): void {
    tabs.barFloatingStyle(huiFloatingTabs(this.bottom,
      HuiMaterialCapability.params('immersive', 'adaptive', this.glass)));
    tabs.barBackgroundColor(this.glass ? Color.Transparent : $r('app.color.surface'));
  }
}

export const TITLE_HEIGHT: number = 56;

export function titleOptions(theme: HuiTheme, title: string, builder?: CustomBuilder): HdsNavigationTitleBarOptions {
  const glass = theme.immersive && HuiMaterialCapability.materialUsable();
  const content: TitleBarContentOptions = { title: { mainTitle: title } };
  if (builder) { content.stackBuilder = builder; }
  return {
    avoidLayoutSafeArea: true,
    enableComponentSafeArea: false,
    content: content,
    style: huiTitleStyle({
      foreground: $r('app.color.ink'),
      backdrop: { backgroundColor: glass ? $r('app.color.navigation_scrim') : $r('app.color.start') },
      scrolls: true, effect: ScrollEffectType.GRADIENT_BLUR, start: 0, end: 20,
      material: HuiMaterialCapability.params('immersive', 'adaptive', glass)
    })
  };
}
