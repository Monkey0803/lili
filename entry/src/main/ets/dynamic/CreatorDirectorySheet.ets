import { HuiTheme, HuiSheetHeader, HuiButton, HuiMenu, huiMenuOptions, huiConfirmDialog } from 'harmony_ui';
import { EntryItem } from '../data/LibraryEntry';
import { Group } from '../personal/Management';
import { MenuLabel, choiceMenu } from '../ui/Menu';
import { RetryAction } from '../ui/Appearance';
import { PagedList } from '../ui/PagedList';
import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { CreatorDirectory, COLLECTIONS, PUBLIC, SPECIAL } from './CreatorDirectory';
import { Post } from './Activity';

@Component
export struct CreatorDirectorySheet {
  @Consume ui: HuiTheme;
  @ObjectLink directory: CreatorDirectory;
  @Prop uid: string;
  @Prop user: string;
  author: (uid: string, name: string) => void = () => {};
  openLink: (url: string) => void = () => {};
  play: (item: Post, anchor: string) => void = () => {};
  private scroller: Scroller = new Scroller();

  private activate(row: EntryItem): void {
    if (this.directory.writing) { return; }
    if (this.directory.section !== PUBLIC && this.directory.section !== COLLECTIONS) {
      this.directory.close();
      this.author(row.id, row.title);
    } else if (!this.directory.folder) {
      this.scroller.scrollEdge(Edge.Top);
      this.directory.open(this.uid, this.user, this.directory.section, row);
    } else {
      if (row.link) { this.directory.close(); this.openLink(row.link); return; }
      const post = new Post();
      post.id = post.bvid = row.id;
      post.title = row.title;
      post.cover = row.cover;
      this.directory.close();
      this.play(post, '');
    }
  }

  private confirm(group: number, action: string): void {
    const selected = this.directory.selected;
    if (!selected.length) { return; }
    huiConfirmDialog(this.getUIContext(), this.ui, action, '对所选 ' + selected.length + ' 人执行此操作？',
      '取消', '确定', () => {
        if (this.directory.selected === selected) { this.directory.apply(group); }
      }, false);
  }

  @Builder
  groupOptions() {
    HuiMenu(choiceMenu(this.directory.groups.map((g: Group) => g.name), -1, (index: number) => {
      const group = this.directory.groups[index];
      if (group) { this.confirm(group.tagid, '加入“' + group.name + '”'); }
    }).inWindow(this.getUIContext()), this.ui)
  }

  @Builder
  actions() {
    Row({ space: $r('app.float.hui_space_s') }) {
      Text('已选 ' + this.directory.selected.length).fontSize($r('app.float.hui_font_size_compact'))
        .fontColor($r('app.color.secondary')).layoutWeight(1)
      if (this.directory.groups.length) {
        Row() { MenuLabel({ label: '加入分组' }) }
          .bindMenu(this.groupOptions(), huiMenuOptions(this.ui))
      }
      HuiButton({ theme: this.ui, label: this.directory.section === SPECIAL ? '取消特别关注' : '特别关注',
        compact: true, onTap: () => this.confirm(-10, this.directory.section === SPECIAL ? '取消特别关注' : '特别关注') })
    }.width('100%').enabled(!this.directory.writing && !this.directory.loading)
  }

  @Builder
  entry(row: EntryItem) {
    Row({ space: $r('app.float.hui_space_m') }) {
      Row({ space: $r('app.float.hui_space_m') }) {
        if (row.cover) {
          Image(row.cover).height($r('app.float.hui_control_small'))
            .aspectRatio((this.directory.section === PUBLIC || this.directory.section === COLLECTIONS) ? 16 / 9 : 1)
            .borderRadius((this.directory.section === PUBLIC || this.directory.section === COLLECTIONS) ? $r('app.float.hui_radius_media') : $r('app.float.hui_radius_round_22'))
        }
        Column({ space: $r('app.float.hui_space_xs') }) {
          Text(row.title).fontSize($r('app.float.hui_font_size_body')).fontColor($r('app.color.ink'))
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(row.note).fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary'))
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      }.layoutWeight(1).constraintSize({ minHeight: $r('app.float.hui_tap_target_size') })
        .accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON).onClick(() => this.activate(row))
      if (this.directory.editable) {
        Checkbox().select(this.directory.selected.includes(row.id)).selectedColor(this.ui.accent)
          .enabled(!this.directory.writing).accessibilityText('选择' + row.title)
          .onChange((selected: boolean) => {
            if (selected !== this.directory.selected.includes(row.id)) { this.directory.toggle(row.id); }
          })
      }
    }.width('100%').padding({ top: $r('app.float.hui_space_xs'), bottom: $r('app.float.hui_space_xs') })
  }

  build() {
    Column({ space: $r('app.float.hui_space_s') }) {
      HuiSheetHeader({ theme: this.ui, title: this.directory.title, locked: this.directory.writing,
        close: () => this.directory.close() })
      if (this.directory.folder) {
        HuiButton({ theme: this.ui, label: this.directory.section === COLLECTIONS ? '返回合集' : '返回收藏夹', compact: true,
          onTap: () => { this.scroller.scrollEdge(Edge.Top); this.directory.open(this.uid, this.user, this.directory.section); } })
      }
      if (this.directory.status) {
        Text(this.directory.status).fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary'))
      }
      List({ scroller: this.scroller }) {
        ForEach(this.directory.rows, (row: EntryItem) => {
          ListItem() { this.entry(row) }
        }, (row: EntryItem) => this.directory.section + ':' + this.directory.folder + ':' + row.id)
        ListItem() {
          Row() {
            if (this.directory.loading || this.directory.writing) {
              LoadingProgress().width($r('app.float.hui_size_32')).height($r('app.float.hui_size_32')).color(this.ui.accent)
            } else if (this.directory.error) {
              RetryAction({ message: this.directory.error, run: () => this.directory.load() })
            } else if (this.directory.next) {
              HuiButton({ theme: this.ui, label: '加载更多', compact: true, onTap: () => this.directory.load() })
            } else if (!this.directory.rows.length) {
              Text(this.directory.folder ? '暂无可浏览的内容' : '暂无' + this.directory.section)
                .fontSize($r('app.float.hui_font_size_compact')).fontColor($r('app.color.secondary'))
            }
          }.width('100%').justifyContent(FlexAlign.Center)
        }
      }.layoutWeight(1).width('100%').edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
        .attributeModifier(new PagedList(this.directory.pagination, () => {
          if (this.directory.next && !this.directory.loading && !this.directory.error &&
            this.directory.pagination.take(this.directory.rows.length)) { this.directory.load(); }
        }))
      if (this.directory.selected.length) { this.actions() }
    }.width('100%').height('100%').padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l'),
      bottom: $r('app.float.hui_space_m') })
  }
}
