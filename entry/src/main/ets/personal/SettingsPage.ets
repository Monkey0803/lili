import { RotationSetting } from '../player/RotationSetting';
import { PHONE_ROTATION } from '../player/PhoneRotation';
import { READING_WIDTH } from '../ui/Responsive';
import { HuiScrollBinding } from 'harmony_ui';
import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { HuiAppearance, HuiMaterialCapability } from 'harmony_ui';
import { HuiIconButton, HuiTheme, huiMenuOptions, HuiMenu, HuiSettingRow, HuiSheet, HuiSheetHeader, huiConfirmDialog, HuiSection, HuiCard, HuiSlider } from 'harmony_ui';
import { choiceMenu, MenuLabel, PREFERENCE_VALUE_MAX } from '../ui/Menu';
import { Wallpaper } from '../data/Wallpaper';
import { WallpaperBackground, wallpaperSurface, SwitchControl, appearance, appearanceStore } from '../ui/Appearance';
import { Toast } from 'toast_kit';
import { bundleManager } from '@kit.AbilityKit';
import { Recent } from '../data/Recent';
import { CODECS, QUALITIES, qualityLabel } from '../data/Bili';
import { HOLD_RATES, RATES, RATE_LABELS } from '../player/Playback';
import { MODES } from '../player/PlayPlan';
import { Composer, DanmakuStyle, styleFrom, resetDisplay } from '../player/Danmaku';
import { DanmakuPage } from '../player/Barrage';
import { DanmakuSheet } from '../player/DanmakuSheet';
import { Captions, CaptionStyle, readStyle } from '../player/Captions';
import { SegmentSheet } from '../player/SegmentSheet';
import { CaptionSheet } from '../player/CaptionSheet';

const IMMERSIVE: string = '沉浸光感';
const MATERIAL: string = '材质等级';
const PLAYER: string = '播放器';
const QUALITY: string = 'Wi-Fi 默认画质';
const MOBILE: string = '移动网络默认画质';
const CODEC: string = '优先编码';
const HOLD_RATE: string = '长按倍速';
const RATE: string = '默认倍速';
const MODE: string = '视频播放模式';
const SERIES: string = '剧集播放模式';
const ABOUT: string = '关于 Lili';
const APPEARANCE: string = '外观与个性化';
const PLAYBACK: string = '播放设置';
const COMMENTS: string = '弹幕与字幕';
const PRIVACY: string = '历史记录与隐私';
export const SETTINGS: string = '设置';

@Component
export struct SettingsPage {
  @Prop section: string = '';
  openSection: (title: string) => void = () => {};
  @Prop clearance: number = 0;
  @Prop systemTop: number = 0;
  @Prop topInset: number = 0;
  @Consume ui: HuiTheme;
  @Consume blue: boolean;
  @Consume wallpaper: Wallpaper;
  @Consume wallpaperVisible: boolean;
  @State savingMaterial: boolean = false;

  private wallpaperPanelChanged(): void {
    if (this.section === APPEARANCE && this.panel !== '壁纸预览') { this.wallpaper.cancel(); }
  }

  private async chooseWallpaper(): Promise<void> {
    if (this.wallpaper.busy) { return; }
    const ui = this.getUIContext();
    try {
      await this.wallpaper.choose();
      if (this.wallpaper.preview) { this.panel = '壁纸预览'; }
    } catch (_) { Toast.showIn(ui, '图片读取失败，请重新选择'); }
  }

  private async applyWallpaper(reset: boolean): Promise<void> {
    const ui = this.getUIContext();
    const context = ui.getHostContext();
    if (!context || this.wallpaper.busy) { return; }
    try {
      await this.wallpaper.apply(context.filesDir, this.recent, reset);
      if (this.panel === '壁纸预览') { this.panel = ''; }
    } catch (_) { Toast.showIn(ui, '壁纸更改失败，请重试'); }
  }

  private draggingTransparency: boolean = false;

  private async adjustTransparency(preview: boolean, value: number, mode: SliderChangeMode): Promise<void> {
    if (this.wallpaper.busy) { return; }
    if (preview) {
      this.wallpaper.previewTransparency = value;
      return;
    }
    if (mode === SliderChangeMode.Begin) {
      this.draggingTransparency = true;
      return;
    }
    this.wallpaper.setTransparency(value);
    // Keyboard and accessibility changes may arrive without a drag sequence.
    if (mode === SliderChangeMode.Moving && this.draggingTransparency) { return; }
    this.draggingTransparency = false;
    const ui = this.getUIContext();
    try { await this.wallpaper.saveTransparency(this.recent); }
    catch (_) { Toast.showIn(ui, '壁纸透明度未保存，请重试'); }
  }

  @Builder
  transparencySlider(preview: boolean) {
    Row() {
      Text('壁纸透明度').fontSize($r('app.float.hui_font_size_section')).fontColor($r('app.color.ink'))
        .constraintSize({ maxWidth: '40%' })
      HuiSlider({ theme: this.ui, min: 0, max: 100, step: 1,
        value: preview ? this.wallpaper.previewTransparency : this.wallpaper.transparency,
        config: { selectedColor: this.ui.accent, immersive: this.ui.immersive, enabled: !this.wallpaper.busy },
        onChange: (value: number, mode: SliderChangeMode) => this.adjustTransparency(preview, value, mode)
      }).layoutWeight(1).accessibilityText('壁纸透明度')
      Text((preview ? this.wallpaper.previewTransparency : this.wallpaper.transparency) + '%')
        .fontSize($r('app.float.hui_font_size_caption')).fontColor(this.ui.accent).textAlign(TextAlign.End)
        .constraintSize({ minWidth: $r('app.float.hui_tap_target_size') })
    }.width('100%').constraintSize({ minHeight: $r('app.float.hui_tap_target_size') })
      .padding({ left: preview ? 0 : $r('app.float.hui_space_m'), right: preview ? 0 : $r('app.float.hui_space_m') })
  }

  @Builder
  wallpaperPreview() {
    Column({ space: $r('app.float.hui_space_m') }) {
      HuiSheetHeader({ theme: this.ui, title: '壁纸预览', showClose: false })
      Stack() {
        WallpaperBackground({ uri: this.wallpaper.preview, transparency: this.wallpaper.previewTransparency })
      }.width('100%').layoutWeight(1).backgroundColor($r('app.color.start'))
        .borderRadius($r('app.float.hui_radius_media')).clip(true)
      this.transparencySlider(true)
      Row() {
        HuiIconButton({ theme: this.ui, label: '取消', symbol: $r('sys.symbol.xmark'),
          iconColor: $r('app.color.secondary'), glass: this.ui.immersive, disabled: this.wallpaper.busy,
          onTap: () => { this.panel = ''; } })
        HuiIconButton({ theme: this.ui, label: '应用壁纸', symbol: $r('sys.symbol.checkmark'),
          iconColor: this.ui.accent, glass: this.ui.immersive, disabled: this.wallpaper.busy,
          onTap: () => this.applyWallpaper(false) })
      }.width('100%').justifyContent(FlexAlign.SpaceAround)
    }.width('100%').height('100%').padding($r('app.float.hui_space_l'))
  }

  private async changeMaterial(enabled: boolean, level: string): Promise<void> {
    const previousEnabled = this.ui.materialEnabled;
    const previousLevel = this.ui.materialLevel ?? 'adaptive';
    const toggle = enabled !== previousEnabled;
    if (this.savingMaterial || (!toggle && (!enabled || level === previousLevel))) { return; }
    this.savingMaterial = true;
    const context = this.getUIContext();
    this.ui = appearance(this.blue, level, enabled);
    try {
      if (toggle) { await this.recent.saveMaterialEnabled(enabled); }
      else { await this.recent.saveMaterialLevel(level); }
    } catch (_) {
      this.ui = appearance(this.blue, previousLevel, previousEnabled);
      Toast.showIn(context, (toggle ? IMMERSIVE : MATERIAL) + '未保存，请重试');
    } finally {
      this.savingMaterial = false;
    }
  }

  private chooseTheme(blue: boolean): void {
    this.blue = blue;
    this.ui = appearance(blue, this.ui.materialLevel ?? 'adaptive', this.ui.materialEnabled);
    const context = this.getUIContext();
    this.recent.saveTheme(blue).catch(() => {
      if (this.blue === blue) { Toast.showIn(context, '主题未保存，请重试'); }
    });
  }

  @Prop uid: string;
  @Link @Watch('wallpaperPanelChanged') panel: string;
  recent: Recent = new Recent();
  @Consume autoTop: boolean;
  @Consume autoBottom: boolean;
  scroll: (delta: number, offset: number) => void = () => {};
  list: Scroller = new Scroller();

  private setAutoHide(top: boolean, value: boolean): void {
    if (top) { this.autoTop = value; } else { this.autoBottom = value; }
    const ui = this.getUIContext();
    this.recent.saveAutoHide(top, value).catch(() => Toast.showIn(ui, '导航栏设置未保存，请重试'));
  }
  clearSearch: () => void = () => {};
  @State flags: Record<string, boolean> = {};
  @State backend: number = 0;
  @State codec: number = 0;
  @State quality: number = 0;
  @State mobileQuality: number = 0;
  @State holdRate: number = 2;
  @State rate: number = 1;
  @State mode: number = 0;
  @State series: number = 1;
  @State dmPage: DanmakuPage = new DanmakuPage();
  @State dm: DanmakuStyle = new DanmakuStyle();
  @State look: CaptionStyle = new CaptionStyle();
  @State composer: Composer = new Composer();
  @State captions: Captions = new Captions();
  @State ratio: number = 0;
  @State version: string = '';
  @State watchCount: number = 0;
  @State termsCount: number = 0;
  private styleOwner: string = '';
  private timer: number = -1;

  @State colorMode: string = 'system';
  private savingMode: boolean = false;

  private async changeMode(mode: string): Promise<void> {
    const ui = this.getUIContext();
    const host = ui.getHostContext();
    if (!host || this.savingMode || mode === this.colorMode) { return; }
    this.savingMode = true;
    try {
      await HuiAppearance.select(host, appearanceStore(host), mode);
      this.colorMode = mode;
    } catch (_) {
      try {
        ui.getPromptAction().showToast({ message: '外观模式未保存，请重试' });
      } catch (error) {
        console.warn('SettingsPage.changeMode failed');
      }
    } finally { this.savingMode = false; }
  }

  aboutToAppear(): void {
    if (this.section === PLAYBACK) {
      this.holdRate = this.recent.option(this.uid, 'holdRate', HOLD_RATES, 2);
      this.backend = this.recent.option(this.uid, 'playerBackend', [0, 1], 0);
      this.codec = this.recent.option(this.uid, 'codec', [0, 1, 2, 3], 0);
      this.mode = this.recent.playbackMode(this.uid, false);
      this.series = this.recent.playbackMode(this.uid, true);
    } else if (this.section === COMMENTS) {
      this.dm = styleFrom(this.recent.danmaku(this.uid));
      this.look = readStyle(this.recent.captionStyle(this.uid));
    } else if (this.section === PRIVACY) {
      this.watchCount = this.recent.read(this.uid).length;
      this.termsCount = this.recent.terms(this.uid).length;
    }
    if (this.section) { return; }
    const host = this.getUIContext().getHostContext();
    if (host) { this.colorMode = HuiAppearance.read(appearanceStore(host)); }
    this.quality = this.recent.option(this.uid, 'quality', QUALITIES, 0);
    this.mobileQuality = this.recent.option(this.uid, 'mobileQuality', QUALITIES, this.quality);
    this.rate = this.recent.option(this.uid, 'rate', RATES, 1);
    try {
      const app = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
      this.version = app.versionName + ' (' + app.versionCode + ')';
    } catch (_) { this.version = '版本信息不可用'; }
  }

  private saveStyles(): void {
    clearTimeout(this.timer);
    this.timer = -1;
    this.recent.saveDanmaku(this.styleOwner, JSON.stringify(this.dm));
    this.recent.saveCaptionStyle(this.styleOwner, JSON.stringify(this.look));
  }

  private changed(): void {
    clearTimeout(this.timer);
    this.styleOwner = this.uid;
    this.timer = setTimeout(() => this.saveStyles(), 200);
  }

  aboutToDisappear(): void {
    if (this.section === APPEARANCE) {
      this.draggingTransparency = false;
      this.wallpaper.cancelAdjustment();
      this.wallpaper.cancel();
    }
    if (this.timer !== -1) { this.saveStyles(); }
  }

  private clear(watch: boolean): void {
    const uid = this.uid;
    huiConfirmDialog(this.getUIContext(), this.ui, watch ? '清空本机观看历史？' : '清空搜索历史？',
      '仅清除' + (uid ? '当前账号' : '游客') + (watch ? '的本机播放进度（含最近列表外的全部分集进度），保留云端历史。' : '的本机搜索记录。') + '此操作无法撤销。',
      '取消', '清空', async () => {
        if (uid !== this.uid) { return; }
        try {
          if (watch) { await this.recent.removeHistory(uid); this.watchCount = 0; }
          else { this.clearSearch(); this.termsCount = 0; }
        } catch (_) { Toast.showIn(this.getUIContext(), '清除失败，请重试'); }
      });
  }

  private labels(kind: string): string[] {
    if (kind === MATERIAL) { return ['自适应', '精致', '柔和', '流畅']; }
    if (kind === '外观模式') { return HuiAppearance.labels; }
    if (kind === '主题色') { return ['品牌粉', '鸿蒙蓝']; }
    if (kind === PLAYER) { return ['AVPlayer', 'libmpv']; }
    if (kind === QUALITY || kind === MOBILE) { return QUALITIES.map((q: number) => qualityLabel(q)); }
    if (kind === CODEC) { return CODECS; }
    if (kind === HOLD_RATE) { return HOLD_RATES.map((rate: number) => String(rate) + '×'); }
    if (kind === RATE) { return RATE_LABELS; }
    return MODES;
  }

  private current(kind: string): number {
    if (kind === MATERIAL) { return HuiMaterialCapability.levels.indexOf(this.ui.materialLevel ?? 'adaptive'); }
    if (kind === '外观模式') { return HuiAppearance.modes.indexOf(this.colorMode); }
    if (kind === '主题色') { return this.blue ? 1 : 0; }
    if (kind === PLAYER) { return this.backend; }
    if (kind === QUALITY || kind === MOBILE) { return QUALITIES.indexOf(kind === QUALITY ? this.quality : this.mobileQuality); }
    if (kind === CODEC) { return this.codec; }
    if (kind === HOLD_RATE) { return HOLD_RATES.indexOf(this.holdRate); }
    if (kind === RATE) { return RATES.indexOf(this.rate); }
    return kind === SERIES ? this.series : this.mode;
  }

  private select(kind: string, index: number): void {
    if (kind === MATERIAL) { this.changeMaterial(this.ui.materialEnabled, HuiMaterialCapability.levels[index]); return; }
    if (kind === '外观模式') { this.changeMode(HuiAppearance.modes[index]); return; }
    if (kind === '主题色') { this.chooseTheme(index === 1); return; }
    if (kind === PLAYER) {
      this.backend = index;
      this.recent.saveOption(this.uid, 'playerBackend', index);
    } else if (kind === MOBILE) {
      this.mobileQuality = QUALITIES[index];
      this.recent.saveOption(this.uid, 'mobileQuality', this.mobileQuality);
    } else if (kind === QUALITY) {
      this.recent.saveOption(this.uid, 'mobileQuality', this.mobileQuality);
      this.quality = QUALITIES[index];
      this.recent.saveOption(this.uid, 'quality', this.quality);
    } else if (kind === CODEC) {
      this.codec = index;
      this.recent.saveOption(this.uid, 'codec', index);
    } else if (kind === HOLD_RATE) {
      this.holdRate = HOLD_RATES[index];
      this.recent.saveOption(this.uid, 'holdRate', this.holdRate);
    } else if (kind === RATE) {
      this.rate = RATES[index];
      this.recent.saveOption(this.uid, 'rate', this.rate);
    } else {
      const series = kind === SERIES;
      if (series) { this.series = index; } else { this.mode = index; }
      this.recent.saveMode(this.uid, series, index);
    }
  }

  @Builder
  options(kind: string) {
    HuiMenu(choiceMenu(this.labels(kind), this.current(kind),
      (index: number) => this.select(kind, index)).inWindow(this.getUIContext()), this.ui)
  }

  private preferenceIcon(kind: string): Resource {
    switch (kind) {
      case '外观模式': return $r('sys.symbol.dark_mode');
      case '主题色': return $r('sys.symbol.paintpalette');
      case QUALITY: return $r('sys.symbol.wifi');
      case MOBILE: return $r('sys.symbol.signal');
      case HOLD_RATE:
      case RATE: return $r('sys.symbol.video_speed');
      case PLAYER: return $r('sys.symbol.play_circle');
      case CODEC: return $r('sys.symbol.video_doc');
      case MODE: return $r('sys.symbol.repeat_play');
      case SERIES: return $r('sys.symbol.list_badge_play');
      default: return $r('sys.symbol.slider_horizontal_2');
    }
  }

  @Builder
  preference(kind: string) {
    Row() {
      HuiSettingRow({ title: kind, icon: this.preferenceIcon(kind), accent: this.ui.accent }) {
        MenuLabel({ label: this.labels(kind)[this.current(kind)] }).constraintSize({ maxWidth: PREFERENCE_VALUE_MAX })
      }
    }.width('100%').accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
      .enabled(kind !== MATERIAL || (this.ui.materialEnabled && !this.savingMaterial))
      .opacity(kind === MATERIAL && !this.ui.materialEnabled ? 0.4 : 1)
      .bindMenu(this.options(kind), huiMenuOptions(this.ui, { placement: Placement.BottomRight }))
  }

  @Builder
  category(title: string, icon: Resource) {
    this.line(title, icon, () => '', () => this.openSection(title))
  }

  @Builder
  line(label: string, icon: Resource, value: () => string, run: () => void, action: boolean = false) {
    HuiSettingRow({ title: label, icon: icon, accent: this.ui.accent, clickable: true, onAction: run }) {
      if (value()) {
        Text(value()).constraintSize({ maxWidth: PREFERENCE_VALUE_MAX }).textAlign(TextAlign.End)
          .fontSize($r('app.float.hui_font_size_section')).fontColor($r('app.color.secondary'))
      }
      if (!action) {
        SymbolGlyph($r('sys.symbol.chevron_right')).fontSize($r('app.float.hui_icon_14'))
          .fontColor([$r('app.color.secondary')]).margin({ left: $r('app.float.hui_space_s') })
      }
    }
  }

  @Builder
  toggleRow(label: string, icon: Resource, checked: () => boolean, change: (value: boolean) => void,
    enabled: () => boolean = () => true) {
    Row() {
      HuiSettingRow({ title: label, icon: icon, accent: this.ui.accent }) {
        SwitchControl({ label: label, checked: checked(), change: change })
      }
    }.width('100%').enabled(enabled()).onClick(() => change(!checked()))
  }

  @Builder
  flag(label: string, key: string, initial: boolean, icon: Resource) {
    this.toggleRow(label, icon, () => this.flags[key] ?? this.recent.setting(this.uid, key, initial),
      (value: boolean) => {
        this.flags[key] = value;
        this.recent.setSetting(this.uid, key, value);
      })
  }

  @Builder
  note(text: string) {
    Text(text).fontSize($r('app.float.hui_font_size_caption')).lineHeight($r('app.float.hui_line_height_dense')).fontColor($r('app.color.secondary')).width('100%').padding({ left: $r('app.float.hui_space_m'), right: $r('app.float.hui_space_m'), bottom: $r('app.float.hui_space_m') })
  }

  @Builder
  about() {
    Column() {
      HuiSheetHeader({ theme: this.ui, title: this.panel, close: () => { this.panel = ''; } })
      Scroll() {
        Column() {
          Text('Lili').fontSize($r('app.float.hui_font_size_large')).fontWeight(FontWeight.Bold).fontColor(this.ui.accent).margin({ top: $r('app.float.hui_space_l') })
          Text(this.version).fontColor($r('app.color.secondary')).fontSize($r('app.float.hui_font_size_section')).margin({ top: $r('app.float.hui_space_compact'), bottom: $r('app.float.hui_space_xxl') })
          this.note('非官方视频客户端。内容与播放权限由平台提供。')
          this.note('项目地址  github.com/Monkey0803/lili')
          this.note('部分 Rust 代码参考 GiliGili · MIT License\nCopyright © 2026 wenmou\n许可全文见项目 rust/GiliGili-LICENSE。')
        }.width('100%')
      }.scrollBar(BarState.Off).layoutWeight(1).align(Alignment.Top)
        .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
    }.width('100%').height('100%').padding({ left: $r('app.float.hui_space_xl'), right: $r('app.float.hui_space_xl'), bottom: $r('app.float.hui_space_l') })
  }

  private ownsPanel(): boolean {
    if (this.section === APPEARANCE) { return this.panel === '壁纸预览'; }
    if (this.section === PLAYBACK) { return this.panel === '空降助手'; }
    if (this.section === COMMENTS) { return this.panel === '弹幕设置' || this.panel === '字幕样式'; }
    return !this.section && this.panel === ABOUT;
  }

  @Builder
  sectionHeading(title: string) {
    if (this.wallpaperVisible) {
      Text(title).fontSize($r('app.float.hui_font_size_section')).fontWeight(FontWeight.Medium)
        .lineHeight($r('app.float.hui_line_height_section')).fontColor($r('app.color.ink'))
        .textShadow([{ radius: 2, color: $r('app.color.start') }, { radius: 5, color: $r('app.color.start') }])
        .width('100%').margin({ top: $r('app.float.hui_settings_section_top'),
          bottom: $r('app.float.hui_space_s'), left: $r('app.float.hui_space_xs') })
    } else {
      HuiSection({ title: title, compact: true })
    }
  }

  @Builder
  home() {
    this.sectionHeading('常用设置')
    HuiCard({ theme: this.ui, surface: wallpaperSurface(this.wallpaperVisible) }) {
      this.preference('外观模式')
      this.preference(QUALITY)
      this.preference(MOBILE)
      this.preference(RATE)
      this.flag('默认显示弹幕', 'showDm', true, $r('sys.symbol.barrage_on'))
    }
    this.sectionHeading('更多设置')
    HuiCard({ theme: this.ui, surface: wallpaperSurface(this.wallpaperVisible) }) {
      this.category(APPEARANCE, $r('sys.symbol.paintpalette'))
      this.category(PLAYBACK, $r('sys.symbol.play_circle'))
      this.category(COMMENTS, $r('sys.symbol.barrage_setting'))
      this.category(PRIVACY, $r('sys.symbol.lock_shield'))
    }
    HuiCard({ theme: this.ui, surface: wallpaperSurface(this.wallpaperVisible) }) {
      this.line(ABOUT, $r('sys.symbol.info_circle'), () => '', () => { this.panel = ABOUT; })
    }
  }

  @Builder
  appearanceSettings() {
    this.sectionHeading('主题')
    HuiCard({ theme: this.ui, surface: wallpaperSurface(this.wallpaperVisible) }) {
      this.preference('主题色')
      this.line('本地壁纸', $r('sys.symbol.picture'),
        () => this.wallpaper.busy ? '处理中…' : this.wallpaper.uri ? '更换图片' : '选择图片', () => this.chooseWallpaper())
      if (this.wallpaper.uri) {
        this.transparencySlider(false)
        this.line('恢复默认壁纸', $r('sys.symbol.arrow_counterclockwise'), () => '', () => this.applyWallpaper(true), true)
      }
    }
    this.sectionHeading('光感效果')
    HuiCard({ theme: this.ui, surface: wallpaperSurface(this.wallpaperVisible) }) {
      this.toggleRow(IMMERSIVE, $r('sys.symbol.sun_max'), () => this.ui.materialEnabled,
        (value: boolean) => this.changeMaterial(value, this.ui.materialLevel ?? 'adaptive'), () => !this.savingMaterial)
      this.preference(MATERIAL)
    }
    this.sectionHeading('导航栏')
    HuiCard({ theme: this.ui, surface: wallpaperSurface(this.wallpaperVisible) }) {
      this.toggleRow('上滑时隐藏顶部导航栏', $r('sys.symbol.arrow_up'), () => this.autoTop,
        (value: boolean) => this.setAutoHide(true, value))
      this.toggleRow('上滑时隐藏底部标签栏', $r('sys.symbol.arrow_down'), () => this.autoBottom,
        (value: boolean) => this.setAutoHide(false, value))
    }
  }

  @Builder
  playbackSettings() {
    this.sectionHeading('播放器与解码')
    HuiCard({ theme: this.ui, surface: wallpaperSurface(this.wallpaperVisible) }) {
      this.preference(PLAYER)
      this.preference(CODEC)
    }
    this.note('所选画质不可用或编码不受支持时自动切换。')
    this.sectionHeading('播放方式')
    HuiCard({ theme: this.ui, surface: wallpaperSurface(this.wallpaperVisible) }) {
      if (PHONE_ROTATION) {
        RotationSetting({ recent: this.recent, uid: this.uid, icon: $r('sys.symbol.screen_rotation') })
      }
      this.preference(HOLD_RATE)
      this.preference(MODE)
      this.preference(SERIES)
    }
    this.sectionHeading('播放行为')
    HuiCard({ theme: this.ui, surface: wallpaperSurface(this.wallpaperVisible) }) {
      this.flag('打开视频时自动播放', 'startPlay', true, $r('sys.symbol.play_fill'))
      this.flag('断点续播', 'resume', true, $r('sys.symbol.arrow_counterclockwise_clock'))
      this.line('空降助手', $r('sys.symbol.forward_end_fill'), () => '片段过滤', () => { this.panel = '空降助手'; })
      this.flag('自动跳过片头片尾', 'skip', false, $r('sys.symbol.skip_silence'))
    }
    this.note('自动跳过在下次播放生效，仅支持已标记的片头片尾。')
  }

  @Builder
  commentSettings() {
    this.sectionHeading('弹幕')
    HuiCard({ theme: this.ui, surface: wallpaperSurface(this.wallpaperVisible) }) {
      this.line('弹幕设置', $r('sys.symbol.barrage_setting'), () => '样式与屏蔽', () => { this.panel = '弹幕设置'; })
    }
    this.sectionHeading('字幕')
    HuiCard({ theme: this.ui, surface: wallpaperSurface(this.wallpaperVisible) }) {
      this.flag('自动开启在线字幕', 'showSub', false, $r('sys.symbol.text_and_t'))
      this.line('字幕样式', $r('sys.symbol.textformat'), () => '预览与调整', () => { this.panel = '字幕样式'; })
    }
  }

  @Builder
  privacySettings() {
    this.sectionHeading('隐私偏好')
    HuiCard({ theme: this.ui, surface: wallpaperSurface(this.wallpaperVisible) }) {
      this.flag('保存本机观看历史', 'watchLog', true, $r('sys.symbol.clock'))
      this.flag('保存搜索历史', 'searchLog', true, $r('sys.symbol.magnifyingglass'))
      this.flag('联网搜索建议', 'suggest', true, $r('sys.symbol.lightbulb_1'))
    }
    this.note('关闭记录不会删除已有历史，也不影响平台记录。关闭联网建议后，仅在搜索时发送关键词。')
    this.sectionHeading('数据管理')
    HuiCard({ theme: this.ui, surface: wallpaperSurface(this.wallpaperVisible) }) {
      this.line('清空本机观看历史', $r('sys.symbol.trash'), () => '最近 ' + this.watchCount + ' 条', () => this.clear(true), true)
      this.line('清空搜索历史', $r('sys.symbol.trash'), () => this.termsCount + ' 条', () => this.clear(false), true)
    }
  }

  build() {
    Stack() {
      Column() {
        Scroll(this.list) {
          Column({ space: $r('app.float.hui_space_dense') }) {
            if (this.section === APPEARANCE) {
              this.appearanceSettings()
            } else if (this.section === PLAYBACK) {
              this.playbackSettings()
            } else if (this.section === COMMENTS) {
              this.commentSettings()
            } else if (this.section === PRIVACY) {
              this.privacySettings()
            } else {
              this.home()
            }
          }.padding({ top: this.topInset, bottom: this.clearance }).width('100%').constraintSize({ maxWidth: READING_WIDTH })
        }.layoutWeight(1).width('100%').align(Alignment.Top).scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
          .attributeModifier(new HuiScrollBinding(this.list, this.scroll))
      }.padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') }).width('100%').height('100%')
      HuiSheet({ theme: this.ui, inset: this.systemTop, keyboardMode: SheetKeyboardAvoidMode.TRANSLATE_AND_RESIZE,
        visible: this.ownsPanel(), locked: this.panel === '壁纸预览' && this.wallpaper.busy, showClose: false,
        initialSize: this.panel === ABOUT ? 340 : 510, onDismiss: () => { this.panel = ''; } }) {
        if (this.panel === '壁纸预览') {
          this.wallpaperPreview()
        } else if (this.panel === '空降助手') {
          SegmentSheet({ panel: this.$panel, uid: this.uid, recent: this.recent })
        } else if (this.panel === '弹幕设置') {
          DanmakuSheet({ page: this.dmPage, cid: 0, model: this.dm, composer: this.composer, panel: this.$panel,
            uid: this.uid, apply: () => this.changed(), reset: () => {
              this.dm = resetDisplay(this.dm);
              this.changed();
            }
          })
        } else if (this.panel === '字幕样式') {
          CaptionSheet({ look: this.look, captions: this.captions, defaultsOnly: true,
            panel: this.$panel, ratio: $ratio, apply: () => this.changed() })
        } else if (this.panel === ABOUT) {
          this.about()
        }
      }
    }.width('100%').height('100%')
  }
}
