import { HuiMenu, HuiSettingRow, HuiTheme, huiMenuOptions } from 'harmony_ui';
import { choiceMenu, MenuLabel, PREFERENCE_VALUE_MAX } from '../ui/Menu';
import { Recent } from '../data/Recent';
import { rotationMode, ROTATION_KEY, ROTATION_MODES } from './VideoRotation';

@Component
export struct RotationSetting {
  @Consume ui: HuiTheme;
  icon?: Resource;
  @Prop compact: boolean = false;
  recent: Recent = new Recent();
  @Prop @Watch('load') uid: string;
  @State private mode: number = 0;
  changed: () => void = () => {};

  aboutToAppear(): void { this.load(); }

  load(): void { this.mode = rotationMode(this.recent, this.uid); }

  @Builder
  options() {
    HuiMenu(choiceMenu(ROTATION_MODES, this.mode, (mode: number) => {
      if (mode !== this.mode) {
        this.mode = mode;
        this.recent.saveOption(this.uid, ROTATION_KEY, mode);
        this.changed();
      }
    }).inWindow(this.getUIContext()), this.ui)
  }

  build() {
    Row() {
      HuiSettingRow({ title: '视频自动旋转', icon: this.icon, accent: this.ui.accent }) {
        MenuLabel({ compact: this.compact, label: ROTATION_MODES[this.mode] }).constraintSize({ maxWidth: PREFERENCE_VALUE_MAX })
      }
    }.width('100%').accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
      .bindMenu(this.options(), huiMenuOptions(this.ui, { placement: Placement.BottomRight }))
  }
}
