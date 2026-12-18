import { bundleManager } from '@kit.AbilityKit';
import { Recent } from './Recent';
import { CODECS, QUALITIES, qualityLabel } from '../data/Bili';
import { RATES } from '../player/Playback';
import { MODES } from '../player/PlayPlan';
import { Composer, DanmakuStyle, styleFrom, resetDisplay } from '../player/Danmaku';
import { DanmakuSheet } from '../player/DanmakuSheet';
import { Captions, CaptionStyle, readStyle } from '../player/Captions';
import { CaptionSheet } from '../player/CaptionSheet';

const PINK: string = '#DF3162';
const INK: string = '#191D2A';
const GRAY: string = '#687188';
const QUALITY: string = '默认画质';
const CODEC: string = '优先编码';
const RATE: string = '默认倍速';
const MODE: string = '视频播放模式';
const SERIES: string = '剧集播放模式';
const ABOUT: string = '关于应用';
export const SETTINGS: string = '设置';

@Component
export struct SettingsPage {
  @Prop uid: string;
  @Link panel: string;
  recent: Recent = new Recent();
  back: () => void = () => {};
  clearSearch: () => void = () => {};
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
        } catch (_) { this.getUIContext().getPromptAction().showToast({ message: '清除失败，请重试' }); }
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
    Text(label).fontColor(GRAY).fontSize(14).fontWeight(FontWeight.Medium)
      .padding({ left: 6, top: 10 }).width('100%')
  }

  @Builder
  line(label: string, value: () => string, run: () => void) {
    Row() {
      Text(label).fontSize(16).fontColor(INK).layoutWeight(1)
      Text(value()).fontSize(14).fontColor(GRAY)
      Text('›').fontSize(20).fontColor('#98A1B2').margin({ left: 10 })
    }.height(54).width('100%').onClick(run)
  }

  @Builder
  flag(label: string, key: string, initial: boolean) {
    Row() {
      Text(label).fontSize(16).fontColor(INK).layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: this.recent.setting(this.uid, key, initial) })
        .selectedColor(PINK).onChange((value: boolean) => this.recent.setSetting(this.uid, key, value))
    }.height(54).width('100%')
  }

  @Builder
  note(text: string) {
    Text(text).fontSize(13).lineHeight(19).fontColor(GRAY).width('100%').padding({ bottom: 12 })
  }

  @Builder
  options() {
    Stack({ alignContent: Alignment.Bottom }) {
      Row().width('100%').height('100%').backgroundColor('#55000000').onClick(() => { this.panel = ''; })
      Column() {
        Row() {
          Text(this.panel).fontWeight(FontWeight.Bold).fontSize(18).fontColor(INK)
          Blank()
          Text('完成').fontSize(15).fontColor(PINK).height(46).onClick(() => { this.panel = ''; })
        }.width('100%')
        Scroll() {
          Column() {
            if (this.panel === ABOUT) {
              Text('Lili').fontSize(34).fontWeight(FontWeight.Bold).fontColor(PINK).margin({ top: 18 })
              Text(this.version).fontColor(GRAY).fontSize(14).margin({ top: 6, bottom: 22 })
              this.note('面向 HarmonyOS 的非官方视频客户端，使用 ArkTS、ArkUI 和 Rust 构建。内容与播放权限由平台提供。')
              this.note('项目地址  github.com/Monkey0803/lili')
              this.note('部分 Rust 代码参考 GiliGili · MIT License\nCopyright © 2026 wenmou\n许可全文见项目 rust/GiliGili-LICENSE。')
            } else {
              ForEach(this.labels(), (label: string, i: number) => {
                Row() {
                  Text(label).fontSize(16).fontColor(this.current() === i ? PINK : INK)
                  Blank()
                  if (this.current() === i) { Text('✓').fontSize(17).fontColor(PINK) }
                }.width('100%').height(46).onClick(() => this.select(i))
              })
              if (this.panel === CODEC) { this.note('自动优先兼容性。若设备或片源不支持指定编码，将尝试其他可用编码。') }
              if (this.panel === QUALITY) { this.note('优先使用所选画质。片源或权限受限时，自动切换到可用画质。') }
            }
          }.width('100%')
        }.constraintSize({ maxHeight: '75%' })
      }.width('100%').padding({ left: 22, right: 22, top: 8, bottom: 16 })
        .backgroundColor(Color.White).borderRadius(20)
    }.height('100%').width('100%')
  }

  build() {
    Stack() {
      Column() {
        Row() {
          Text('‹  返回').fontSize(16).fontColor(PINK).height(44).width(68).onClick(this.back)
          Text('设置').fontSize(18).fontWeight(FontWeight.Bold).fontColor(INK)
            .layoutWeight(1).textAlign(TextAlign.Center)
          Blank().width(68)
        }.width('100%')
        Scroll() {
          Column({ space: 10 }) {
            this.heading(this.uid ? '播放偏好 · UID ' + this.uid : '播放偏好 · 游客')
            Column() {
              this.line(QUALITY, () => qualityLabel(this.quality), () => { this.panel = QUALITY; })
              this.line(CODEC, () => CODECS[this.codec], () => { this.panel = CODEC; })
              this.line(RATE, () => this.rate + '×', () => { this.panel = RATE; })
              this.line(MODE, () => MODES[this.mode], () => { this.panel = MODE; })
              this.line(SERIES, () => MODES[this.series], () => { this.panel = SERIES; })
              Divider().color('#EFF1F6')
              this.flag('打开视频时自动播放', 'startPlay', true)
              this.flag('断点续播', 'resume', true)
              this.flag('自动跳过片头片尾', 'skip', false)
              this.note('播放偏好从下次打开视频生效。跳过片头片尾仅适用于有时间标记的剧集。')
            }.width('100%').padding({ left: 16, right: 16 }).backgroundColor(Color.White).borderRadius(16)
            this.heading('弹幕与字幕')
            Column() {
              this.flag('默认显示弹幕', 'showDm', true)
              this.line('弹幕设置', () => '样式与屏蔽', () => { this.panel = '弹幕设置'; })
              this.flag('自动开启在线字幕', 'showSub', false)
              this.line('字幕样式', () => '预览与调整', () => { this.panel = '字幕样式'; })
            }.width('100%').padding({ left: 16, right: 16 }).backgroundColor(Color.White).borderRadius(16)
            this.heading('历史记录与隐私')
            Column() {
              this.flag('保存本机观看历史', 'watchLog', true)
              this.flag('保存搜索历史', 'searchLog', true)
              this.flag('联网搜索建议', 'suggest', true)
              this.note('关闭记录后，已有记录仍会保留。关闭联网建议后，输入内容仅在提交搜索时发送。以上开关不影响平台自身的记录。')
              Divider().color('#EFF1F6')
              this.line('清空本机观看历史', () => this.watchCount + ' 条', () => this.clear(true))
              this.line('清空搜索历史', () => this.termsCount + ' 条', () => this.clear(false))
            }.width('100%').padding({ left: 16, right: 16 }).backgroundColor(Color.White).borderRadius(16)
            Column() {
              this.line(ABOUT, () => 'Lili', () => { this.panel = ABOUT; })
            }.width('100%').padding({ left: 16, right: 16 }).backgroundColor(Color.White).borderRadius(16)
          }.padding({ bottom: 24 }).width('100%')
        }.layoutWeight(1).width('100%').scrollBar(BarState.Off)
      }.padding({ left: 16, right: 16 }).width('100%').height('100%').backgroundColor('#F6F7FB')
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
