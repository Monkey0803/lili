import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { MenuLabel, choiceMenu, PREFERENCE_VALUE_MAX } from '../ui/Menu';
import { huiExtent, huiMenuOptions, HuiMenu, HuiSettingRow, MenuSpec } from 'harmony_ui';
import { HuiButton, AppButtonVariant, HuiSheetHeader, HuiTheme, HuiSlider, HuiSliderRow, HuiChoiceChip } from 'harmony_ui';
import { ColorChoice, IconAction, RetryAction } from '../ui/Appearance';
import { fileIo, picker } from '@kit.CoreFileKit';
import { HuiSearch } from 'harmony_ui';
import { timeLabel } from '../data/Bili';
import { copyLink } from './ShareVideo';
import { CaptionHit, Captions, CaptionStyle, parseLocal, RATIOS, TINTS, Track } from './Captions';

@Component
export struct CaptionSheet {
  @Consume ui: HuiTheme;
  @ObjectLink captions: Captions;
  @ObjectLink look: CaptionStyle;
  @Prop defaultsOnly: boolean = false;
  back: () => void = () => {};
  @Link panel: string;
  @Link ratio: number;
  chooseRatio: (mode: number) => void = () => {};
  @State warning: string = '';
  @State picking: boolean = false;
  apply: () => void = () => {};

  @Prop duration: number = 0;
  locate: (ms: number) => void = () => {};
  notify: (message: string) => void = () => {};
  @State private searching: boolean = false;
  @State private query: string = '';
  @State private hits: CaptionHit[] = [];
  @State private limit: number = 40;
  private primaryId: string = '';
  private secondaryId: string = '';
  private version: number = -1;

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
        MenuLabel({ label: label() }).constraintSize({ maxWidth: PREFERENCE_VALUE_MAX })
      }
    }.width('100%').accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
      .bindMenu(this.options(menu), huiMenuOptions(this.ui, { placement: Placement.BottomRight }))
  }

  @Builder
  adjust(name: string, value: () => number, max: number, min: number, unit: string, change: (n: number) => void) {
    HuiSliderRow({ theme: this.ui, label: name, value: value(), min: min, max: max, step: min ? 1 : 5, unit: unit,
      onChange: (n: number) => { change(Math.round(n)); this.apply(); } })
  }

  @Builder
  offsetRow(name: string, second: boolean, value: () => number) {
    Row({ space: $r('app.float.hui_space_xs') }) {
      Text(name + '偏移').flexShrink(1).fontColor($r('app.color.ink')).fontSize($r('app.float.hui_font_size_section'))
      Blank()
      IconAction({ glass: false, label: name + '提前 0.1 秒', symbol: $r('sys.symbol.minus'),
        disabled: value() <= -10000, run: () => { this.captions.shift(second, value() - 100); } })
      Text((value() > 0 ? '+' : '') + (value() / 1000).toFixed(1) + ' s')
        .fontColor(this.ui.accent).fontSize($r('app.float.hui_font_size_section'))
      IconAction({ glass: false, label: name + '延后 0.1 秒', symbol: $r('sys.symbol.plus'),
        disabled: value() >= 10000, run: () => { this.captions.shift(second, value() + 100); } })
      this.choice('归零', () => false, () => { this.captions.shift(second, 0); })
    }.width('100%')
    Row() {
      Text('提前').fontSize($r('app.float.hui_font_size_label')).fontColor($r('app.color.secondary'))
      HuiSlider({ theme: this.ui, value: value(), min: -10000, max: 10000, step: 100,
        config: { selectedColor: this.ui.accent, immersive: this.ui.immersive },
        onChange: (n: number) => { this.captions.shift(second, n); } }).layoutWeight(1)
      Text('延后').fontSize($r('app.float.hui_font_size_label')).fontColor($r('app.color.secondary'))
    }.height($r('app.float.hui_size_26')).width('100%')
  }

  @Builder
  transcript() {
    HuiSheetHeader({ theme: this.ui, title: '字幕全文搜索', showBack: true,
      back: () => { this.searching = false; }, close: () => { this.panel = ''; } })
    HuiSearch({ theme: this.ui, compact: true, inputId: 'captionQuery', limit: 100, text: this.query,
      placeholder: '搜索主副字幕', onChange: (text: string) => this.search(text) })
    List() {
      if (!this.hits.length) {
        ListItem() { Text('没有匹配的字幕').fontColor($r('app.color.secondary')).padding($r('app.float.hui_space_m')) }
      }
      ForEach(this.hits.slice(0, this.limit), (hit: CaptionHit) => {
        ListItem() {
          Row() {
            Column() {
              Text(this.stamp(hit)).fontColor(this.ui.accent).fontSize($r('app.float.hui_font_size_caption'))
              Text(hit.text).fontColor($r('app.color.ink')).fontSize($r('app.float.hui_font_size_section'))
            }.alignItems(HorizontalAlign.Start).layoutWeight(1).padding({ top: 8, bottom: 8 })
              .onClick(() => {
                if (this.version !== this.captions.generation || this.primaryId !== this.captions.primary.id ||
                  this.secondaryId !== this.captions.secondary.id) { this.searching = false; return; }
                this.locate(hit.start);
              })
            HuiButton({ theme: this.ui, compact: true, variant: AppButtonVariant.TEXT, label: '复制',
              onTap: () => {
                copyLink(hit.text).then(() => this.notify('字幕已复制')).catch(() => this.notify('复制失败'));
              } })
          }.width('100%')
        }
      }, (hit: CaptionHit, index: number) => index + ':' + this.stamp(hit) + hit.text)
      if (this.limit < this.hits.length) {
        ListItem() {
          HuiButton({ theme: this.ui, label: '加载更多', onTap: () => { this.limit += 40; } })
        }
      }
    }.width('100%').layoutWeight(1).edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
  }

  private search(text: string): void {
    this.version = this.captions.generation;
    this.primaryId = this.captions.primary.id;
    this.secondaryId = this.captions.secondary.id;
    this.query = text;
    this.limit = 40;
    this.hits = this.captions.search(text, this.duration);
  }

  private stamp(hit: CaptionHit): string {
    return (hit.secondary ? '副 ' : '主 ') + timeLabel(hit.start / 1000) + '.' + (hit.start % 1000).toString().padStart(3, '0');
  }

  build() {
    Column() {
      if (this.searching) { this.transcript() }
      else { this.settings() }
    }.width('100%').height('100%').padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') })
  }

  @Builder
  settings() {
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
            if (this.captions.primary.id) { this.offsetRow('主字幕', false, () => this.captions.offset) }
            if (this.captions.secondary.id) { this.offsetRow('副字幕', true, () => this.captions.secondaryOffset) }
            if (!this.captions.primary.loading && !this.captions.secondary.loading &&
              (this.captions.primary.rows.length || this.captions.secondary.rows.length)) {
              HuiSettingRow({ title: '字幕全文搜索', clickable: true, onAction: () => {
                this.search('');
                this.searching = true;
              } }) {}
            }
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
              () => choiceMenu(RATIOS, this.ratio, (index: number) => { this.chooseRatio(index); }))
          }
        }.width('100%').alignItems(HorizontalAlign.Start)
          .padding({ right: $r('app.float.hui_space_m'), bottom: $r('app.float.hui_space_m') })
      }.scrollBar(BarState.Off).layoutWeight(1).align(Alignment.Top)
        .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
    }.width('100%').height('100%')
  }
}
