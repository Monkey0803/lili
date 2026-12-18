import { HuiTheme, HuiChoice, HuiChoiceChip, HuiSettingRow, HuiSurface, HuiMaterial } from '@yostar/harmony-ui';
import { SwitchControl, panelMotion, IconAction, appearance } from '../ui/Appearance';
import { Toast } from '@monkey0803/toast-kit';
import { bundleManager } from '@kit.AbilityKit';
import { Recent } from './Recent';
import { CODECS, QUALITIES, qualityLabel } from '../data/Bili';
import { RATES } from '../player/Playback';
import { MODES } from '../player/PlayPlan';
import { Composer, DanmakuStyle, styleFrom, resetDisplay } from '../player/Danmaku';
import { DanmakuSheet } from '../player/DanmakuSheet';
import { Captions, CaptionStyle, readStyle } from '../player/Captions';
import { CaptionSheet } from '../player/CaptionSheet';

const QUALITY: string = '默认画质';
const CODEC: string = '优先编码';
const RATE: string = '默认倍速';
const MODE: string = '视频播放模式';
const SERIES: string = '剧集播放模式';
const ABOUT: string = '关于应用';
export const SETTINGS: string = '设置';

@Component
export struct SettingsPage {
  @Consume ui: HuiTheme;
  @Consume blue: boolean;
  private themes: HuiChoice[] = [
    { id: 'rose', label: '品牌粉', disabled: false },
    { id: 'blue', label: '鸿蒙蓝', disabled: false }
  ];

  private chooseTheme(id: string): void {
    const blue = id === 'blue';
    this.panel = '';
    this.blue = blue;
    this.ui = appearance(blue, this.ui.immersive);
    const context = this.getUIContext();
    this.recent.saveTheme(blue).catch(() => {
      if (this.blue === blue) { Toast.showIn(context, '主题未保存，请重试'); }
    });
  }

  @Prop uid: string;
  @Link panel: string;
  recent: Recent = new Recent();
  back: () => void = () => {};
  clearSearch: () => void = () => {};
  @State flags: Record<string, boolean> = {};
  @State codec: number = 0;
  @State quality: number = 0;
  @State rate: number = 1;
  @State mode: number = 0;
  @State series: number = 1;
  @State dm: DanmakuStyle = new DanmakuStyle();
  @State look: CaptionStyle = new CaptionStyle();
  @State composer: Composer = new Composer();
  @State captions: Captions = new Captions();
  @State ratio: number = 0;
  @State version: string = '';
  @State watchCount: number = 0;
  @State termsCount: number = 0;
  private timer: number = -1;

  aboutToAppear(): void {
    this.codec = this.recent.option(this.uid, 'codec', [0, 1, 2, 3], 0);
    this.quality = this.recent.option(this.uid, 'quality', QUALITIES, 0);
    this.rate = this.recent.option(this.uid, 'rate', RATES, 1);
    this.mode = this.recent.playbackMode(this.uid, false);
    this.series = this.recent.playbackMode(this.uid, true);
    this.dm = styleFrom(this.recent.danmaku(this.uid));
    this.look = readStyle(this.recent.captionStyle(this.uid));
    this.watchCount = this.recent.read(this.uid).length;
    this.termsCount = this.recent.terms(this.uid).length;
    try {
      const app = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
      this.version = app.versionName + ' (' + app.versionCode + ')';
    } catch (_) { this.version = '版本信息不可用'; }
  }

  private saveStyles(): void {
    clearTimeout(this.timer);
    this.timer = -1;
    this.recent.saveDanmaku(this.uid, JSON.stringify(this.dm));
    this.recent.saveCaptionStyle(this.uid, JSON.stringify(this.look));
  }

  private changed(): void {
    clearTimeout(this.timer);
    this.timer = setTimeout(() => this.saveStyles(), 200);
  }

  aboutToDisappear(): void {
    if (this.timer !== -1) { this.saveStyles(); }
  }

  private clear(watch: boolean): void {
    const uid = this.uid;
    this.getUIContext().showAlertDialog({
      title: watch ? '清空本机观看历史？' : '清空搜索历史？',
      message: '仅清除' + (uid ? '当前账号' : '游客') + (watch ? '的本机播放进度，保留云端历史。' : '的本机搜索记录。') + '此操作无法撤销。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: { value: '清空', action: async () => {
        if (uid !== this.uid) { return; }
        try {
          if (watch) { await this.recent.removeHistory(uid); this.watchCount = 0; }
          else { this.clearSearch(); this.termsCount = 0; }
        } catch (_) { Toast.showIn(this.getUIContext(), '清除失败，请重试'); }
      } }
    });
  }

  private labels(): string[] {
    if (this.panel === QUALITY) { return QUALITIES.map((q: number) => qualityLabel(q)); }
    if (this.panel === CODEC) { return CODECS; }
    if (this.panel === RATE) { return RATES.map((r: number) => r + '×'); }
    return MODES;
  }

  private current(): number {
    if (this.panel === QUALITY) { return QUALITIES.indexOf(this.quality); }
    if (this.panel === CODEC) { return this.codec; }
    if (this.panel === RATE) { return RATES.indexOf(this.rate); }
    return this.panel === SERIES ? this.series : this.mode;
  }

  private select(index: number): void {
    if (this.panel === QUALITY) {
      this.quality = QUALITIES[index];
      this.recent.saveOption(this.uid, 'quality', this.quality);
    } else if (this.panel === CODEC) {
      this.codec = index;
      this.recent.saveOption(this.uid, 'codec', index);
    } else if (this.panel === RATE) {
      this.rate = RATES[index];
      this.recent.saveOption(this.uid, 'rate', this.rate);
    } else {
      const series = this.panel === SERIES;
      if (series) { this.series = index; } else { this.mode = index; }
      this.recent.saveMode(this.uid, series, index);
    }
    this.panel = '';
  }

  @Builder
  heading(label: string) {
    Text(label).fontColor($r('app.color.secondary')).fontSize(14).fontWeight(FontWeight.Medium)
      .padding({ left: 6, top: 10 }).width('100%')
  }

  @Builder
  line(label: string, value: () => string, run: () => void) {
    HuiSettingRow({ title: label, clickable: true, onAction: run }) {
      Text(value()).fontSize(14).fontColor($r('app.color.secondary'))
      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([$r('app.color.secondary')]).margin({ left: 8 })
    }
  }

  @Builder
  flag(label: string, key: string, initial: boolean) {
    HuiSettingRow({ title: label }) {
      SwitchControl({ label: label,
        checked: this.flags[key] ?? this.recent.setting(this.uid, key, initial),
        change: (value: boolean) => {
          this.flags[key] = value;
          this.recent.setSetting(this.uid, key, value);
        } })
    }
  }

  @Builder
  note(text: string) {
    Text(text).fontSize(13).lineHeight(19).fontColor($r('app.color.secondary')).width('100%').padding({ left: 14, right: 14, bottom: 12 })
  }

  @Builder
  options() {
    Stack({ alignContent: Alignment.Bottom }) {
      Row().width('100%').height('100%').backgroundColor('#55000000').onClick(() => { this.panel = ''; })
      Column() {
        Row() {
          Text(this.panel).fontWeight(FontWeight.Bold).fontSize(18).fontColor($r('app.color.ink'))
          Blank()
          IconAction({ label: '完成', symbol: $r('sys.symbol.checkmark'), run: () => { this.panel = ''; } })
        }.width('100%')
        Scroll() {
          Column() {
            if (this.panel === '主题色') {
              Row({ space: 12 }) {
                ForEach(this.themes, (item: HuiChoice) => {
                  HuiChoiceChip({ theme: this.ui, label: item.label, block: true,
                    selected: (item.id === 'blue') === this.blue,
                    onPick: () => this.chooseTheme(item.id) }).layoutWeight(1)
                }, (item: HuiChoice) => item.id)
              }.width('100%')
            } else if (this.panel === ABOUT) {
              Text('Lili').fontSize(34).fontWeight(FontWeight.Bold).fontColor(this.ui.accent).margin({ top: 18 })
              Text(this.version).fontColor($r('app.color.secondary')).fontSize(14).margin({ top: 6, bottom: 22 })
              this.note('非官方视频客户端。内容与播放权限由平台提供。')
              this.note('项目地址  github.com/Monkey0803/lili')
              this.note('部分 Rust 代码参考 GiliGili · MIT License\nCopyright © 2026 wenmou\n许可全文见项目 rust/GiliGili-LICENSE。')
            } else {
              ForEach(this.labels(), (label: string, i: number) => {
                Row() {
                  Text(label).fontSize(16).fontColor(this.current() === i ? this.ui.accent : $r('app.color.ink'))
                  Blank()
                  if (this.current() === i) { SymbolGlyph($r('sys.symbol.checkmark')).fontSize(17).fontColor([this.ui.accent]) }
                }.width('100%').height(46).onClick(() => this.select(i))
              })
              if (this.panel === CODEC) { this.note('不支持所选编码时自动切换。') }
              if (this.panel === QUALITY) { this.note('所选画质不可用时自动切换。') }
            }
          }.width('100%')
        }.constraintSize({ maxHeight: '75%' })
      }.width('100%').constraintSize({ maxWidth: 540 }).padding({ left: 22, right: 22, top: 8, bottom: 16 })
        .backgroundColor($r('app.color.surface')).borderRadius(20)
        .attributeModifier(new HuiSurface(HuiMaterial.glass(this.ui.immersive)))
        .transition(panelMotion(false))
    }.height('100%').width('100%')
  }

  build() {
    Stack() {
      Column() {
        Row() {
          IconAction({ label: '返回', symbol: $r('sys.symbol.chevron_left'), run: this.back })
          Text('设置').fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
            .layoutWeight(1).textAlign(TextAlign.Center)
          Blank().width(48)
        }.width('100%')
        Scroll() {
          Column({ space: 10 }) {
            this.heading('外观')
            Column() {
              this.line('主题色', () => this.blue ? '鸿蒙蓝' : '品牌粉', () => { this.panel = '主题色'; })
            }.width('100%').backgroundColor($r('app.color.surface')).borderRadius(16)
            this.heading(this.uid ? '播放偏好 · UID ' + this.uid : '播放偏好 · 游客')
            Column() {
              this.line(QUALITY, () => qualityLabel(this.quality), () => { this.panel = QUALITY; })
              this.line(CODEC, () => CODECS[this.codec], () => { this.panel = CODEC; })
              this.line(RATE, () => this.rate + '×', () => { this.panel = RATE; })
              this.line(MODE, () => MODES[this.mode], () => { this.panel = MODE; })
              this.line(SERIES, () => MODES[this.series], () => { this.panel = SERIES; })
              Divider().color($r('app.color.subtle'))
              this.flag('打开视频时自动播放', 'startPlay', true)
              this.flag('断点续播', 'resume', true)
              this.flag('自动跳过片头片尾', 'skip', false)
              this.note('下次播放生效。仅支持跳过已标记的片头片尾。')
            }.width('100%').backgroundColor($r('app.color.surface')).borderRadius(16)
            this.heading('弹幕与字幕')
            Column() {
              this.flag('默认显示弹幕', 'showDm', true)
              this.line('弹幕设置', () => '样式与屏蔽', () => { this.panel = '弹幕设置'; })
              this.flag('自动开启在线字幕', 'showSub', false)
              this.line('字幕样式', () => '预览与调整', () => { this.panel = '字幕样式'; })
            }.width('100%').backgroundColor($r('app.color.surface')).borderRadius(16)
            this.heading('历史记录与隐私')
            Column() {
              this.flag('保存本机观看历史', 'watchLog', true)
              this.flag('保存搜索历史', 'searchLog', true)
              this.flag('联网搜索建议', 'suggest', true)
              this.note('关闭记录不会删除已有历史，也不影响平台记录。关闭联网建议后，仅在搜索时发送关键词。')
              Divider().color($r('app.color.subtle'))
              this.line('清空本机观看历史', () => this.watchCount + ' 条', () => this.clear(true))
              this.line('清空搜索历史', () => this.termsCount + ' 条', () => this.clear(false))
            }.width('100%').backgroundColor($r('app.color.surface')).borderRadius(16)
            Column() {
              this.line(ABOUT, () => 'Lili', () => { this.panel = ABOUT; })
            }.width('100%').backgroundColor($r('app.color.surface')).borderRadius(16)
          }.padding({ bottom: 24 }).width('100%').constraintSize({ maxWidth: 720 })
        }.layoutWeight(1).width('100%').scrollBar(BarState.Off)
      }.padding({ left: 16, right: 16 }).width('100%').height('100%').backgroundColor($r('app.color.start'))
      if (this.panel === '弹幕设置') {
        DanmakuSheet({ model: this.dm, composer: this.composer, panel: $panel, fullscreen: false,
          uid: this.uid, apply: () => this.changed(), reset: () => {
            this.dm = resetDisplay(this.dm);
            this.changed();
          }
        })
      } else if (this.panel === '字幕样式') {
        CaptionSheet({ look: this.look, captions: this.captions, fullscreen: false, defaultsOnly: true,
          panel: $panel, ratio: $ratio, apply: () => this.changed() })
      } else if (this.panel) {
        this.options()
      }
    }.width('100%').height('100%')
  }
}
