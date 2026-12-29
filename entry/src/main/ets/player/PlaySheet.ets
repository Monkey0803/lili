import { Recent } from '../data/Recent';
import { RotationSetting } from './RotationSetting';
import { PHONE_ROTATION } from './PhoneRotation';
import { ANIME_MODES } from './AnimeOutput';
import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { HuiSheetHeader, HuiTheme, HuiButton, huiMenuOptions, HuiMenu, HuiSettingRow, MenuSpec } from 'harmony_ui';
import { SwitchControl } from '../ui/Appearance';
import { choiceMenu, MenuLabel, PREFERENCE_VALUE_MAX } from '../ui/Menu';
import { MODES, playbackModes, PlayPlan, TIMER_LABELS, TIMER_VALUES } from './PlayPlan';
import { Playback } from './Playback';
import { CODECS, timeLabel } from '../data/Bili';

@Component
export struct PlaySheet {
  @Consume ui: HuiTheme;
  recent: Recent = new Recent();
  @Prop uid: string;
  rotationChanged: () => void = () => {};
  @ObjectLink player: Playback;
  @ObjectLink plan: PlayPlan;
  @Prop community: boolean = false;
  @Prop animeMode: number = 0;
  @Prop fallback: boolean = false;
  @Prop canChange: boolean = false;
  selectAnime: (mode: number) => void = () => {};
  @Prop multiple: boolean;
  @Link panel: string;
  @Link backgroundPlay: boolean;
  choose: (mode: number) => void = () => {};
  pip: () => void = () => {};

  private menu(timer: boolean): MenuSpec {
    if (timer) {
      return choiceMenu(TIMER_LABELS, TIMER_VALUES.indexOf(this.plan.minutes),
        (index: number) => this.plan.schedule(TIMER_VALUES[index]));
    }
    const modes = playbackModes(this.multiple);
    return choiceMenu(modes.map((mode: number) => MODES[mode]), modes.indexOf(this.plan.mode),
      (index: number) => this.choose(modes[index]));
  }

  private codecMenu(): MenuSpec {
    const player = this.player;
    return choiceMenu(CODECS, player.preferred, player.bindStreamChoice((index: number) => player.selectCodec(index)),
      undefined, (index: number) => player.canSelectCodec(index));
  }

  @Builder
  codecOptions() {
    HuiMenu(this.codecMenu().inWindow(this.getUIContext()), this.ui)
  }

  @Builder
  animeOptions() {
    HuiMenu(choiceMenu(ANIME_MODES, this.animeMode, this.selectAnime).inWindow(this.getUIContext()), this.ui)
  }

  @Builder
  options(timer: boolean) {
    HuiMenu(this.menu(timer).inWindow(this.getUIContext()), this.ui)
  }

  @Builder
  preference(timer: boolean) {
    Row() {
      HuiSettingRow({ title: timer ? '定时关闭' : '播放模式' }) {
        MenuLabel({ compact: true, label: timer ? (this.plan.remaining ? '剩余 ' + timeLabel(this.plan.remaining) :
          this.plan.endAfter ? '播完本集' : '关闭') : MODES[this.plan.mode] }).constraintSize({ maxWidth: PREFERENCE_VALUE_MAX })
      }
    }.width('100%').accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
      .bindMenu(this.options(timer), huiMenuOptions(this.ui, { placement: Placement.BottomRight }))
  }

  build() {
    Column() {
      HuiSheetHeader({ theme: this.ui, title: '播放设置',
        close: () => { this.panel = ''; } })
      Scroll() {
        Column({ space: $r('app.float.hui_space_m') }) {
          Row() {
            HuiButton({ theme: this.ui, showIcon: true, icon: $r('sys.symbol.smal_window_playback'), label: '画中画',
              compact: true, onTap: () => { this.panel = ''; this.pip(); } })
            Blank()
            Text('后台播放').flexShrink(1).fontSize($r('app.float.hui_font_size_compact')).fontColor($r('app.color.ink')).margin({ right: $r('app.float.hui_space_dense') })
            SwitchControl({ label: '后台播放', checked: this.backgroundPlay,
              change: (value: boolean) => { this.backgroundPlay = value; } })
          }.width('100%')
          Text('开启后可在锁屏或切换应用时继续播放').fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary'))
          Divider().color($r('app.color.subtle'))
          Column() {
            this.preference(false)
            this.preference(true)
            if (PHONE_ROTATION) {
              RotationSetting({ compact: true, recent: this.recent, uid: this.uid, changed: this.rotationChanged })
            }
            Row() {
              HuiSettingRow({ title: '视频编码' }) {
                MenuLabel({ compact: true, label: this.player.preferred === this.player.codec || !this.player.codec ?
                  CODECS[this.player.preferred] : CODECS[this.player.preferred] + ' · 当前 ' + CODECS[this.player.codec] })
                  .constraintSize({ maxWidth: PREFERENCE_VALUE_MAX })
              }
            }.width('100%').accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
              .enabled(this.player.ready).opacity(this.player.ready ? 1 : 0.5)
              .bindMenu(this.codecOptions(), huiMenuOptions(this.ui, { placement: Placement.BottomRight }))
            Row() {
              HuiSettingRow({ title: 'Anime4K 超分' }) {
                MenuLabel({ compact: true, label: this.fallback ? '已回退原画' : ANIME_MODES[this.animeMode] })
              }
            }.width('100%').accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
              .enabled(this.canChange).opacity(this.canChange ? 1 : 0.5)
              .bindMenu(this.animeOptions(), huiMenuOptions(this.ui, { placement: Placement.BottomRight }))
            if (this.community) {
              HuiSettingRow({ title: '空降助手', clickable: true, onAction: () => { this.panel = '空降助手'; } }) {
                SymbolGlyph($r('sys.symbol.chevron_right')).fontSize($r('app.float.hui_icon_14')).fontColor([$r('app.color.secondary')])
              }
            }
            HuiSettingRow({ title: '字幕与画面', clickable: true, onAction: () => { this.panel = '字幕与画面'; } }) {
              SymbolGlyph($r('sys.symbol.chevron_right')).fontSize($r('app.float.hui_icon_14')).fontColor([$r('app.color.secondary')])
            }
          }.width('100%')
        }.width('100%').alignItems(HorizontalAlign.Start).padding({ bottom: $r('app.float.hui_space_m') })
      }.scrollBar(BarState.Off).layoutWeight(1).align(Alignment.Top)
        .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
    }.width('100%').height('100%').padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') })
  }
}
