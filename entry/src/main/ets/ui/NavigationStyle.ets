import { SymbolGlyphModifier } from '@kit.ArkUI';
import { HdsTabsAttribute } from '@kit.UIDesignKit';
import { huiFloatingTabs, HuiMaterialCapability } from '@yostar/harmony-ui';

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
