import { deviceInfo } from '@kit.BasicServicesKit';
import { READING_WIDTH } from '../ui/Responsive';
import { HuiChipGroup, HuiChipGroupController, HuiChoiceChip, HuiTextInput, huiMenuOptions, HuiMenu, HuiTheme } from 'harmony_ui';
import { IconAction } from '../ui/Appearance';
import { MenuLabel } from '../ui/Menu';
import { TITLE_HEIGHT } from '../ui/NavigationStyle';
import { FAVORITES, FOLLOWING, HISTORY } from './Library';
import { LibraryControls } from './LibraryControls';

@Component
export struct LibraryHeader {
  @Consume ui: HuiTheme;
  @ObjectLink controls: LibraryControls;
  @Prop section: string;
  @Prop folderName: string;
  @Prop signedIn: boolean;

  @State moreVisible: boolean = false;

  @Builder
  moreMenu() {
    HuiMenu(this.controls.actions(this.section, this.signedIn).inWindow(this.getUIContext()), this.ui)
  }

  build() {
    Row({ space: $r('app.float.hui_space_s') }) {
      if (this.section === HISTORY) {
        HuiTextInput({ theme: this.ui, compact: true, text: this.controls.draft, limit: 60,
          placeholder: '在列表中查找', enterKeyType: EnterKeyType.Search,
          onChange: (value: string) => {
            this.controls.draft = value;
            if (!value && this.controls.query) { this.controls.filterHistory(this.controls.scope); }
          },
          onSubmit: () => this.controls.filterHistory(this.controls.scope) }).layoutWeight(1)
      } else if (this.section === FOLLOWING) {
        Row() {
          MenuLabel({ label: this.controls.groupLabel() })
            .bindMenu(HuiMenu(this.controls.groupOptions().inWindow(this.getUIContext()), this.ui), huiMenuOptions(this.ui))
        }.layoutWeight(1)
      } else {
        Text(this.folderName || this.section).fontSize($r('app.float.hui_font_size_title')).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ink')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
      }
      if (this.controls.removing) {
        LoadingProgress().width($r('app.float.hui_size_32')).height($r('app.float.hui_size_32'))
          .color(this.ui.accent).accessibilityText(this.controls.removing)
      } else if (this.section === FAVORITES && !this.folderName) {
        IconAction({ compact: true, label: '新建收藏夹', symbol: $r('sys.symbol.plus'),
          run: () => this.controls.prepare('新建收藏夹') })
      } else if (this.section === FOLLOWING && this.controls.group <= 0) {
        IconAction({ compact: true, label: '新建分组', symbol: $r('sys.symbol.plus'),
          run: () => this.controls.prepare('新建分组') })
      } else {
        IconAction({ compact: true, label: this.section === FOLLOWING ? '管理分组' : this.section + '更多操作',
          symbol: $r('sys.symbol.more'), disabled: this.controls.busy, run: () => { this.moreVisible = true; } })
          .bindMenu(this.moreVisible, this.moreMenu(), huiMenuOptions(this.ui, {
            placement: Placement.BottomRight, onDisappear: () => { this.moreVisible = false; }
          }))
      }
    }.width('100%').height(TITLE_HEIGHT)
      .padding({ left: $r('app.float.hui_title_leading'), right: $r('app.float.hui_space_s') })
      .enabled((this.section === HISTORY || !this.controls.busy) && !this.controls.removing).hitTestBehavior(HitTestMode.Transparent)
  }
}

export const HISTORY_FILTER_HEIGHT: number = 48;
const LABELS: string[] = ['全部', '视频', '直播', '专栏'];
const CHIP_GAP: number = 8;

@Component
export struct HistoryFilters {
  @Consume ui: HuiTheme;
  @ObjectLink controls: LibraryControls;
  @State widthVp: number = 0;
  private readonly controller: HuiChipGroupController = new HuiChipGroupController('historyCategories');

  private pick(index: number): void {
    const scope = index === 0 ? '' : LABELS[index];
    if (scope !== this.controls.scope) { this.controls.filterHistory(scope); }
  }

  build() {
    Row() {
      Row({ space: CHIP_GAP }) {
        if (deviceInfo.apiAvailable('26.0.0')) {
          HuiChipGroup({ controller: this.controller, theme: this.ui, labels: LABELS, edgeSpace: 0,
            itemHeight: 36, groupHeight: 44, itemWidth: (this.widthVp - CHIP_GAP * (LABELS.length - 1)) / LABELS.length,
            selectedIndex: LABELS.indexOf(this.controls.scope || LABELS[0]),
            onSelectedIndexChange: (index: number) => this.pick(index) }).layoutWeight(1)
        } else {
          ForEach(LABELS, (label: string, index: number) => {
            HuiChoiceChip({ theme: this.ui, compact: true, block: true, label: label,
              selected: (this.controls.scope || LABELS[0]) === label, onPick: () => this.pick(index) }).layoutWeight(1)
          })
        }
      }.width('100%').onSizeChange((_, size) => { this.widthVp = Number(size.width); })
    }.width('100%').constraintSize({ maxWidth: READING_WIDTH }).height(HISTORY_FILTER_HEIGHT)
      .padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') })
      .enabled(!this.controls.removing)
  }
}
