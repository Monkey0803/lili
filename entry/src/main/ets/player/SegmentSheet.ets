import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { HuiSheetHeader, HuiSettingRow, HuiTheme, HuiMenu, huiMenuOptions } from 'harmony_ui';
import { choiceMenu, MenuLabel } from '../ui/Menu';
import { SwitchControl } from '../ui/Appearance';
import { Recent } from '../personal/Recent';
import { timeLabel } from '../data/Bili';
import { Clip, LABELS, MINIMUMS, POLICIES, Rules, TYPES } from './Segments';
import { readRules } from './SegmentService';

export const CLIP_COLORS: string[] = ['#46D77D', '#FFBC48', '#C490FF', '#FF7799', '#FFDB44',
  '#5EDBFF', '#728CFF', '#71E6CD', '#EA86DD', '#BCA3FF', '#6DC7FA', '#FF604B'];

@Component
export struct SegmentSheet {
  @Consume ui: HuiTheme;
  @Link panel: string;
  @Prop @Watch('aboutToAppear') uid: string;
  @Prop playback: boolean = false;
  @Prop clips: Clip[] = [];
  @Prop status: string = '';
  recent: Recent = new Recent();
  changed: () => void = () => {};
  retry: () => void = () => {};
  locate: (ms: number) => void = () => {};
  @State private rules: Rules = new Rules();

  aboutToAppear(): void { this.rules = readRules(this.recent, this.uid); }

  private refresh(): void {
    this.rules = readRules(this.recent, this.uid);
    this.changed();
  }

  private labels(kind: number): string[] {
    if (kind < 0) { return MINIMUMS.map((v: number) => v ? v + ' 秒' : '不限'); }
    return kind === 2 || kind === 4 ? POLICIES.slice(3) : POLICIES;
  }

  private index(kind: number): number {
    if (kind < 0) { return MINIMUMS.indexOf(this.rules.minimum); }
    return this.rules.modes[kind] - (kind === 2 || kind === 4 ? 3 : 0);
  }

  @Builder
  options(kind: number) {
    HuiMenu(choiceMenu(this.labels(kind), this.index(kind), (index: number) => {
      if (kind < 0) {
        this.recent.saveOption(this.uid, 'segments.minimum', MINIMUMS[index]);
      } else {
        const modes = this.rules.modes.slice();
        modes[kind] = index + (kind === 2 || kind === 4 ? 3 : 0);
        this.recent.saveSegmentModes(this.uid, modes);
      }
      this.refresh();
    }).inWindow(this.getUIContext()), this.ui)
  }

  @Builder
  rule(kind: number) {
    Row() {
      if (kind >= 0) {
        Row().backgroundColor(CLIP_COLORS[kind]).borderRadius($r('app.float.hui_radius_indicator'))
          .width($r('app.float.hui_space_s')).height($r('app.float.hui_space_s')).margin({ right: 8 })
      }
      Column() {
        HuiSettingRow({ title: kind < 0 ? '最短片段时长' : LABELS[kind] }) {
          MenuLabel({ label: this.labels(kind)[this.index(kind)] })
        }
      }.layoutWeight(1)
    }.width('100%').accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
      .bindMenu(this.options(kind), huiMenuOptions(this.ui, { placement: Placement.BottomRight }))
  }

  private description(c: Clip): string {
    if (c.action === 'full') { return '整片标记'; }
    const start = timeLabel(c.start / 1000);
    if (c.action === 'poi') { return start; }
    return start + ' – ' + timeLabel(c.end / 1000) + (c.action === 'mute' ? ' · 静音' : '');
  }

  build() {
    Column() {
      HuiSheetHeader({ theme: this.ui, title: '空降助手', close: () => { this.panel = ''; } })
      Scroll() {
        Column() {
          HuiSettingRow({ title: '启用空降助手' }) {
            SwitchControl({ label: '启用空降助手', checked: this.rules.enabled, change: (value: boolean) => {
              this.recent.setSetting(this.uid, 'segments', value);
              this.refresh();
            } })
          }
          Text('开启后会向 bsb.prts.cc 发送视频 BV 号和分 P 编号（CID），查询社区标记。不发送 B 站登录信息。')
            .fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary')).margin({ bottom: 12 })
          if (this.rules.enabled) {
            if (this.playback) {
              Divider().color($r('app.color.subtle'))
              Text('当前片段').fontColor($r('app.color.secondary')).margin({ top: 12 })
              if (this.status || !this.clips.length) {
                Row() {
                  Text(this.status || '暂无可显示的片段').fontColor($r('app.color.secondary'))
                  Blank()
                  if (this.status !== '正在查询片段') {
                    Text(this.status ? '重试' : '刷新').fontColor(this.ui.accent).height($r('app.float.hui_tap_target_size'))
                      .accessibilityRole(AccessibilityRoleType.BUTTON).onClick(() => this.retry())
                  }
                }.height($r('app.float.hui_tap_target_size')).width('100%')
              } else {
                ForEach(this.clips, (c: Clip) => {
                  HuiSettingRow({ title: LABELS[c.kind], clickable: c.action !== 'full',
                    onAction: () => {
                      if (c.action !== 'full') { this.panel = ''; this.locate(c.start); }
                    } }) {
                    Text(this.description(c)).fontColor(c.action === 'full' ? $r('app.color.secondary') : this.ui.accent)
                      .fontSize($r('app.float.hui_font_size_caption'))
                  }
                }, (c: Clip) => c.key + ':' + c.end)
              }
            }
            Divider().color($r('app.color.subtle'))
            this.rule(-1)
            Text('短于设定时长的片段仅显示。处理方式由标记决定，可跳过或静音。')
              .fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary'))
            ForEach(TYPES, (name: string, index: number) => { this.rule(index) }, (name: string) => name)
          }
        }.width('100%').alignItems(HorizontalAlign.Start).padding({ bottom: 16 })
      }.layoutWeight(1).align(Alignment.Top).edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
    }.width('100%').height('100%').padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') })
  }
}
