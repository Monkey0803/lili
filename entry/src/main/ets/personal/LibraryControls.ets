import { EntryItem } from '../data/LibraryEntry';
import { FAVORITES, FOLLOWING, HISTORY, LATER } from './Library';
import { Group } from './Management';
import { MenuItemSpec, MenuSectionSpec, MenuSpec } from 'harmony_ui';

export function compactLibrary(section: string): boolean {
  return section === HISTORY || section === LATER || section === FAVORITES || section === FOLLOWING;
}

export function libraryLabels(section: string, folder: string, signedIn: boolean): string[] {
  if (section === HISTORY && signedIn) { return ['全部', '视频', '直播', '专栏']; }
  if (section === LATER) { return ['全部', '未看完', '已看完']; }
  if (section === FAVORITES && !folder) { return ['自建', '订阅', '跨夹', '专栏', '话题']; }
  return [];
}

export function writableLibrary(section: string, folder: string): boolean {
  return section === LATER || (section === FAVORITES && /^\d+$/.test(folder));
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
  filterList: (scope: string) => void = () => {};
  bulk: boolean = false;
  chosen: EntryItem[] = [];
  selectableCount: number = 0;

  playAll: () => void = () => {};
  clean: () => void = () => {};
  setBulk: (active: boolean) => void = () => {};
  selectAll: () => void = () => {};
  back: () => boolean = () => false;
  busy: boolean = false;
  removing: string = '';
  groups: Group[] = [];
  group: number = -20;
  shown: () => void = () => {};
  pick: (id: number) => void = () => {};
  prepare: (kind: string) => void = () => {};
  clear: (local: boolean, viewed?: boolean) => void = () => {};

  allSelected(): boolean {
    return this.chosen.length > 0 && this.chosen.length === this.selectableCount;
  }

  selected(item: EntryItem): boolean {
    return this.chosen.some((v: EntryItem) => v.id === item.id);
  }

  detach(): void {
    this.chosen = [];
    this.bulk = false;
    this.selectableCount = 0;
    this.togglePause = () => {};
    this.filterList = () => {};
    this.playAll = () => {};
    this.clean = () => {};
    this.setBulk = () => {};
    this.selectAll = () => {};
    this.back = () => false;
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

  actions(section: string, signedIn: boolean, folder: string = ''): MenuSpec {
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
    const select = new MenuItemSpec('bulk', '多选', () => this.setBulk(true));
    if (section === FAVORITES) {
      const create = new MenuItemSpec('create', '新建收藏夹', () => this.prepare('新建收藏夹'));
      if (!folder) { return MenuSpec.fromItems([create]); }
      if (!writableLibrary(section, folder)) { return MenuSpec.fromItems([]); }
      return MenuSpec.fromItems([select, new MenuItemSpec('clean', '清理失效项', () => this.clean()).markDanger(), create]);
    }
    return MenuSpec.fromItems([
      select,
      new MenuItemSpec('viewed', '移除已观看', () => this.clear(false, true)).markDanger(),
      new MenuItemSpec('all', '清空稍后再看', () => this.clear(false)).markDanger()
    ]);
  }
}
