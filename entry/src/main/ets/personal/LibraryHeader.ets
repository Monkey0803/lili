import { deviceInfo } from '@kit.BasicServicesKit';
import { READING_WIDTH } from '../ui/Responsive';
import { AppButtonVariant, HuiButton, HuiChipGroup, HuiChipGroupController, HuiChoiceChip, HuiTextInput, huiMenuOptions, HuiMenu, HuiTheme } from 'harmony_ui';
import { IconAction } from '../ui/Appearance';
import { MenuLabel } from '../ui/Menu';
import { TITLE_HEIGHT } from '../ui/NavigationStyle';
import { FAVORITES, FOLLOWING, LATER } from './Library';
import { LibraryControls, writableLibrary } from './LibraryControls';

@Component
export struct LibraryHeader {
  @Consume ui: HuiTheme;
  @ObjectLink controls: LibraryControls;
  @Prop section: string;
  @Prop folder: string;
  @Prop folderName: string;
  @Prop signedIn: boolean;

  @State moreVisible: boolean = false;

  @Builder
  moreMenu() {
    HuiMenu(this.controls.actions(this.section, this.signedIn, this.folder).inWindow(this.getUIContext()), this.ui)
  }

  private hint(): string {
    if (this.folderName) { return '在「' + this.folderName + '」中搜索'; }
    if (this.section !== FAVORITES) { return '在列表中查找'; }
    if (this.controls.scope === '跨夹') { return '搜索所有收藏夹中的视频'; }
    return '搜索' + (this.controls.scope || '收藏夹');
  }

  @Builder
  selection() {
    Row() {
      HuiButton({ theme: this.ui, label: '取消', variant: AppButtonVariant.TEXT, compact: true,
        onTap: () => this.controls.back() })
      Text('已选 ' + this.controls.chosen.length + ' 项').layoutWeight(1).textAlign(TextAlign.Center)
        .fontSize($r('app.float.hui_font_size_section')).maxFontScale(1.3).fontColor($r('app.color.ink')).maxLines(1)
      HuiButton({ theme: this.ui, label: this.controls.allSelected() ? '全不选' : '全选', variant: AppButtonVariant.TEXT, compact: true,
        disabled: this.controls.busy || !this.controls.selectableCount, onTap: () => this.controls.selectAll() })
    }.width('100%').height(TITLE_HEIGHT).backgroundColor($r('app.color.surface')).enabled(!this.controls.removing)
      .padding({ left: $r('app.float.hui_space_s'), right: $r('app.float.hui_space_s') })
  }

  @Builder
  normal() {
    Row({ space: $r('app.float.hui_space_s') }) {
      if (this.section !== FOLLOWING) {
        HuiTextInput({ theme: this.ui, compact: true, maxFontScale: 1.25, text: this.controls.draft, limit: 60,
          placeholder: this.hint(), enterKeyType: EnterKeyType.Search,
          onChange: (value: string) => {
            this.controls.draft = value;
            if (!value && this.controls.query) { this.controls.filterList(this.controls.scope); }
          },
          onSubmit: () => this.controls.filterList(this.controls.scope) }).layoutWeight(1)
      } else {
        Row() {
          MenuLabel({ label: this.controls.groupLabel() })
            .bindMenu(HuiMenu(this.controls.groupOptions().inWindow(this.getUIContext()), this.ui), huiMenuOptions(this.ui))
        }.layoutWeight(1)
      }
      if (this.section === LATER && !this.controls.removing) {
        IconAction({ compact: true, label: '全部连播', symbol: $r('sys.symbol.play_fill'),
          disabled: this.controls.busy, run: () => this.controls.playAll() })
      }
      if (this.controls.removing) {
        LoadingProgress().width($r('app.float.hui_size_32')).height($r('app.float.hui_size_32'))
          .color(this.ui.accent).accessibilityText(this.controls.removing)
      } else if (this.section === FAVORITES && !this.folder) {
        IconAction({ compact: true, label: '新建收藏夹', disabled: this.controls.busy, symbol: $r('sys.symbol.plus'),
          run: () => this.controls.prepare('新建收藏夹') })
      } else if (this.section === FOLLOWING && this.controls.group <= 0) {
        IconAction({ compact: true, label: '新建分组', symbol: $r('sys.symbol.plus'),
          run: () => this.controls.prepare('新建分组') })
      } else if (this.section !== FAVORITES || writableLibrary(this.section, this.folder)) {
        IconAction({ compact: true, label: this.section === FOLLOWING ? '管理分组' : this.section + '更多操作',
          symbol: $r('sys.symbol.more'), disabled: this.controls.busy, run: () => { this.moreVisible = true; } })
          .bindMenu(this.moreVisible, this.moreMenu(), huiMenuOptions(this.ui, {
            placement: Placement.BottomRight, onDisappear: () => { this.moreVisible = false; }
          }))
      }
    }.width('100%').height(TITLE_HEIGHT)
      .padding({ left: $r('app.float.hui_title_leading'), right: $r('app.float.hui_space_s') })
      .enabled((this.section !== FOLLOWING || !this.controls.busy) && !this.controls.removing).hitTestBehavior(HitTestMode.Transparent)
  }

  build() {
    if (this.controls.bulk) {
      this.selection()
    } else {
      this.normal()
    }
  }
}

export const LIBRARY_FILTER_HEIGHT: number = 48;
const CHIP_GAP: number = 8;
const CHIP_PADDING: number = 32;
const MIN_LABEL_WIDTH: number = 24; // Two 12 vp glyphs on a 320 vp screen.

@Component
export struct LibraryFilters {
  @Prop labels: string[];
  @Consume ui: HuiTheme;
  @ObjectLink controls: LibraryControls;
  @State widthVp: number = 0;
  private readonly controller: HuiChipGroupController = new HuiChipGroupController('libraryCategories');

  // ChipGroupV2 reserves 16 vp on each side of a custom-height label.
  private gap(): number {
    const count = this.labels.length;
    return Math.max(2, Math.min(CHIP_GAP, (this.widthVp - count * (CHIP_PADDING + MIN_LABEL_WIDTH)) / (count - 1)));
  }

  private itemWidth(): number {
    return (this.widthVp - this.gap() * (this.labels.length - 1)) / this.labels.length;
  }

  private labelSize(): number {
    const ui = this.getUIContext();
    const letters = Math.max(...this.labels.map((label: string) => label.length));
    return Math.min(ui.px2vp(ui.fp2px(14)), 20, Math.floor((this.itemWidth() - CHIP_PADDING) / letters));
  }

  private pick(index: number): void {
    const scope = index === 0 ? '' : this.labels[index];
    if (scope !== this.controls.scope) { this.controls.filterList(scope); }
  }

  build() {
    Row() {
      Row({ space: this.gap() }) {
        if (deviceInfo.apiAvailable('26.0.0')) {
          HuiChipGroup({ controller: this.controller, theme: this.ui, labels: this.labels, edgeSpace: 0,
            itemHeight: 36, groupHeight: 44, itemWidth: this.itemWidth(), itemSpace: this.gap(), labelSizeVp: this.labelSize(),
            selectedIndex: this.labels.indexOf(this.controls.scope || this.labels[0]),
            onSelectedIndexChange: (index: number) => this.pick(index) }).layoutWeight(1)
        } else {
          ForEach(this.labels, (label: string, index: number) => {
            HuiChoiceChip({ theme: this.ui, compact: true, block: true, label: label,
              selected: (this.controls.scope || this.labels[0]) === label, onPick: () => this.pick(index) }).layoutWeight(1)
          })
        }
      }.width('100%').onSizeChange((_, size) => { this.widthVp = Number(size.width); })
    }.width('100%').constraintSize({ maxWidth: READING_WIDTH }).height(LIBRARY_FILTER_HEIGHT)
      .padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') })
      .enabled(!this.controls.removing)
  }
}
