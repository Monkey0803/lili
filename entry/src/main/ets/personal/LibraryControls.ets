import { FAVORITES, FOLLOWING, HISTORY, LATER } from './Library';
import { Group } from './Management';
import { MenuItemSpec, MenuSectionSpec, MenuSpec } from 'harmony_ui';

export function compactLibrary(section: string): boolean {
  return section === HISTORY || section === LATER || section === FAVORITES || section === FOLLOWING;
}

// The native title bar and the list live in separate builders of the same destination.
@Observed
export class LibraryControls {
  scope: string = '';
  query: string = '';
  draft: string = '';
  paused?: boolean = undefined;
  pauseError: boolean = false;
  togglePause: () => void = () => {};
  filterHistory: (scope: string) => void = () => {};
  busy: boolean = false;
  removing: string = '';
  groups: Group[] = [];
  group: number = -20;
  shown: () => void = () => {};
  pick: (id: number) => void = () => {};
  prepare: (kind: string) => void = () => {};
  clear: (local: boolean, viewed?: boolean) => void = () => {};

  detach(): void {
    this.togglePause = () => {};
    this.filterHistory = () => {};
    this.shown = () => {};
    this.pick = () => {};
    this.prepare = () => {};
    this.clear = () => {};
  }

  groupLabel(): string {
    if (this.group === -20) { return '全部关注'; }
    return this.groups.find((g: Group) => g.tagid === this.group)?.name ?? '全部关注';
  }

  groupOptions(): MenuSpec {
    return MenuSpec.fromItems(this.groups.map((group: Group) => {
      const id = group.tagid;
      const item = new MenuItemSpec('group:' + id, group.name, () => {
        if (this.groups.some((g: Group) => g.tagid === id)) { this.pick(id); }
      });
      return id === this.group ? item.markSelected() : item;
    }));
  }

  actions(section: string, signedIn: boolean): MenuSpec {
    if (section === HISTORY) {
      const items = [new MenuItemSpec('local', '清空本机历史', () => this.clear(true)).markDanger()];
      if (signedIn) {
        const label = this.paused === undefined ? (this.pauseError ? '重试读取平台历史状态' : '读取平台历史状态…') :
          this.paused ? '恢复平台历史' : '暂停平台历史';
        const pause = new MenuItemSpec('pause', label, () => this.togglePause());
        pause.enabled = this.paused !== undefined || this.pauseError;
        items.unshift(pause);
        items.push(new MenuItemSpec('cloud', '清空云端' + this.scope + '历史', () => this.clear(false)).markDanger());
      }
      return MenuSpec.fromSections([new MenuSectionSpec(items,
        signedIn ? '云端历史与本机最近 30 条记录' : '仅保留本机最近 30 条游客记录')]);
    }
    if (section === FOLLOWING) {
      const items = [new MenuItemSpec('create', '新建分组', () => this.prepare('新建分组'))];
      if (this.group > 0) {
        items.push(new MenuItemSpec('edit', '编辑分组', () => this.prepare('编辑分组')));
      }
      return MenuSpec.fromItems(items);
    }
    if (section === FAVORITES) {
      return MenuSpec.fromItems([new MenuItemSpec('create', '新建收藏夹', () => this.prepare('新建收藏夹'))]);
    }
    return MenuSpec.fromItems([
      new MenuItemSpec('viewed', '移除已观看', () => this.clear(false, true)).markDanger(),
      new MenuItemSpec('all', '清空稍后再看', () => this.clear(false)).markDanger()
    ]);
  }
}
