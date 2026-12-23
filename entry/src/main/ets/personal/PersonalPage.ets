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
import { LibraryControls, compactLibrary } from './LibraryControls';
import { MoreMenuIcon } from '../ui/Menu';
import { ScrollPage } from '../ui/ScrollPage';
import { huiMenuOptions, HuiMenu, MenuSpec, MenuItemSpec, HuiTheme, HuiButton, huiConfirmDialog, HuiSheet, HuiEmptyState, HuiCard, HuiSettingRow } from 'harmony_ui';
import { IconAction, RetryAction } from '../ui/Appearance';
import { Toast } from 'toast_kit';
import { Group, memberships, assign, nameGroup, nameFolder, deleteContainer, moveVideo, removeVideo, clearList } from './Management';
import { folders, Folder, followingRevision } from '../social/Api';
import { SETTINGS } from './SettingsPage';
import { Accounts } from '../account/Accounts';
import { Identity } from '../account/Passport';
import { Recent } from '../data/Recent';
import { HISTORY, LATER, FAVORITES, FOLLOWING, PROFILE, caption } from './Library';

@Component
export struct PersonalPage {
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
  play: (v: EntryItem, anchor: string) => void = () => {};
  author: (uid: string, name: string) => void = () => {};
  private options: string[] = [HISTORY, LATER, FAVORITES, FOLLOWING, PROFILE];
  enter: (section: string, folder?: string, title?: string) => void = () => {};
  @ObjectLink controls: LibraryControls;
  @State refreshing: boolean = false;
  @State editing: boolean = false;
  @State kind: string = '';
  @State name: string = '';
  @State hiddenFolder: boolean = true;
  @State target?: EntryItem = undefined;
  @State destinations: Folder[] = [];
  @State selected: number[] = [];
  private readonly model: LibraryListModel = new LibraryListModel();

  aboutToAppear(): void {
    this.page.refresh = () => this.refreshList();
    this.controls.shown = () => {
      if (this.section === FOLLOWING && this.model.revision !== followingRevision()) { this.load(); }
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
    this.entrance.stop();
    this.model.stamp++;
    this.positions.cancel();
    this.model.groups.clear();
    this.controls.detach();
    this.page.refresh = () => {};
  }
  returned(): void {
    if (!this.watching && this.section === HISTORY) {
      const stamp = this.model.stamp;
      setTimeout(() => {
        if (!this.watching && this.model.stamp === stamp) {
          this.listing.rows = merge(this.listing.rows, this.recent.read(this.accounts.current));
        }
      }, 0);
    }
  }
  private async refreshList(): Promise<void> {
    if (this.controls.busy || this.controls.removing || this.editing || this.refreshing) { return; }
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
      if (refresh) { this.controls.removing = ''; this.load(); }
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
      if (section === HISTORY) { await this.recent.removeHistory(uid, item.id); }
      if (this.valid(id, uid)) {
        this.getUIContext().animateTo(Motion.options(Tempo.Feedback), () => {
          this.listing.rows = this.listing.rows.filter((v: EntryItem) => v.id !== item.id);
        });
      }
    }, false);
  }

  private clear(local: boolean, viewed: boolean = false): void {
    const section = this.section;
    const uid = this.accounts.current;
    const label = section === HISTORY ? (local ? '清空本机历史' : '清空云端历史') :
      viewed ? '移除已观看' : '清空稍后再看';
    const scope = section === HISTORY ? (local ? '仅删除当前身份的本机播放进度，保留云端记录及设置。' :
      '将删除此账号所有类型的云端历史，包括列表外的记录。本机播放进度仍保留。') :
      viewed ? '从稍后再看移除所有看过的视频，包括未看完的。' : '将移除此账号稍后再看中的全部视频。';
    this.confirm(label + '？', scope + '此操作无法撤销。', async () => {
      if (local) { await this.recent.removeHistory(uid); }
      else if (uid) { await clearList(section, viewed); }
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
        const selected = await memberships(item.id);
        if (!this.valid(id, uid)) { return; }
        this.selected = selected;
      } else if (kind === '移动到' && item) {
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
    return this.kind !== '移动到' && this.kind !== '设置分组';
  }

  @Builder
  editor() {
    LibraryEditor({ controls: this.controls, section: this.section, kind: this.kind, target: this.target,
      destinations: this.destinations, name: $name, selected: $selected, hiddenFolder: $hiddenFolder,
      close: () => { this.editing = false; }, save: () => this.save(), deleteCurrent: () => this.deleteCurrent(),
      move: (item: EntryItem, folder: number) => this.apply(() => moveVideo(item, this.folder, folder)) })
  }

  @Builder
  tool(label: string, run: () => void) {
    Text(label).fontSize($r('app.float.hui_font_size_section')).height($r('app.float.hui_choice_compact')).fontColor(this.ui.accent).onClick(run)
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

  @Builder
  videoMenu(item: EntryItem) {
    HuiMenu(MenuSpec.fromItems([
      new MenuItemSpec('move', '移动', () => this.prepare('移动到', item)),
      new MenuItemSpec('remove', '移除', () => this.remove(item)).markDanger()
    ]).inWindow(this.getUIContext()), this.ui)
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
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      }.width('60%').flexGrow(1).padding({ right: $r('app.float.hui_space_s') })
      HuiButton({ theme: this.ui, label: this.accounts.current ? '账号管理' : '登录',
        compact: true, immersive: this.ui.immersive, onTap: this.manage }).margin({ top: $r('app.float.hui_space_xs'), bottom: $r('app.float.hui_space_xs') })
    }.padding($r('app.float.hui_space_l')).width('100%').backgroundColor(this.ui.tint).borderRadius($r('app.float.hui_radius_card'))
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

  @Builder
  entry(item: EntryItem) {
    if (this.section === PROFILE) {
      this.line(item.title, item.note, () => {})
    } else if (this.section === FAVORITES && !this.folder) {
      Row() {
        Column() {
          this.line(item.title, item.note, () => { this.enter(this.section, item.id, item.title); })
        }.layoutWeight(1)
        if (item.editable) { IconAction({ glass: false, label: '编辑', symbol: $r('sys.symbol.pencil_line'), run: () => this.prepare('编辑收藏夹', item) }) }
      }.width('100%').padding({ right: $r('app.float.hui_space_m') })
    } else {
      Row({ space: $r('app.float.hui_space_dense') }) {
        Row({ space: $r('app.float.hui_space_dense') }) {
          Image(item.cover).id(tileId(this.entryKey(item))).width(this.section === FOLLOWING ? 46 : 108).height(this.section === FOLLOWING ? 46 : 64)
            .backgroundColor($r('app.color.subtle')).borderRadius(this.section === FOLLOWING ? '50%' : $r('app.float.hui_radius_thumbnail')).objectFit(ImageFit.Cover)
          Column({ space: $r('app.float.hui_space_compact') }) {
            Text(item.title).fontWeight(FontWeight.Medium).fontSize($r('app.float.hui_font_size_compact')).fontColor($r('app.color.ink')).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(caption(item)).fontSize($r('app.float.hui_font_size_label')).fontColor($r('app.color.secondary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        }.layoutWeight(1).onVisibleAreaChange([0.65], (show: boolean) => startup.show(item.id, show, item.cid))
            .onClick(() => {
          if (this.section === FOLLOWING) { this.author(item.id, item.title); }
          else { this.play(item, this.entryKey(item)); }
        })
        if (this.section === FOLLOWING) {
          if (this.controls.groups.some((g: Group) => g.tagid > 0)) {
            this.tool('分组', () => this.prepare('设置分组', item))
          } else {
            IconAction({ glass: false, label: '查看' + item.title + '的主页', symbol: $r('sys.symbol.person'),
              run: () => this.author(item.id, item.title) })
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
      if (this.section === PROFILE) { ListItem() { this.identity() } }
      ForEach(this.listing.rows, (item: EntryItem) => {
        ListItem() { this.entry(item) }
          .transition(TransitionEffect.asymmetric(TransitionEffect.IDENTITY, Motion.fade(MotionStyle.Quick)))
          .backgroundColor($r('app.color.surface')).borderRadius($r('app.float.hui_radius_card'))
      }, (item: EntryItem) => JSON.stringify(item))
      if (!this.refreshing && (this.controls.busy || this.listing.error || !this.listing.rows.length)) {
        ListItem() {
          Row() {
            if (this.controls.busy) {
              LoadingProgress().width($r('app.float.hui_size_32')).height($r('app.float.hui_size_32')).color(this.ui.accent)
            } else if (this.listing.error) {
              RetryAction({ message: this.listing.error, run: () => this.load(this.listing.retryMore) })
            } else {
              HuiEmptyState({ message: '暂无内容' }).margin({ top: $r('app.float.hui_empty_offset') })
            }
          }.width('100%').justifyContent(FlexAlign.Center)
        }
      }
    }.scrollBar(BarState.Off).contentStartOffset(this.topInset).contentEndOffset(this.clearance)
      .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
      .opacity(0.55 + 0.45 * this.entrance.progress)
      .translate({ y: 6 * (1 - this.entrance.progress) })
      .onVisibleAreaChange([0], (visible: boolean) => this.entrance.visibility(visible))
      .onScrollStart(() => this.entrance.stop())
      .onTouch((event: TouchEvent) => { if (event.type === TouchType.Down) { this.entrance.stop(); } })
      .attributeModifier(new PagedList(this.listing.pagination, () => this.prefetch(), false, (delta: number) => {
        if (!this.positions.restoring && !this.refreshing) {
          huiReportScroll(this.page.scroller, delta, this.scroll);
        }
      }))
      .enabled(!this.controls.removing).height('100%').width('100%').divider({ strokeWidth: 5, color: $r('app.color.start') })
  }

  build() {
    Stack() {
      Column({ space: $r('app.float.hui_space_m') }) {
        if (!this.section) {
          Scroll(this.page.scroller) {
            Column({ space: $r('app.float.hui_space_m') }) {
              this.identity()
              HuiCard({ theme: this.ui, surface: $r('app.color.surface') }) {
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
              .pullToRefresh(!this.controls.removing && (!this.controls.busy || this.refreshing))
              .onRefreshing(() => this.refreshList())
          } else {
            Column() { this.entries() }.layoutWeight(1).width('100%')
          }
        }
      }.padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') }).height('100%').width('100%').constraintSize({ maxWidth: READING_WIDTH }).backgroundColor($r('app.color.start'))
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
