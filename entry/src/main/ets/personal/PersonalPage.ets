import { HuiTheme } from '@yostar/harmony-ui';
import { IconAction, SwitchControl } from '../ui/Appearance';
import { Toast } from '@monkey0803/toast-kit';
import { Group, listGroups, memberships, assign, nameGroup, nameFolder, deleteContainer, moveVideo, removeVideo, clearList } from './Management';
import { folders, Folder } from '../social/Api';
import { SETTINGS } from './SettingsPage';
import { Accounts } from '../account/Accounts';
import { Identity } from '../account/Passport';
import { Recent } from './Recent';
import { HISTORY, LATER, FAVORITES, FOLLOWING, PROFILE, EntryItem, library, merge, caption } from './Library';

@Component
export struct PersonalPage {
  @Consume ui: HuiTheme;
  @ObjectLink accounts: Accounts;
  @Link @Watch('reset') section: string;
  @Link @Watch('reset') folder: string;
  @Prop @Watch('returned') watching: boolean = false;
  recent: Recent = new Recent();
  settings: () => void = () => {};
  back: () => void = () => {};
  messages: () => void = () => {};
  manage: () => void = () => {};
  play: (v: EntryItem) => void = () => {};
  author: (uid: string, name: string) => void = () => {};
  private options: string[] = [HISTORY, LATER, FAVORITES, FOLLOWING, PROFILE];
  @State rows: EntryItem[] = [];
  @State folderName: string = '';
  @State next: string = '';
  @State error: string = '';
  @State busy: boolean = false;
  @State removing: string = '';
  @State editing: boolean = false;
  @State kind: string = '';
  @State name: string = '';
  @State hiddenFolder: boolean = true;
  @State target?: EntryItem = undefined;
  @State destinations: Folder[] = [];
  @State groups: Group[] = [];
  @State group: number = -20;
  @State selected: number[] = [];
  private stamp: number = 0;
  private list: Scroller = new Scroller();

  private user(): Identity | undefined {
    return this.accounts.profiles.find((v: Identity) => v.uid === this.accounts.current);
  }
  aboutToDisappear(): void { this.stamp++; }
  returned(): void {
    if (!this.watching && this.section) {
      setTimeout(() => { if (!this.watching && this.section) { this.load(); } }, 0);
    }
  }
  reset(): void {
    this.stamp++;
    this.editing = false;
    this.group = -20;
    this.groups = [];
    this.rows = [];
    this.next = '';
    this.error = '';
    this.removing = '';
    this.busy = false;
    this.list.scrollEdge(Edge.Top);
    if (this.section && this.section !== SETTINGS) { this.load(); }
  }
  async load(more: boolean = false): Promise<void> {
    const id = ++this.stamp;
    const uid = this.accounts.current;
    this.error = '';
    this.busy = true;
    if (!more) {
      this.next = '';
      if (this.section === HISTORY) { this.rows = this.recent.read(uid); }
    }
    try {
      if (this.section === FOLLOWING && !more) {
        const groups = await listGroups().catch((): Group[] => []);
        if (!this.valid(id, uid)) { return; }
        this.groups = [{ tagid: -20, name: '全部', count: 0 }, ...groups];
        if (!groups.length) { this.error = '分组未加载'; this.group = -20; }
      }
      const page = await library(uid, this.section, this.folder, more ? this.next : '', this.group);
      if (id !== this.stamp) { return; }
      const base = this.section === HISTORY && !more ? this.recent.read(uid) : this.rows;
      this.rows = merge(more || this.section === HISTORY ? base : [], page.rows);
      this.next = page.next;
      console.info('Lili personal ' + this.section + ' folder=' + !!this.folder + ' count=' + this.rows.length);
    } catch (e) {
      if (id === this.stamp) { this.error = (e as Error).message || '加载失败'; }
    } finally { if (id === this.stamp) { this.busy = false; } }
  }
  private valid(id: number, uid: string): boolean {
    return this.stamp === id && this.accounts.current === uid;
  }

  private async apply(task: () => Promise<void>, refresh: boolean = true): Promise<void> {
    if (this.busy || this.removing) { return; }
    const id = this.stamp;
    const uid = this.accounts.current;
    this.removing = '处理中';
    try {
      await task();
      if (!this.valid(id, uid)) { return; }
      this.editing = false;
      this.error = '';
      if (refresh) { this.removing = ''; this.load(); }
    } catch (e) {
      if (this.valid(id, uid)) {
        Toast.showIn(this.getUIContext(), '操作失败，请刷新核对');
      }
    } finally { if (this.valid(id, uid)) { this.removing = ''; } }
  }

  private confirm(title: string, message: string, run: () => Promise<void>, reload: boolean = true): void {
    const id = this.stamp;
    const uid = this.accounts.current;
    this.getUIContext().showAlertDialog({
      title: title, message: message,
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: { value: '确认', action: () => {
        if (this.valid(id, uid)) { this.apply(run, reload); }
      } }
    });
  }

  private remove(item: EntryItem): void {
    const uid = this.accounts.current;
    const section = this.section;
    const scope = section === HISTORY ? (uid && item.cloudKey ? '本机及云端历史' : '本机历史') :
      section === LATER ? LATER : '此收藏夹';
    this.confirm('从' + scope + '移除？', item.title, async () => {
      const id = this.stamp;
      await removeVideo(section, item, this.folder, uid);
      if (section === HISTORY) { await this.recent.removeHistory(uid, item.id); }
      if (this.valid(id, uid)) { this.rows = this.rows.filter((v: EntryItem) => v.id !== item.id); }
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
    if (this.busy || this.removing) { return; }
    const id = this.stamp;
    const uid = this.accounts.current;
    this.target = item;
    this.kind = kind;
    this.name = kind === '编辑收藏夹' ? item?.title ?? '' :
      kind === '编辑分组' ? this.groups.find((g: Group) => g.tagid === this.group)?.name ?? '' : '';
    this.hiddenFolder = true;
    this.removing = '加载中';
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
    } finally { if (this.valid(id, uid)) { this.removing = ''; } }
  }

  private save(): void {
    const id = this.stamp;
    const uid = this.accounts.current;
    if (this.kind === '设置分组' && this.target) {
      const mid = this.target.id;
      this.apply(() => assign(mid, this.selected));
    } else if (this.section === FAVORITES) {
      this.apply(() => nameFolder(this.target, this.name, this.hiddenFolder, () => this.valid(id, uid)));
    } else {
      this.apply(() => nameGroup(this.kind === '编辑分组' ? this.group : 0, this.name));
    }
  }

  private deleteCurrent(): void {
    const folder = this.section === FAVORITES;
    const key = folder ? Number(this.target?.id) : this.group;
    const id = this.stamp;
    this.confirm(folder ? '删除收藏夹？' : '删除分组？', folder ?
      '将删除「' + this.target?.title + '」及其中所有收藏，无法撤销。' : '分组将被删除，保留关注关系。', async () => {
      await deleteContainer(folder, key);
      if (!folder && id === this.stamp) { this.group = -20; }
    });
  }

  @Builder
  editor() {
    Column({ space: 12 }) {
      Row() {
        Text(this.kind).fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
        Blank()
        IconAction({ label: '取消', symbol: $r('sys.symbol.xmark'), run: () => { this.editing = false; } })
      }.width('100%')
      if (this.kind === '移动到') {
        if (!this.destinations.length) { Text('请先创建其他收藏夹').fontColor($r('app.color.secondary')) }
        List() {
          ForEach(this.destinations, (f: Folder) => {
            ListItem() {
              Text(f.title).height(46).width('100%').fontColor($r('app.color.ink')).onClick(() => {
                const item = this.target;
                if (item) { this.apply(() => moveVideo(item, this.folder, f.id)); }
              })
            }
          })
        }.height(Math.min(this.destinations.length * 46, 260)).width('100%')
      } else {
        if (this.kind === '设置分组') {
          Text((this.target?.title ?? '') + ' · 可多选，取消全部将移到默认分组').fontSize(13).fontColor($r('app.color.secondary'))
          List() {
            ForEach(this.groups, (g: Group) => {
              if (g.tagid > 0) {
                ListItem() {
                  Row({ space: 10 }) {
                    Text(g.name).layoutWeight(1).fontColor($r('app.color.ink'))
                    if (this.selected.includes(g.tagid)) {
                      SymbolGlyph($r('sys.symbol.checkmark')).fontSize(18).fontColor([this.ui.accent])
                    }
                  }.height(46).width('100%').accessibilitySelected(this.selected.includes(g.tagid))
                    .onClick(() => {
                      this.selected = this.selected.includes(g.tagid) ?
                        this.selected.filter((n: number) => n !== g.tagid) : this.selected.concat([g.tagid]);
                    })
                }
              }
            }, (g: Group) => g.tagid + ':' + this.selected.includes(g.tagid))
          }.height(Math.min(this.groups.filter((g: Group) => g.tagid > 0).length * 46, 260)).width('100%')
        } else {
          TextInput({ text: this.name, placeholder: '输入名称' }).maxLength(this.section === FAVORITES ? 20 : 16)
            .onChange((value: string) => { this.name = value; })
          if (this.kind === '新建收藏夹') {
            Row() {
              Text('私密收藏夹').fontSize(15)
              Blank()
              SwitchControl({ label: '私密收藏夹', checked: this.hiddenFolder,
                change: (value: boolean) => { this.hiddenFolder = value; } })
            }.width('100%')
          }
        }
        Button('保存').backgroundColor(this.ui.fill).width('100%').enabled(this.kind === '设置分组' || !!this.name.trim())
          .onClick(() => this.save())
        if (this.kind === '编辑收藏夹' || this.kind === '编辑分组') {
          Text(this.section === FAVORITES ? '删除收藏夹' : '删除分组').fontColor(this.ui.accent).height(38)
            .onClick(() => this.deleteCurrent())
        }
      }
    }.enabled(!this.removing).padding(20).width('100%')
  }

  @Builder
  tool(label: string, run: () => void) {
    Text(label).fontSize(14).height(36).fontColor(this.ui.accent).onClick(run)
  }

  @Builder
  tools() {
    Column({ space: 5 }) {
      Row({ space: 18 }) {
        if (this.section === HISTORY) {
          this.tool('清空本机历史', () => this.clear(true))
          if (this.accounts.current) { this.tool('清空云端历史', () => this.clear(false)) }
        } else if (this.section === LATER) {
          this.tool('移除已观看', () => this.clear(false, true))
          this.tool('清空稍后再看', () => this.clear(false))
        } else if (this.section === FAVORITES) {
          IconAction({ label: '新建收藏夹', symbol: $r('sys.symbol.plus'), run: () => this.prepare('新建收藏夹') })
        } else if (this.section === FOLLOWING) {
          IconAction({ label: '新建分组', symbol: $r('sys.symbol.plus'), run: () => this.prepare('新建分组') })
          if (this.group > 0) { IconAction({ label: '编辑分组', symbol: $r('sys.symbol.pencil_line'), run: () => this.prepare('编辑分组') }) }
        }
        Blank()
        Text(this.removing || this.rows.length + ' 项').fontSize(13).fontColor($r('app.color.secondary'))
      }.width('100%')
      if (this.section === FOLLOWING) {
        Scroll() {
          Row({ space: 10 }) {
            ForEach(this.groups, (g: Group) => {
              Text(g.name).fontSize(14).fontColor(this.group === g.tagid ? Color.White : $r('app.color.ink'))
                .height(32).padding({ left: 13, right: 13 }).borderRadius(16)
                .backgroundColor(this.group === g.tagid ? this.ui.fill : $r('app.color.surface')).onClick(() => {
                  this.group = g.tagid;
                  this.rows = [];
                  this.list.scrollEdge(Edge.Top);
                  this.load();
                })
            }, (g: Group) => g.tagid + ':' + g.name + ':' + this.group)
          }
        }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
      }
    }.width('100%').enabled(!this.busy && !this.removing)
  }

  @Builder
  identity() {
    Row({ space: 12 }) {
      if (this.user()?.avatar) {
        Image(this.user()?.avatar).width(58).height(58).borderRadius(29)
      } else {
        Text(this.accounts.current ? '我' : '客').width(58).height(58).borderRadius(29)
          .backgroundColor(this.ui.tint).fontColor(this.ui.accent).fontSize(22).textAlign(TextAlign.Center)
      }
      Column({ space: 6 }) {
        Text(this.user()?.name ?? '游客').fontSize(19).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink')).maxLines(1)
        Text(this.accounts.current ? 'UID ' + this.accounts.current : '登录后查看云端内容').fontSize(13).fontColor($r('app.color.secondary'))
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      Button(this.accounts.current ? '账号管理' : '登录').fontSize(14).height(36)
        .backgroundColor(this.ui.fill).onClick(this.manage)
    }.padding(16).width('100%').backgroundColor(this.ui.tint).borderRadius(18)
  }
  @Builder
  line(title: string, note: string, action: () => void) {
    Row() {
      Text(title).layoutWeight(1).maxLines(1).fontColor($r('app.color.ink')).fontSize(16).textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(note).fontSize(14).fontColor($r('app.color.secondary'))
      if (this.section !== PROFILE) {
        SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([$r('app.color.secondary')]).margin({ left: 8 })
      }
    }.height(56).width('100%').padding({ left: 16, right: 16 }).onClick(action)
  }
  @Builder
  entry(item: EntryItem) {
    if (this.section === PROFILE) {
      this.line(item.title, item.note, () => {})
    } else if (this.section === FAVORITES && !this.folder) {
      Row() {
        Column() {
          this.line(item.title, item.note, () => { this.folderName = item.title; this.folder = item.id; })
        }.layoutWeight(1)
        if (item.editable) { IconAction({ label: '编辑', symbol: $r('sys.symbol.pencil_line'), run: () => this.prepare('编辑收藏夹', item) }) }
      }.width('100%').padding({ right: 12 })
    } else {
      Row({ space: 10 }) {
        Image(item.cover).width(this.section === FOLLOWING ? 46 : 108).height(this.section === FOLLOWING ? 46 : 64)
          .backgroundColor($r('app.color.subtle')).borderRadius(this.section === FOLLOWING ? 23 : 8).objectFit(ImageFit.Cover)
        Column({ space: 6 }) {
          Text(item.title).fontSize(15).fontColor($r('app.color.ink')).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(caption(item)).fontSize(12).fontColor($r('app.color.secondary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        if (this.section === FOLLOWING) {
          if (this.groups.some((g: Group) => g.tagid > 0)) {
            this.tool('分组', () => this.prepare('设置分组', item))
          } else { Text('主页').fontSize(13).fontColor(this.ui.accent) }
        } else {
          if (this.section === FAVORITES) { this.tool('移动', () => this.prepare('移动到', item)) }
          IconAction({ label: '移除', symbol: $r('sys.symbol.trash'), run: () => this.remove(item) })
        }
      }.width('100%').padding(10).onClick(() => {
        if (this.section === FOLLOWING) { this.author(item.id, item.title); }
        else { this.play(item); }
      })
    }
  }
  build() {
    Column({ space: 14 }) {
      Row() {
        if (this.section) { IconAction({ label: '返回', symbol: $r('sys.symbol.chevron_left'), run: this.back }) } else { Blank().width(48) }
        Text(this.folder ? this.folderName : this.section || '我的').fontSize(18).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.ink')).layoutWeight(1).textAlign(TextAlign.Center).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.section) {
          IconAction({ label: '刷新', symbol: $r('sys.symbol.arrow_clockwise'),
            disabled: this.busy || !!this.removing, run: () => this.load() })
        } else { Blank().width(48) }
      }.width('100%')
      if (!this.section) {
        Scroll() {
          Column({ space: 14 }) {
            this.identity()
            Column() {
              ForEach(this.options, (name: string, index: number) => {
                if (index) { Divider().color($r('app.color.subtle')).width('90%') }
                this.line(name, name === HISTORY && !this.accounts.current ? '本机' : '', () => {
                  if (this.accounts.current || name === HISTORY) { this.section = name; }
                  else { this.manage(); }
                })
              })
              Divider().color($r('app.color.subtle')).width('90%')
              this.line('消息中心', '通知与私信', this.messages)
              Divider().color($r('app.color.subtle')).width('90%')
              this.line(SETTINGS, '外观、播放与隐私', this.settings)
            }.backgroundColor($r('app.color.surface')).borderRadius(16)
          }.width('100%')
        }.layoutWeight(1).width('100%').align(Alignment.Top).scrollBar(BarState.Off)
      } else {
        if (this.section === PROFILE) { this.identity() }
        if (this.section === HISTORY) {
          Text(this.accounts.current ? '云端历史与本机最近 30 条记录' : '仅保留本机最近 30 条游客记录')
            .fontSize(13).fontColor($r('app.color.secondary')).width('100%')
        }
        if (this.section !== PROFILE) { this.tools() }
        List({ scroller: this.list }) {
          ForEach(this.rows, (item: EntryItem) => {
            ListItem() { this.entry(item) }.backgroundColor($r('app.color.surface')).borderRadius(12)
          }, (item: EntryItem) => JSON.stringify(item))
          ListItem() {
            Row() {
              if (this.busy) {
                LoadingProgress().width(32).height(32).color(this.ui.accent)
              } else if (this.error || this.next) {
                Text(this.error ? this.error + ' · 重试' : '加载更多').height(48).fontColor(this.ui.accent).fontSize(14)
                  .onClick(() => this.load(!!this.next))
              } else if (!this.rows.length) {
                Text('暂无内容').fontSize(15).fontColor($r('app.color.secondary')).margin({ top: 60 })
              }
            }.width('100%').justifyContent(FlexAlign.Center)
          }
        }.enabled(!this.removing && !this.busy).layoutWeight(1).width('100%').divider({ strokeWidth: 5, color: $r('app.color.start') })
      }
    }.padding({ left: 16, right: 16 }).height('100%').width('100%').backgroundColor($r('app.color.start'))
      .bindSheet($$this.editing, this.editor(), { height: SheetSize.FIT_CONTENT, showClose: false })
  }
}
