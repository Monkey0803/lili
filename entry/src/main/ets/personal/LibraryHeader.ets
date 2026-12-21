import { huiMenuOptions, HuiMenu, HuiTheme } from 'harmony_ui';
import { IconAction } from '../ui/Appearance';
import { MenuLabel } from '../ui/Menu';
import { TITLE_HEIGHT } from '../ui/NavigationStyle';
import { FAVORITES, FOLLOWING } from './Library';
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
      if (this.section === FOLLOWING) {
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
      .enabled(!this.controls.busy && !this.controls.removing).hitTestBehavior(HitTestMode.Transparent)
  }
}
