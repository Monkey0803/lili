import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { MenuLabel, choiceMenu } from '../ui/Menu';
import { huiExtent, HuiMenu, HuiSettingRow, MenuSpec } from 'harmony_ui';
import { HuiButton, AppButtonVariant, HuiSheetHeader, HuiTheme, HuiSlider, HuiChoiceChip } from 'harmony_ui';
import { ColorChoice, IconAction, RetryAction } from '../ui/Appearance';
import { fileIo, picker } from '@kit.CoreFileKit';
import { Captions, CaptionStyle, parseLocal, RATIOS, TINTS, Track } from './Captions';

@Component
export struct CaptionSheet {
  @Consume ui: HuiTheme;
  @ObjectLink captions: Captions;
  @ObjectLink look: CaptionStyle;
  @Prop defaultsOnly: boolean = false;
  back: () => void = () => {};
  @Link panel: string;
  @Link ratio: number;
  @State warning: string = '';
  @State picking: boolean = false;
  apply: () => void = () => {};

  aboutToAppear(): void { this.captions.discover(); }

  private async pick(): Promise<void> {
    const host = this.getUIContext().getHostContext();
    if (!host || this.picking) { return; }
    this.picking = true;
    this.warning = '';
    const version = this.captions.generation;
    try {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 2;
      options.fileSuffixFilters = ['字幕|.srt,.vtt'];
      const paths = await new picker.DocumentViewPicker(host).select(options);
      for (const uri of paths) {
        if (this.captions.generation !== version) { return; }
        const name = decodeURIComponent(uri.substring(uri.lastIndexOf('/') + 1));
        if (this.captions.tracks.some((t: Track) => t.id === uri)) { this.warning = '该字幕已导入'; continue; }
        if (this.captions.tracks.filter((t: Track) => !!t.local).length >= 2) {
          this.warning = '请先移除一条本地字幕';
          return;
        }
        const file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
        try {
          const size = (await fileIo.stat(file.fd)).size;
          if (size <= 0 || size > 2097152) { this.warning = '请选择非空且不超过 2 MB 的字幕'; continue; }
          const text = await fileIo.readText(file.path, { encoding: 'utf-8' });
          if (this.captions.generation !== version) { return; }
          const track: Track = { id: uri, label: name, url: '', local: parseLocal(text) };
          this.captions.tracks = this.captions.tracks.concat([track]);
          if (!this.captions.primary.id) { await this.captions.select(track, false); }
          else if (!this.captions.secondary.id) { await this.captions.select(track, true); }
        } finally { await fileIo.close(file); }
      }
    } catch (e) {
      this.warning = '导入失败，请使用 UTF-8 编码的 SRT 或 VTT 字幕';
      console.warn('Lili captions import failed ' + (e as Error).name);
    } finally { this.picking = false; }
  }

  private remove(t: Track): void {
    if (this.captions.primary.id === t.id) { this.captions.select(undefined, false); }
    if (this.captions.secondary.id === t.id) { this.captions.select(undefined, true); }
    this.captions.tracks = this.captions.tracks.filter((item: Track) => item.id !== t.id);
    this.warning = '';
  }

  @Builder
  choice(title: string, selected: () => boolean, action: () => void) {
    HuiChoiceChip({ theme: this.ui, compact: true, label: title, selected: selected(), onPick: action })
      .margin({ right: $r('app.float.hui_space_compact'), bottom: $r('app.float.hui_space_compact') })
  }

  private trackLabel(id: string): string {
    return this.captions.tracks.find((track: Track) => track.id === id)?.label ?? '关闭';
  }

  private trackMenu(second: boolean): MenuSpec {
    const tracks = this.captions.availableTracks(second);
    const current = second ? this.captions.secondary.id : this.captions.primary.id;
    const labels = ['关闭', ...tracks.map((track: Track) => track.label)];
    const selected = tracks.findIndex((track: Track) => track.id === current) + 1;
    const generation = this.captions.generation;
    return choiceMenu(labels, selected, (index: number) => {
      if (generation === this.captions.generation) {
        this.captions.select(index === 0 ? undefined : tracks[index - 1], second);
      }
    });
  }

  @Builder
  options(menu: () => MenuSpec) {
    HuiMenu(menu().inWindow(this.getUIContext()), this.ui)
  }

  @Builder
  preference(title: string, label: () => string, menu: () => MenuSpec) {
    Row() {
      HuiSettingRow({ title: title }) {
        MenuLabel({ label: label(), fill: true }).width('65%')
      }
    }.width('100%').accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
      .bindMenu(this.options(menu), { placement: Placement.BottomRight })
  }

  @Builder
  adjust(name: string, value: () => number, max: number, min: number, unit: string, change: (n: number) => void) {
    Row() {
      Text(name).width($r('app.float.hui_size_64')).fontColor($r('app.color.ink')).fontSize($r('app.float.hui_font_size_section'))
      HuiSlider({ theme: this.ui, value: value(), min: min, max: max, step: min ? 1 : 5,
        config: { selectedColor: this.ui.accent, immersive: this.ui.immersive },
        onChange: (n: number) => { change(Math.round(n)); this.apply(); } }).layoutWeight(1)
      Text(value() + unit).width($r('app.float.hui_control_small')).textAlign(TextAlign.End).fontColor(this.ui.accent).fontSize($r('app.float.hui_font_size_caption'))
    }.height($r('app.float.hui_size_34')).width('100%')
  }

  build() {
    Column() {
      HuiSheetHeader({ theme: this.ui, title: this.defaultsOnly ? '字幕样式' : '字幕与画面',
        showBack: !this.defaultsOnly, back: this.back, close: () => { this.panel = ''; } }) {
        if (!this.defaultsOnly) {
          HuiButton({ theme: this.ui, compact: true, label: '导入', accessibilityLabel: '导入字幕',
            variant: AppButtonVariant.TEXT,
            showIcon: true, icon: $r('sys.symbol.plus'), disabled: this.picking, onTap: () => this.pick() })
        }
      }
      Scroll() {
        Column({ space: $r('app.float.hui_space_compact') }) {
          if (this.defaultsOnly) {
            Column() {
              Text('字幕效果预览').fontSize(this.look.size).fontColor(this.look.color)
                .fontWeight(this.look.bold ? FontWeight.Bold : FontWeight.Normal)
                .padding($r('app.float.hui_space_xs')).backgroundColor('rgba(0,0,0,' + this.look.shade / 100 + ')')
            }.height($r('app.float.caption_preview_height')).width('100%').backgroundColor($r('app.color.hui_overlay_caption_preview')).borderRadius($r('app.float.hui_radius_media'))
              .justifyContent(FlexAlign.End).padding({ bottom: huiExtent(this.getUIContext(), $r('app.float.caption_preview_height')) * this.look.bottom / 100 })
          } else {
            if (this.captions.message) {
              if (this.captions.discovering) {
                Row({ space: $r('app.float.hui_space_dense') }) {
                  LoadingProgress().width($r('app.float.hui_size_20')).height($r('app.float.hui_size_20')).color(this.ui.accent)
                  Text(this.captions.message).fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary'))
                }.height($r('app.float.hui_control_small'))
              } else {
                RetryAction({ message: this.captions.message, label: '刷新在线字幕', run: () => this.captions.discover(true) })
              }
            }
            if (this.warning) { Text(this.warning).fontSize($r('app.float.hui_font_size_caption')).fontColor(this.ui.accent) }
            if (this.captions.tracks.length) {
              this.preference('主字幕', () => this.trackLabel(this.captions.primary.id), () => this.trackMenu(false))
              this.preference('副字幕', () => this.trackLabel(this.captions.secondary.id), () => this.trackMenu(true))
              ForEach(this.captions.tracks, (t: Track) => {
                if (t.local) {
                  Row({ space: $r('app.float.hui_space_s') }) {
                    Text(this.captions.primary.id === t.id ? '主字幕' : this.captions.secondary.id === t.id ? '副字幕' : '本地')
                      .fontSize($r('app.float.hui_font_size_caption')).fontColor(this.ui.accent)
                    Text(t.label).fontSize($r('app.float.hui_font_size_section')).fontColor($r('app.color.ink')).layoutWeight(1)
                      .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
                    IconAction({ glass: false, label: '移除 ' + t.label, symbol: $r('sys.symbol.trash'), run: () => this.remove(t) })
                  }.width('100%')
                }
              }, (t: Track) => t.id)
              if (this.captions.primary.loading || this.captions.secondary.loading) {
                Text('正在加载字幕…').fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary'))
              } else if (this.captions.primary.error || this.captions.secondary.error) {
                Text('字幕加载失败，请在菜单中重新选择轨道').fontColor(this.ui.accent).fontSize($r('app.float.hui_font_size_caption'))
              }
            }
            Row({ space: $r('app.float.hui_space_xs') }) {
              Text('时间偏移').fontColor($r('app.color.ink')).fontSize($r('app.float.hui_font_size_section'))
              Blank()
              IconAction({ glass: false, label: '字幕提前 0.1 秒', symbol: $r('sys.symbol.minus'),
                disabled: this.captions.offset <= -10000, run: () => { this.captions.offset = Math.max(-10000, this.captions.offset - 100); } })
              Text((this.captions.offset > 0 ? '+' : '') + (this.captions.offset / 1000).toFixed(1) + ' s')
                .fontColor(this.ui.accent).fontSize($r('app.float.hui_font_size_section'))
              IconAction({ glass: false, label: '字幕延后 0.1 秒', symbol: $r('sys.symbol.plus'),
                disabled: this.captions.offset >= 10000, run: () => { this.captions.offset = Math.min(10000, this.captions.offset + 100); } })
              this.choice('归零', () => false, () => { this.captions.offset = 0; })
            }.width('100%')
            Row() {
              Text('提前').fontSize($r('app.float.hui_font_size_label')).fontColor($r('app.color.secondary'))
              HuiSlider({ theme: this.ui, value: this.captions.offset, min: -10000, max: 10000, step: 100,
                config: { selectedColor: this.ui.accent, immersive: this.ui.immersive },
                onChange: (n: number) => { this.captions.offset = Math.round(n / 100) * 100; } }).layoutWeight(1)
              Text('延后').fontSize($r('app.float.hui_font_size_label')).fontColor($r('app.color.secondary'))
            }.height($r('app.float.hui_size_26')).width('100%')
          }
          Row() {
            Text(this.defaultsOnly ? '默认样式' : '字幕样式').fontWeight(FontWeight.Medium).fontSize($r('app.float.hui_font_size_compact')).fontColor($r('app.color.ink'))
            Blank()
            Text('重置样式').fontSize($r('app.float.hui_font_size_caption')).fontColor(this.ui.accent).height($r('app.float.hui_control_small')).accessibilityRole(AccessibilityRoleType.BUTTON).onClick(() => {
              const defaults = new CaptionStyle();
              this.look.color = defaults.color;
              this.look.bold = defaults.bold;
              this.look.size = defaults.size;
              this.look.shade = defaults.shade;
              this.look.bottom = defaults.bottom;
              this.apply();
            })
          }.width('100%')
          Row({ space: $r('app.float.hui_space_s') }) {
            Text('颜色').width($r('app.float.hui_size_55')).fontColor($r('app.color.ink')).fontSize($r('app.float.hui_font_size_section'))
            ForEach(TINTS, (tint: string, index: number) => {
              ColorChoice({ value: tint, chosen: this.look.color === tint,
                name: ['白色', '黄色', '青色', '绿色'][index],
                run: () => { this.look.color = tint; this.apply(); } })
            })
            Blank()
            this.choice('粗体', () => this.look.bold, () => { this.look.bold = !this.look.bold; this.apply(); })
          }.width('100%')
          this.adjust('字号', () => this.look.size, 30, 12, ' vp', (n: number) => { this.look.size = n; })
          this.adjust('底色浓度', () => this.look.shade, 100, 0, '%', (n: number) => { this.look.shade = n; })
          this.adjust('底部距离', () => this.look.bottom, 50, 0, '%', (n: number) => { this.look.bottom = n; })
          if (!this.defaultsOnly) {
            this.preference('画面比例', () => RATIOS[this.ratio],
              () => choiceMenu(RATIOS, this.ratio, (index: number) => { this.ratio = index; }))
          }
        }.width('100%').alignItems(HorizontalAlign.Start)
          .padding({ right: $r('app.float.hui_space_m'), bottom: $r('app.float.hui_space_m') })
      }.scrollBar(BarState.Off).layoutWeight(1).align(Alignment.Top)
        .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
    }.width('100%').height('100%').padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') })
  }
}
