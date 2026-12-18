import { HuiTheme, MenuItemSpec, MenuSpec } from '@yostar/harmony-ui';

@Component
export struct MenuLabel {
  @Consume ui: HuiTheme;
  @Prop label: string;

  build() {
    Row({ space: 6 }) {
      Text(this.label).fontSize(14).fontColor(this.ui.accent)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
      SymbolGlyph($r('sys.symbol.chevron_down')).fontSize(14).fontColor([this.ui.accent])
    }.height(44).accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
      .accessibilityText(this.label)
  }
}

@Component
export struct MoreMenuIcon {
  @Consume ui: HuiTheme;
  @Prop label: string;

  build() {
    SymbolGlyph($r('sys.symbol.more')).fontSize(21).fontColor([this.ui.accent]).width(44).height(44)
      .accessibilityText(this.label).accessibilityRole(AccessibilityRoleType.BUTTON)
  }
}

export function choiceMenu(labels: string[], selected: number, pick: (index: number) => void,
  selectedIcon?: Resource): MenuSpec {
  return MenuSpec.fromItems(labels.map((label: string, index: number) => {
    const item = new MenuItemSpec('choice:' + index, label, () => pick(index));
    if (index !== selected) { return item; }
    if (selectedIcon) { item.withIcon(selectedIcon); }
    return item.markSelected();
  }));
}

// 以可用内容宽度判断，分屏时也能保留足够的点击空间。
export const COMPACT_MENU_WIDTH: number = 360;
