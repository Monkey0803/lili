import { MenuItemSpec, MenuSpec } from '@yostar/harmony-ui';

export function choiceMenu(labels: string[], selected: number, pick: (index: number) => void): MenuSpec {
  return MenuSpec.fromItems(labels.map((label: string, index: number) => {
    const item = new MenuItemSpec('choice:' + index, label, () => pick(index));
    return index === selected ? item.markSelected() : item;
  }));
}

// 以可用内容宽度判断，分屏时也能保留足够的点击空间。
export const COMPACT_MENU_WIDTH: number = 360;
