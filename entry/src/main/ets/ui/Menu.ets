import { HuiTheme, MenuItemSpec, MenuSpec } from 'harmony_ui';

// Reserve the rest of each preference row for the setting name.
export const PREFERENCE_VALUE_MAX: string = '55%';

@Component
export struct MenuLabel {
  @Consume ui: HuiTheme;
  @Prop label: string;
  @Prop compact: boolean = false;

  build() {
    Row({ space: $r('app.float.hui_space_compact') }) {
      Text(this.label).fontSize($r('app.float.hui_font_size_section')).fontColor(this.ui.accent)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
        .textAlign(TextAlign.End)
      SymbolGlyph($r('sys.symbol.chevron_down')).fontSize($r('app.float.hui_icon_14')).fontColor([this.ui.accent])
    }.height(this.compact ? 'auto' : $r('app.float.hui_control_small')).accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
      .accessibilityText(this.label)
  }
}

@Component
export struct MoreMenuIcon {
  @Consume ui: HuiTheme;
  @Prop label: string;

  build() {
    SymbolGlyph($r('sys.symbol.more')).fontSize($r('app.float.hui_icon_size')).fontColor([this.ui.accent]).width($r('app.float.hui_control_small')).height($r('app.float.hui_control_small'))
      .accessibilityText(this.label).accessibilityRole(AccessibilityRoleType.BUTTON)
  }
}

export function choiceMenu(labels: string[], selected: number, pick: (index: number) => void,
  selectedIcon?: Resource, enabled?: (index: number) => boolean): MenuSpec {
  return MenuSpec.fromItems(labels.map((label: string, index: number) => {
    const item = new MenuItemSpec('choice:' + index, label, () => pick(index));
    if (enabled) { item.withEnabled(enabled(index)); }
    if (index !== selected) { return item; }
    if (selectedIcon) { item.withIcon(selectedIcon); }
    return item.markSelected();
  }));
}

// 以可用内容宽度判断，分屏时也能保留足够的点击空间。
export const COMPACT_MENU_WIDTH: number = 360;
