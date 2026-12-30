import { CreatorDirectory, FANS } from '../dynamic/CreatorDirectory';
import { CreatorDirectorySheet } from '../dynamic/CreatorDirectorySheet';
import { common } from '@kit.AbilityKit';
import { shareLink } from '../player/ShareVideo';
import { Motion, MotionStyle, Tempo } from 'harmony_motion';
import { FirstBatch } from '../motion/FirstBatch';
import { tileId } from '../motion/HomeTransition';
import { LibraryList, LibraryListModel } from './LibraryListModel';
import { LibraryEditor } from './LibraryEditor';
import { EntryItem, merge } from '../data/LibraryEntry';
import { READING_WIDTH } from '../ui/Responsive';
import { startup } from '../player/Startup';
import { huiReportScroll } from 'harmony_ui';
import { HuiScrollBinding } from 'harmony_ui';
import { PagedList } from '../ui/PagedList';
import { ListPositions } from '../ui/ListPositions';
import { EDITOR_SHEET_HEIGHT, SHORT_SCROLL } from '../ui/ScrollNavigation';
import { LibraryControls, compactLibrary, writableLibrary } from './LibraryControls';
import { COMPACT_MENU_WIDTH, MoreMenuIcon } from '../ui/Menu';
import { ScrollPage } from '../ui/ScrollPage';
import { AppButtonVariant, huiMenuOptions, HuiMenu, MenuSpec, MenuItemSpec, HuiTheme, HuiButton, huiConfirmDialog, HuiSheet, HuiEmptyState, HuiCard, HuiSettingRow } from 'harmony_ui';
import { readingSurface, wallpaperInset, wallpaperSurface, IconAction, RetryAction } from '../ui/Appearance';
import { Toast } from 'toast_kit';
import { Group, memberships, assign, nameGroup, nameFolder, deleteContainer, moveVideo, removeVideo, clearList, historyPaused, setHistoryPaused, moveUp, cleanInvalid, organize, clearCloudHistory } from './Management';
import { folders, Folder, followingRevision } from '../social/Api';
import { SETTINGS } from './SettingsPage';
import { Accounts } from '../account/Accounts';
import { Identity } from '../account/Passport';
import { Recent } from '../data/Recent';
import { HISTORY, LATER, FAVORITES, FOLLOWING, PROFILE, caption, matches, folderDirectory } from './Library';

@Component
export struct PersonalPage {
  @Consume wallpaperVisible: boolean;
  @State entrance: FirstBatch = new FirstBatch();
  private batchChanged(): void {
    this.entrance.show(this.getUIContext(), this.listing.pagination, this.listing.entrance);
  }

  @State @Watch('batchChanged') listing: LibraryList = new LibraryList();
  private positions: ListPositions = new ListPositions();
  @Prop @Watch('clearanceChanged') clearance: number = 0;
  private keepBottom: boolean = false;
  scroll: (delta: number, offset: number) => void = () => {};
  @Prop topInset: number = 0;
  @Consume ui: HuiTheme;
  @ObjectLink accounts: Accounts;
  @Prop section: string = '';
  @Prop folder: string = '';
  @Prop @Watch('returned') watching: boolean = false;
  recent: Recent = new Recent();
  settings: () => void = () => {};
  page: ScrollPage = new ScrollPage();
  messages: () => void = () => {};
  manage: () => void = () => {};
  openLink: (url: string) => void = () => {};
  play: (v: EntryItem, anchor: string, order?: string[]) => void = () => {};
  author: (uid: string, name: string) => void = () => {};
  activities: (uid: string, name: string) => void = () => {};
  @State directory: CreatorDirectory = new CreatorDirectory();
  private options: string[] = [HISTORY, LATER, FAVORITES, FOLLOWING, PROFILE];
  enter: (section: string, folder?: string, title?: string) => void = () => {};
  @ObjectLink controls: LibraryControls;
  @State refreshing: boolean = false;
  @State compactFolders: boolean = false;
  @State editing: boolean = false;
  @State kind: string = '';
  @State name: string = '';
  @State hiddenFolder: boolean = true;
  @State target?: EntryItem = undefined;
  @State destinations: Folder[] = [];
  @State selected: number[] = [];
  private readonly model: LibraryListModel = new LibraryListModel();

  selectionChanged: (active: boolean) => void = () => {};
  private pauseGeneration: number = 0;

  private async readPause(): Promise<void> {
    if (!this.accounts.current || this.section !== HISTORY) { return; }
    const token = ++this.pauseGeneration;
    const uid = this.accounts.current;
    this.controls.pauseError = false;
    try {
      const value = await historyPaused();
      if (uid === this.accounts.current && token === this.pauseGeneration) { this.controls.paused = value; }
    } catch (_) {
      if (uid === this.accounts.current && token === this.pauseGeneration) {
        this.controls.paused = undefined;
        this.controls.pauseError = true;
      }
    }
  }

  private togglePause(): void {
    if (this.controls.paused === undefined) { this.readPause(); return; }
    const value = !this.controls.paused;
    const id = this.model.stamp;
    const uid = this.accounts.current;
    this.confirm(value ? '暂停平台历史？' : '恢复平台历史？', '影响该账号的云端记录，本机停记设置保持不变。', async () => {
      this.pauseGeneration++;
      this.controls.paused = undefined;
      try {
        await setHistoryPaused(value, () => this.valid(id, uid));
        if (this.valid(id, uid)) { this.controls.paused = value; }
      } catch (error) {
        if (this.valid(id, uid)) { this.controls.pauseError = true; }
        throw error as Error;
      }
    }, false);
  }

  private localFavorites(scope: string): boolean {
    return this.section === FAVORITES && (folderDirectory(this.section, this.folder, scope) ||
      scope === '专栏' || scope === '话题' || this.folder.startsWith('season:'));
  }

  private visibleRows(): EntryItem[] {
    if (this.section === PROFILE) { return this.listing.rows.filter((row: EntryItem) => row.id === 'coins'); }
    const scope = this.controls.scope;
    const query = this.controls.query;
    if (this.section === LATER) {
      return this.listing.rows.filter((item: EntryItem) => matches(item, query) &&
        (!scope || (scope === '未看完' ? item.progress >= 0 : item.progress < 0)));
    }
    if (query && this.localFavorites(scope)) {
      return this.listing.rows.filter((item: EntryItem) => matches(item, query));
    }
    return this.listing.rows;
  }

  private writable(): boolean {
    return writableLibrary(this.section, this.folder);
  }

  private switchScope(scope: string, query: string = ''): void {
    if (this.controls.bulk || this.controls.removing || this.editing) { return; }
    const local = scope === this.controls.scope && this.localFavorites(scope) && !this.listing.error;
    this.controls.query = query.trim();
    this.controls.draft = this.controls.query;
    this.controls.scope = scope;
    this.page.scroller.scrollEdge(Edge.Top);
    if (this.section === LATER || local) { return; }
    this.listing = new LibraryList();
    this.load();
  }

  private setBulk(active: boolean): void {
    if (this.controls.bulk === active) { return; }
    if (active && (!this.writable() || this.controls.busy || this.controls.removing || this.refreshing)) { return; }
    this.positions.save(this.page.scroller, this.listing.pagination, this.topInset);
    this.controls.bulk = active;
    this.controls.chosen = [];
    this.controls.selectableCount = active ? this.selectableRows().length : 0;
    this.selectionChanged(active);
    this.positions.restore(this.getUIContext(), this.page.scroller, this.listing.pagination, this.topInset);
  }

  private backFromSelection(): boolean {
    if (!this.controls.bulk) { return false; }
    if (this.controls.removing) { return true; }
    if (this.editing) { this.editing = false; return true; }
    this.setBulk(false);
    return true;
  }

  private selectableRows(): EntryItem[] {
    return this.visibleRows().filter((item: EntryItem) => !!item.aid && !item.unavailable);
  }

  private selectAll(): void {
    if (!this.controls.bulk || this.controls.busy || this.controls.removing) { return; }
    this.controls.chosen = this.controls.allSelected() ? [] : this.selectableRows();
  }

  private selectRow(item: EntryItem): void {
    if (!this.controls.bulk || !item.aid || item.unavailable || this.controls.removing) { return; }
    this.controls.chosen = this.controls.selected(item) ?
      this.controls.chosen.filter((v: EntryItem) => v.id !== item.id) : this.controls.chosen.concat([item]);
  }

  private processRows(to: number, copy: boolean): void {
    if (!this.controls.bulk || !this.controls.chosen.length || this.controls.busy || this.controls.removing) { return; }
    const id = this.model.stamp;
    const uid = this.accounts.current;
    const rows = this.controls.chosen;
    this.confirm((copy ? '复制' : to ? '移动' : '移出') + rows.length + ' 项？',
      to ? '目标收藏夹「' + (this.destinations.find((f: Folder) => f.id === to)?.title ?? '') + '」' :
        '仅从当前列表移出所选内容。', async () => {
      const failures = await organize(this.section, rows, this.folder, to, copy, uid, () => this.valid(id, uid));
      if (!this.valid(id, uid)) { return; }
      if (failures.length) { this.controls.chosen = failures; }
      else { this.setBulk(false); }
      if (!copy) {
        const done = rows.filter((item: EntryItem) => !failures.some((v: EntryItem) => v.id === item.id));
        this.listing.rows = this.listing.rows.filter((v: EntryItem) => !done.some((item: EntryItem) => item.id === v.id));
      }
      if (failures.length) { this.controls.selectableCount = this.selectableRows().length; }
      Toast.showIn(this.getUIContext(), failures.length ? failures.length + ' 项未完成，已保留选择' : '已完成');
    }, !copy && this.section === FAVORITES);
  }

  private reorder(item: EntryItem): void {
    const id = this.model.stamp;
    const uid = this.accounts.current;
    this.apply(async () => {
      const sorted = await moveUp(this.listing.rows, item, this.folder);
      if (this.valid(id, uid)) { this.listing.rows = sorted; }
    }, false);
  }

  private async share(item: EntryItem): Promise<void> {
    const url = item.link || (!this.folder && !this.controls.scope ?
      'https://space.bilibili.com/' + this.accounts.current + '/favlist?fid=' + item.id :
      'https://www.bilibili.com/video/' + item.id);
    try { await shareLink(this.getUIContext().getHostContext() as common.UIAbilityContext, item.title, url); }
    catch (_) { Toast.showIn(this.getUIContext(), '分享未完成'); }
  }

  private playAll(): void {
    const rows = this.visibleRows().filter((v: EntryItem) => !v.unavailable && !v.link && v.id.startsWith('BV'));
    if (!rows.length) { Toast.showIn(this.getUIContext(), '暂无可播放视频'); return; }
    this.play(rows[0], '', rows.map((v: EntryItem) => v.id));
  }

  @Builder
  selectionBar() {
    Row({ space: $r('app.float.hui_space_s') }) {
      HuiButton({ theme: this.ui, label: '复制', block: true, variant: AppButtonVariant.TEXT,
        onTap: () => this.prepare('批量复制') }).layoutWeight(1)
      HuiButton({ theme: this.ui, label: '移动', block: true, variant: AppButtonVariant.TEXT,
        onTap: () => this.prepare('批量移动') }).layoutWeight(1)
      HuiButton({ theme: this.ui, label: '移出', block: true, variant: AppButtonVariant.DANGER,
        onTap: () => this.processRows(0, false) }).layoutWeight(1)
    }.width('100%').backgroundColor(wallpaperSurface(this.wallpaperVisible))
      .borderRadius($r('app.float.hui_radius_card')).margin({ bottom: this.clearance })
      .enabled(!!this.controls.chosen.length && !this.controls.busy && !this.controls.removing)
      .opacity(this.controls.chosen.length ? 1 : 0.45)
  }

  aboutToAppear(): void {
    this.readPause();
    this.page.refresh = () => this.refreshList();
    this.controls.shown = () => {
      if (this.section === FOLLOWING && this.model.revision !== followingRevision()) { this.load(); }
    };
    this.controls.filterList = (scope: string) => this.switchScope(scope, this.controls.draft);
    this.controls.togglePause = () => this.togglePause();
    this.controls.playAll = () => this.playAll();
    this.controls.setBulk = (active: boolean) => this.setBulk(active);
    this.controls.selectAll = () => this.selectAll();
    this.controls.back = () => this.backFromSelection();
    this.controls.clean = () => {
      if (this.section === FAVORITES && this.writable()) {
        this.confirm('清理失效项？', '将移出本收藏夹所有失效资源。', () => cleanInvalid(this.folder));
      }
    };
    this.controls.pick = (id: number) => this.pickGroup(id);
    this.controls.prepare = (kind: string) => this.prepare(kind);
    this.controls.clear = (local: boolean, viewed: boolean = false) => this.clear(local, viewed);
    if (this.section) { this.load(); }
  }

  private clearanceChanged(): void {
    if (this.section) { return; }
    // Capture the old extent before the split window's gesture inset changes the padding.
    const scroller = this.page.scroller;
    this.keepBottom = (scroller.currentOffset()?.yOffset ?? 0) > 0 && scroller.isAtEnd();
  }

  private contentResized(): void {
    if (!this.keepBottom) { return; }
    this.keepBottom = false;
    this.page.scroller.scrollEdge(Edge.Bottom);
  }

  private user(): Identity | undefined {
    return this.accounts.profiles.find((v: Identity) => v.uid === this.accounts.current);
  }
  aboutToDisappear(): void {
    this.directory.close();
    this.pauseGeneration++;
    this.entrance.stop();
    this.model.stamp++;
    this.positions.cancel();
    this.model.groups.clear();
    if (this.controls.bulk) { this.selectionChanged(false); }
    this.controls.detach();
    this.page.refresh = () => {};
  }
  returned(): void {
    if (!this.watching && this.section === HISTORY && !this.controls.query && !this.controls.scope) {
      const stamp = this.model.stamp;
      setTimeout(() => {
        if (!this.watching && this.model.stamp === stamp) {
          this.listing.rows = merge(this.listing.rows, this.recent.read(this.accounts.current));
        }
      }, 0);
    }
  }
  private async refreshList(): Promise<void> {
    if (this.controls.bulk || this.controls.busy || this.controls.removing || this.editing || this.refreshing) { return; }
    this.refreshing = true;
    try { await this.load(); }
    finally { this.refreshing = false; }
  }

  async load(more: boolean = false, switching: boolean = false): Promise<void> {
    await this.model.load({
      refreshing: this.refreshing, controls: this.controls, section: this.section, folder: this.folder, recent: this.recent,
      currentUid: () => this.accounts.current, currentList: () => this.listing,
      reset: () => this.positions.reset(this.listing.pagination),
      scrollTop: (): void => { this.page.scroller.scrollEdge(Edge.Top); },
      failed: () => {
        if (this.refreshing) { Toast.showIn(this.getUIContext(), '刷新失败，已保留原列表'); }
      }
    }, more, switching);
    if (this.controls.bulk) { this.controls.selectableCount = this.selectableRows().length; }
  }

  private valid(id: number, uid: string): boolean {
    return this.model.valid(id, uid, this.accounts.current);
  }

  private async apply(task: () => Promise<void>, refresh: boolean = true): Promise<void> {
    if (this.controls.busy || this.controls.removing) { return; }
    const id = this.model.stamp;
    const uid = this.accounts.current;
    this.controls.removing = '处理中';
    try {
      await task();
      if (!this.valid(id, uid)) { return; }
      this.editing = false;
      this.listing.error = '';
      if (refresh && !this.controls.bulk) { this.controls.removing = ''; this.load(); }
    } catch (e) {
      if (this.valid(id, uid)) {
        Toast.showIn(this.getUIContext(), '操作失败，请刷新核对');
      }
    } finally { if (this.valid(id, uid)) { this.controls.removing = ''; } }
  }

  private confirm(title: string, message: string, run: () => Promise<void>, reload: boolean = true): void {
    const id = this.model.stamp;
    const uid = this.accounts.current;
    huiConfirmDialog(this.getUIContext(), this.ui, title,
      message,
      '取消', '确认', () => {
        if (this.valid(id, uid)) { this.apply(run, reload); }
      });
  }

  private remove(item: EntryItem): void {
    const uid = this.accounts.current;
    const section = this.section;
    const scope = section === HISTORY ? (uid && item.cloudKey ? '本机及云端历史' : '本机历史') :
      section === LATER ? LATER : '此收藏夹';
    this.confirm('从' + scope + '移除？', item.title, async () => {
      const id = this.model.stamp;
      await removeVideo(section, item, this.folder, uid);
      if (!this.valid(id, uid)) { return; }
      if (section === HISTORY) { await this.recent.removeHistory(uid, item.id); }
      if (this.valid(id, uid)) {
        this.getUIContext().animateTo(Motion.options(Tempo.Feedback), () => {
          this.listing.rows = this.listing.rows.filter((v: EntryItem) => v.id !== item.id);
        });
      }
    }, section === FAVORITES || (section === HISTORY && !!item.cloudKey));
  }

  private clear(local: boolean, viewed: boolean = false): void {
    const section = this.section;
    const uid = this.accounts.current;
    const category = this.controls.scope;
    const id = this.model.stamp;
    const label = section === HISTORY ? (local ? '清空本机历史' : '清空云端' + category + '历史') :
      viewed ? '移除已观看' : '清空稍后再看';
    const scope = section === HISTORY ? (local ? '仅删除当前身份的本机播放进度（含最近列表外的全部分集进度），保留云端记录及设置。' :
      '将删除此账号' + (category || '所有类型') + '的云端历史，包括列表外的记录。本机播放进度仍保留。') :
      viewed ? '从稍后再看移除所有看过的视频，包括未看完的。' : '将移除此账号稍后再看中的全部视频。';
    this.confirm(label + '？', scope + '此操作无法撤销。', async () => {
      if (local) {
        await this.recent.removeHistory(uid);
        // A merged local winner can carry a cloudKey. Rebuild from the cloud after clearing.
        if (this.valid(id, uid)) {
          this.listing.rows = [];
          this.listing.next = '';
          this.listing.pagination.reset();
        }
      } else if (uid && section === HISTORY) {
        await clearCloudHistory(uid, category, () => this.valid(id, uid));
        if (this.valid(id, uid)) { this.listing.rows = []; }
      } else if (uid) {
        await clearList(section, viewed);
        if (this.valid(id, uid)) { this.setBulk(false); }
      }
    });
  }

  private async prepare(kind: string, item?: EntryItem): Promise<void> {
    if (this.controls.busy || this.controls.removing) { return; }
    const id = this.model.stamp;
    const uid = this.accounts.current;
    this.target = item;
    this.kind = kind;
    this.name = kind === '编辑收藏夹' ? item?.title ?? '' :
      kind === '编辑分组' ? this.controls.groups.find((g: Group) => g.tagid === this.controls.group)?.name ?? '' : '';
    this.hiddenFolder = true;
    this.controls.removing = '加载中';
    try {
      if (kind === '设置分组' && item) {
        const selected = await memberships(item.id, true);
        if (!this.valid(id, uid)) { return; }
        this.selected = selected;
      } else if ((kind === '移动到' && item) || kind.startsWith('批量')) {
        const destinations = await folders(uid);
        if (!this.valid(id, uid)) { return; }
        this.destinations = destinations.filter((f: Folder) => String(f.id) !== this.folder);
      }
      this.editing = true;
    } catch (e) {
      if (this.valid(id, uid)) { Toast.showIn(this.getUIContext(), '操作失败，请重试'); }
    } finally { if (this.valid(id, uid)) { this.controls.removing = ''; } }
  }

  private save(): void {
    const id = this.model.stamp;
    const uid = this.accounts.current;
    if (this.kind === '设置分组' && this.target) {
      const mid = this.target.id;
      this.apply(() => assign(mid, this.selected));
    } else if (this.section === FAVORITES) {
      this.apply(() => nameFolder(this.target, this.name, this.hiddenFolder, () => this.valid(id, uid)));
    } else {
      this.apply(() => nameGroup(this.kind === '编辑分组' ? this.controls.group : 0, this.name));
    }
  }

  private deleteCurrent(): void {
    const folder = this.section === FAVORITES;
    const key = folder ? Number(this.target?.id) : this.controls.group;
    const id = this.model.stamp;
    this.confirm(folder ? '删除收藏夹？' : '删除分组？', folder ?
      '将删除「' + this.target?.title + '」及其中所有收藏，无法撤销。' : '分组将被删除，保留关注关系。', async () => {
      await deleteContainer(folder, key);
      if (!folder && id === this.model.stamp) {
        this.controls.groups = this.controls.groups.filter((group: Group) => group.tagid !== key);
        this.controls.group = -20;
        this.listing = new LibraryList();
      }
    });
  }

  private naming(): boolean {
    return !this.kind.startsWith('批量') && this.kind !== '移动到' && this.kind !== '设置分组';
  }

  @Builder
  editor() {
    LibraryEditor({ controls: this.controls, section: this.section, kind: this.kind, target: this.target,
      destinations: this.destinations, name: $name, selected: $selected, hiddenFolder: $hiddenFolder,
      close: () => { this.editing = false; }, save: () => this.save(), deleteCurrent: () => this.deleteCurrent(),
      bulkMove: (folder: number) => this.processRows(folder, this.kind === '批量复制'),
      move: (item: EntryItem, folder: number) => this.apply(() => moveVideo(item, this.folder, folder)) })
  }

  @Builder
  tool(label: () => string, run: () => void) {
    Text(label()).fontSize($r('app.float.hui_font_size_section')).height($r('app.float.hui_tap_target_size')).fontColor(this.ui.accent)
      .padding({ left: $r('app.float.hui_space_s'), right: $r('app.float.hui_space_s') }).onClick(run)
  }

  private pickGroup(id: number): void {
    if (this.model.readingGroups || this.refreshing || this.controls.removing || this.editing || this.controls.group === id) { return; }
    this.positions.save(this.page.scroller, this.listing.pagination);
    this.model.groups.set(this.controls.group, this.listing);
    this.controls.group = id;
    const cached = this.model.groups.get(id);
    this.listing = cached ?? new LibraryList();
    this.controls.busy = this.listing.busy;
    this.positions.restore(this.getUIContext(), this.page.scroller, this.listing.pagination, this.topInset);
    if (!cached) { this.load(false, true); }
  }

  private rowMenu(item: EntryItem): MenuSpec {
    const actions = [new MenuItemSpec('share', '分享', () => this.share(item))];
    if (!this.writable()) { return MenuSpec.fromItems(actions); }
    if (!this.controls.query && this.listing.rows[0]?.id !== item.id) {
      actions.push(new MenuItemSpec('up', '上移', () => this.reorder(item)));
    }
    actions.push(
      new MenuItemSpec('move', '移动', () => this.prepare('移动到', item)),
      new MenuItemSpec('remove', '移除', () => this.remove(item)).markDanger()
    );
    return MenuSpec.fromItems(actions);
  }

  @Builder
  videoMenu(item: EntryItem) {
    HuiMenu(this.rowMenu(item).inWindow(this.getUIContext()), this.ui)
  }

  private profileValue(id: string): string {
    return this.listing.rows.find((row: EntryItem) => row.id === id)?.note ?? '—';
  }

  @Builder
  badge(value: string) {
    Text(value).margin({ right: $r('app.float.hui_space_xs') }).fontSize($r('app.float.hui_font_size_caption')).fontColor(this.ui.accent)
      .fontWeight(FontWeight.Medium).backgroundColor(this.ui.tint).borderRadius($r('app.float.hui_radius_badge'))
      .padding({ left: $r('app.float.hui_space_s'), right: $r('app.float.hui_space_s'),
        top: $r('app.float.hui_space_xxs'), bottom: $r('app.float.hui_space_xxs') })
  }

  @Builder
  statistic(item: EntryItem) {
    Column({ space: $r('app.float.hui_space_xs') }) {
      Text(item.note).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
        .maxLines(1).maxFontSize($r('app.float.hui_font_size_title')).minFontSize($r('app.float.hui_font_size_caption'))
      Text(item.title).fontColor($r('app.color.secondary')).fontSize($r('app.float.hui_font_size_body'))
    }.layoutWeight(1).padding({ top: $r('app.float.hui_space_m'), bottom: $r('app.float.hui_space_m') })
      .borderRadius($r('app.float.hui_radius_chip'))
      .stateStyles({
        pressed: { .backgroundColor(this.ui.tint) },
        normal: { .backgroundColor(Color.Transparent) }
      })
      .accessibilityGroup(true).accessibilityText(item.title + ' ' + item.note)
      .onClick(() => {
        const uid = this.accounts.current;
        if (!uid) { this.manage(); return; }
        if (item.id === 'following') { this.enter(FOLLOWING); }
        else if (item.id === 'followers') { this.directory.open(uid, uid, FANS); }
        else if (item.id === 'posts') { this.activities(uid, this.user()?.name ?? '我'); }
      })
  }

  @Builder
  identity() {
    Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
      Row({ space: $r('app.float.hui_space_m') }) {
        if (this.user()?.avatar) {
          Image(this.user()?.avatar).width($r('app.float.hui_size_58')).height($r('app.float.hui_size_58')).borderRadius($r('app.float.hui_radius_round_29'))
        } else {
          Text(this.accounts.current ? '我' : '客').width($r('app.float.hui_size_58')).height($r('app.float.hui_size_58')).borderRadius($r('app.float.hui_radius_round_29'))
            .backgroundColor(this.ui.tint).fontColor(this.ui.accent).fontSize($r('app.float.hui_font_size_headline')).textAlign(TextAlign.Center)
        }
        Column({ space: $r('app.float.hui_space_compact') }) {
          Text(this.user()?.name ?? '游客').fontSize($r('app.float.hui_font_size_dialog')).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.accounts.current ? 'UID ' + this.accounts.current : '登录后查看云端内容').fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary'))
          if (this.section === PROFILE && this.listing.rows.length) {
            Flex({ wrap: FlexWrap.Wrap }) {
              this.badge(this.profileValue('level'))
              this.badge(this.profileValue('vip'))
            }
          }
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      }.onClick(() => {
        if (this.accounts.current) { this.author(this.accounts.current, this.user()?.name ?? '我'); }
      }).width('60%').flexGrow(1).padding({ right: $r('app.float.hui_space_s') })
      HuiButton({ theme: this.ui, label: this.accounts.current ? '账号管理' : '登录',
        compact: true, immersive: this.ui.immersive, onTap: this.manage }).margin({ top: $r('app.float.hui_space_xs'), bottom: $r('app.float.hui_space_xs') })
    }.padding($r('app.float.hui_space_l')).width('100%')
      .backgroundColor(this.section === PROFILE ? Color.Transparent :
        (this.wallpaperVisible ? wallpaperSurface(true) : this.ui.tint))
      .borderRadius($r('app.float.hui_radius_card'))
  }

  private frosted(): boolean {
    return this.wallpaperVisible && this.ui.materialEnabled;
  }

  @Builder
  overview() {
    Column() {
      this.identity()
      if (this.listing.rows.length) {
        Divider().color($r('app.color.subtle')).width('90%')
        Row() {
          ForEach(this.listing.rows.filter((row: EntryItem) => ['following', 'followers', 'posts'].includes(row.id)),
            (row: EntryItem) => { this.statistic(row) }, (row: EntryItem) => row.id + ':' + row.note)
        }.width('100%').padding($r('app.float.hui_space_xs'))
      }
    }.width('100%').borderRadius($r('app.float.hui_radius_card')).clip(true)
      .backgroundColor(this.frosted() ? wallpaperInset(true) : wallpaperSurface(false))
      .backdropBlur(this.frosted() ? 32 : 0)
  }

  @Builder
  line(title: string, note: string, action: () => void) {
    HuiSettingRow({ title: title, clickable: this.section !== PROFILE, onAction: action }) {
      Text(note).fontSize($r('app.float.hui_font_size_section')).fontColor($r('app.color.secondary'))
      if (this.section !== PROFILE) {
        SymbolGlyph($r('sys.symbol.chevron_right')).fontSize($r('app.float.hui_icon_14')).fontColor([$r('app.color.secondary')]).margin({ left: $r('app.float.hui_space_s') })
      }
    }
  }
  private entryKey(item: EntryItem): string {
    return this.getUniqueId() + ':' + this.section + ':' + this.folder + ':' + item.id + ':' + item.cid;
  }

  private canShareFolder(item: EntryItem): boolean {
    return !this.controls.scope && !item.note.startsWith('私密');
  }

  private canRaiseFolder(item: EntryItem): boolean {
    return !this.controls.query && item.editable && this.listing.rows.findIndex((v: EntryItem) => v.id === item.id) > 1;
  }

  private folderActions(item: EntryItem): MenuSpec {
    const actions: MenuItemSpec[] = [];
    if (this.canShareFolder(item)) { actions.push(new MenuItemSpec('share', '分享', () => this.share(item))); }
    if (this.canRaiseFolder(item)) { actions.push(new MenuItemSpec('up', '上移', () => this.reorder(item))); }
    if (item.editable) { actions.push(new MenuItemSpec('edit', '编辑', () => this.prepare('编辑收藏夹', item))); }
    return MenuSpec.fromItems(actions);
  }

  @Builder
  entry(item: EntryItem) {
    if (this.section === PROFILE) {
      this.line(item.title, item.note, () => {})
    } else if (folderDirectory(this.section, this.folder, this.controls.scope)) {
      Row() {
        if (this.compactFolders) {
          Column({ space: $r('app.float.hui_space_xs') }) {
            Text(item.title).fontSize($r('app.float.hui_font_size_body')).fontColor($r('app.color.ink'))
              .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(item.note).fontSize($r('app.float.hui_font_size_label')).fontColor($r('app.color.secondary'))
          }.alignItems(HorizontalAlign.Start).layoutWeight(1).padding($r('app.float.hui_space_m'))
            .onClick(() => { if (!item.unavailable) { this.enter(this.section, item.id, item.title); } })
          if (this.canShareFolder(item) || item.editable) {
            MoreMenuIcon({ label: item.title + '的更多操作' })
              .bindMenu(HuiMenu(this.folderActions(item).inWindow(this.getUIContext()), this.ui), huiMenuOptions(this.ui))
          }
        } else {
          Column() {
            this.line(item.title, item.note, () => {
              if (!item.unavailable) { this.enter(this.section, item.id, item.title); }
            })
          }.layoutWeight(1)
          if (this.canShareFolder(item)) { this.tool(() => '分享', () => this.share(item)) }
          if (this.canRaiseFolder(item)) { this.tool(() => '上移', () => this.reorder(item)) }
          if (item.editable) { IconAction({ glass: false, label: '编辑', symbol: $r('sys.symbol.pencil_line'), run: () => this.prepare('编辑收藏夹', item) }) }
        }
      }.width('100%').padding({ right: $r('app.float.hui_space_m') })
    } else {
      Row({ space: $r('app.float.hui_space_dense') }) {
        Row({ space: $r('app.float.hui_space_dense') }) {
          if (item.cover) {
          Image(item.cover).id(tileId(this.entryKey(item))).width(this.section === FOLLOWING ? 46 : 108).height(this.section === FOLLOWING ? 46 : 64)
            .backgroundColor($r('app.color.subtle')).borderRadius(this.section === FOLLOWING ? '50%' : $r('app.float.hui_radius_thumbnail')).objectFit(ImageFit.Cover)
          }
          Column({ space: $r('app.float.hui_space_compact') }) {
            Text(item.title).fontWeight(FontWeight.Medium).fontSize($r('app.float.hui_font_size_compact')).fontColor($r('app.color.ink')).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(item.unavailable ? '已失效' : caption(item)).fontSize($r('app.float.hui_font_size_label')).fontColor($r('app.color.secondary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        }.layoutWeight(1).onVisibleAreaChange([0.65], (show: boolean) => {
          if (item.id.startsWith('BV') && !item.unavailable && !item.link) { startup.show(item.id, show, item.cid); }
        })
            .onClick(() => {
          if (this.section === FOLLOWING) { this.author(item.id, item.title); }
          else if (this.controls.bulk) { this.selectRow(item); }
          else if (item.unavailable) { Toast.showIn(this.getUIContext(), '内容不可用'); }
          else if (item.link) { this.openLink(item.link); }
          else { this.play(item, this.entryKey(item)); }
        })
        if (this.section === FOLLOWING) {
          if (this.controls.groups.some((g: Group) => g.tagid > 0)) {
            this.tool(() => '分组', () => this.prepare('设置分组', item))
          } else {
            IconAction({ glass: false, label: '查看' + item.title + '的主页', symbol: $r('sys.symbol.person'),
              run: () => this.author(item.id, item.title) })
          }
        } else if (this.controls.bulk) {
          if (item.aid && !item.unavailable) {
            IconAction({ glass: false, label: this.controls.selected(item) ? '取消选择' : '选择',
              symbol: this.controls.selected(item) ?
                $r('sys.symbol.checkmark_circle_fill') : $r('sys.symbol.circle'), run: () => this.selectRow(item) })
          }
        } else if (this.section === FAVORITES) {
          MoreMenuIcon({ label: item.title + '的更多操作' })
            .enabled(!this.controls.busy && !this.controls.removing).bindMenu(this.videoMenu(item), huiMenuOptions(this.ui))
        } else {
          IconAction({ glass: false, label: '移除 ' + item.title, symbol: $r('sys.symbol.trash'), run: () => this.remove(item) })
        }
      }.width('100%').padding($r('app.float.hui_space_dense'))
    }
  }
  private prefetch(): void {
    if (!this.positions.restoring && !this.refreshing && !this.controls.removing && !this.controls.busy && !this.listing.error && this.listing.next &&
      this.listing.pagination.take(this.listing.rows.length)) {
      this.load(true);
    }
  }

  @Builder
  entries() {
    List({ scroller: this.page.scroller }) {
      if (this.section === PROFILE) { ListItem() { this.overview() } }
      ForEach(this.visibleRows(), (item: EntryItem) => {
        ListItem() { this.entry(item) }
          .transition(TransitionEffect.asymmetric(TransitionEffect.IDENTITY, Motion.fade(MotionStyle.Quick)))
          .backgroundColor(wallpaperSurface(this.wallpaperVisible)).borderRadius($r('app.float.hui_radius_card'))
      }, (item: EntryItem) => JSON.stringify(item))
      if (this.listing.next && this.controls.query && !this.controls.busy && !this.listing.error) {
        ListItem() { this.tool(() => '继续查找', () => this.load(true)) }
      }
      if (!this.refreshing && (this.controls.busy || this.listing.error ||
        (!this.visibleRows().length && !(this.listing.next && this.controls.query)))) {
        ListItem() {
          Row() {
            if (this.controls.busy) {
              LoadingProgress().width($r('app.float.hui_size_32')).height($r('app.float.hui_size_32')).color(this.ui.accent)
            } else if (this.listing.error) {
              RetryAction({ message: this.listing.error, run: () => this.load(this.listing.retryMore) })
            } else {
              HuiEmptyState({ message: this.controls.query ? '没有匹配的内容' : '暂无内容' })
                .padding({ top: $r('app.float.hui_space_s'), bottom: $r('app.float.hui_space_s') })
                .backgroundColor(readingSurface(this.wallpaperVisible)).borderRadius($r('app.float.hui_radius_chip'))
                .margin({ top: $r('app.float.hui_empty_offset') })
            }
          }.width('100%').justifyContent(FlexAlign.Center)
        }
      }
    }.scrollBar(BarState.Off).contentStartOffset(this.topInset).contentEndOffset(this.controls.bulk ? 0 : this.clearance)
      .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
      .opacity(this.entrance.opacity)
      .translate({ y: this.entrance.offset })
      .onVisibleAreaChange([0], (visible: boolean) => this.entrance.visibility(visible))
      .onScrollStart(() => this.entrance.stop())
      .onTouch((event: TouchEvent) => { if (event.type === TouchType.Down) { this.entrance.stop(); } })
      .attributeModifier(new PagedList(this.listing.pagination, () => this.prefetch(), false, (delta: number) => {
        if (!this.positions.restoring && !this.refreshing) {
          huiReportScroll(this.page.scroller, delta, this.scroll);
        }
      }))
      .enabled(!this.controls.removing).height('100%').width('100%').divider({ strokeWidth: 5, color: this.wallpaperVisible ? Color.Transparent : $r('app.color.start') })
  }

  build() {
    Stack() {
      Column({ space: $r('app.float.hui_space_m') }) {
        if (!this.section) {
          Scroll(this.page.scroller) {
            Column({ space: $r('app.float.hui_space_m') }) {
              this.identity()
              HuiCard({ theme: this.ui, surface: wallpaperSurface(this.wallpaperVisible) }) {
                ForEach(this.options, (name: string, index: number) => {
                  if (index) { Divider().color($r('app.color.subtle')).width('90%') }
                  this.line(name, name === HISTORY && !this.accounts.current ? '本机' : '', () => {
                    if (this.accounts.current || name === HISTORY) { this.enter(name); }
                    else { this.manage(); }
                  })
                })
                Divider().color($r('app.color.subtle')).width('90%')
                this.line('消息中心', '通知与私信', this.messages)
                Divider().color($r('app.color.subtle')).width('90%')
                this.line(SETTINGS, '外观、播放与隐私', this.settings)
              }
            }.width('100%').padding({ top: this.topInset, bottom: this.clearance })
              .onSizeChange(() => this.contentResized())
          }.layoutWeight(1).width('100%').align(Alignment.Top).scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
            .attributeModifier(new HuiScrollBinding(this.page.scroller, this.scroll))
        } else {
          if (compactLibrary(this.section)) {
            Refresh({ refreshing: this.refreshing }) {
              this.entries()
            }.layoutWeight(1).width('100%')
              .pullToRefresh(!this.controls.bulk && !this.controls.removing && (!this.controls.busy || this.refreshing))
              .onRefreshing(() => this.refreshList())
            if (this.controls.bulk) { this.selectionBar() }
          } else {
            Column() { this.entries() }.layoutWeight(1).width('100%')
          }
        }
      }.padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') }).height('100%').width('100%').constraintSize({ maxWidth: READING_WIDTH })
        .onSizeChange((_, size) => {
          if (this.section === FAVORITES && !this.folder) {
            const ui = this.getUIContext();
            this.compactFolders = Number(size.width) < COMPACT_MENU_WIDTH * ui.px2vp(ui.fp2px(16)) / 16;
          }
        })
      if (this.section === PROFILE) {
        HuiSheet({ theme: this.ui, visible: !!this.directory.section, inset: this.topInset, locked: this.directory.writing,
          showClose: false, onDismiss: () => this.directory.close() }) {
          CreatorDirectorySheet({ directory: this.directory, uid: this.accounts.current, user: this.accounts.current,
            author: this.author })
        }
      }
      HuiSheet({ theme: this.ui, visible: this.editing,
        initialSize: this.naming() ? EDITOR_SHEET_HEIGHT : SheetSize.FIT_CONTENT, showClose: false,
        locked: !!this.controls.removing, onDismiss: () => { this.editing = false; } }) {
        if (this.naming()) {
          Scroll() {
            this.editor()
          }.width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
        } else {
          this.editor()
        }
      }
    }.width('100%').height('100%')
  }
}
