import { Motion, MotionStyle, Tempo } from 'harmony_motion';
import { EntryItem } from '../data/LibraryEntry';
import { AppButtonVariant, huiExtent } from 'harmony_ui';
import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { LibraryControls } from './LibraryControls';
import { HuiTheme, HuiButton, HuiTextInput, HuiSheetHeader } from 'harmony_ui';
import { SwitchControl } from '../ui/Appearance';
import { Group } from './Management';
import { Folder } from '../social/Api';
import { FAVORITES } from './Library';

@Component
export struct LibraryEditor {
  @Consume ui: HuiTheme;
  @ObjectLink controls: LibraryControls;
  @Prop section: string;
  @Prop kind: string;
  @Prop target: EntryItem | undefined = undefined;
  @Prop destinations: Folder[];
  @Link name: string;
  @Link selected: number[];
  @Link hiddenFolder: boolean;
  close: () => void = () => {};
  bulkMove: (folder: number) => void = () => {};
  move: (item: EntryItem, folder: number) => void = () => {};
  save: () => void = () => {};
  deleteCurrent: () => void = () => {};

  private choiceHeight(count: number): number {
    return Math.min(count * huiExtent(this.getUIContext(), $r('app.float.hui_tap_target_size')), 260);
  }

  build() {
    Column({ space: $r('app.float.hui_space_m') }) {
      HuiSheetHeader({ theme: this.ui, title: this.kind, locked: !!this.controls.removing,
        close: () => { this.close(); } })
      if (this.kind === '移动到' || this.kind.startsWith('批量')) {
        if (!this.destinations.length) { Text('请先创建其他收藏夹').fontColor($r('app.color.secondary')) }
        List() {
          ForEach(this.destinations, (f: Folder) => {
            ListItem() {
              Text(f.title).fontSize($r('app.float.hui_font_size_body'))
                .constraintSize({ minHeight: $r('app.float.hui_tap_target_size') }).width('100%').fontColor($r('app.color.ink')).onClick(() => {
                const item = this.target;
                if (item) { this.move(item, f.id); }
                else { this.bulkMove(f.id); }
              })
            }
          })
        }.scrollBar(BarState.Off).height(this.choiceHeight(this.destinations.length)).width('100%')
          .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
      } else {
        if (this.kind === '设置分组') {
          Text((this.target?.title ?? '') + ' · 可多选，取消全部将移到默认分组').fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary'))
          List() {
            ForEach(this.controls.groups, (g: Group) => {
              if (g.tagid > 0) {
                ListItem() {
                  Row({ space: $r('app.float.hui_space_dense') }) {
                    Text(g.name).fontSize($r('app.float.hui_font_size_body')).layoutWeight(1).fontColor($r('app.color.ink'))
                    if (this.selected.includes(g.tagid)) {
                      SymbolGlyph($r('sys.symbol.checkmark')).transition(Motion.state(MotionStyle.Quick)).fontSize($r('app.float.hui_icon_size_small')).fontColor([this.ui.accent])
                    }
                  }.constraintSize({ minHeight: $r('app.float.hui_tap_target_size') }).width('100%').accessibilitySelected(this.selected.includes(g.tagid))
                    .onClick(() => {
                      this.selected = this.selected.includes(g.tagid) ?
                        this.selected.filter((n: number) => n !== g.tagid) : this.selected.concat([g.tagid]);
                    })
                }
              }
            }, (g: Group) => g.tagid.toString())
          }.scrollBar(BarState.Off).height(this.choiceHeight(this.controls.groups.filter((g: Group) => g.tagid > 0).length)).width('100%')
            .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
        } else {
          HuiTextInput({ theme: this.ui, text: this.name, placeholder: '输入名称', limit: this.section === FAVORITES ? 20 : 16,
            onChange: (value: string) => { this.name = value; } })
          if (this.kind === '新建收藏夹') {
            Row() {
              Text('私密收藏夹').fontSize($r('app.float.hui_font_size_compact'))
              Blank()
              SwitchControl({ label: '私密收藏夹', checked: this.hiddenFolder,
                change: (value: boolean) => { this.hiddenFolder = value; } })
            }.width('100%')
          }
        }
        HuiButton({ theme: this.ui, label: '保存',
          block: true, disabled: !this.name.trim() && this.kind !== '设置分组', onTap: () => this.save() })
        if (this.kind === '编辑收藏夹' || this.kind === '编辑分组') {
          HuiButton({ theme: this.ui, label: this.section === FAVORITES ? '删除收藏夹' : '删除分组',
            variant: AppButtonVariant.DANGER_SOFT, block: true, onTap: () => this.deleteCurrent() })
        }
      }
    }.enabled(!this.controls.removing).padding($r('app.float.hui_space_xl')).width('100%')
  }
}
