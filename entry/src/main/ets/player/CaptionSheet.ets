import { fileIo, picker } from '@kit.CoreFileKit';
import { Captions, CaptionStyle, parseLocal, RATIOS, TINTS, Track } from './Captions';

const PINK: string = '#E93669';
const INK: string = '#191D2A';

@Component
export struct CaptionSheet {
  @ObjectLink captions: Captions;
  @ObjectLink look: CaptionStyle;
  @Prop defaultsOnly: boolean = false;
  @Prop fullscreen: boolean;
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
    Text(title).fontSize(14).fontColor(selected() ? PINK : INK).height(32)
      .backgroundColor(selected() ? '#FFEAF0' : '#F1F3F8').borderRadius(10)
      .padding({ left: 9, right: 9 }).margin({ right: 6, bottom: 6 }).onClick(action)
  }

  @Builder
  languages(second: boolean) {
    Row({ space: 8 }) {
      Text(second ? '副字幕' : '主字幕').fontSize(14).fontColor(INK)
      Scroll() {
        Row() {
          this.choice('关闭', () => !(second ? this.captions.secondary.id : this.captions.primary.id),
            () => this.captions.select(undefined, second))
          ForEach(this.captions.tracks, (t: Track) => {
            if ((second ? this.captions.primary.id : this.captions.secondary.id) !== t.id) {
              this.choice(t.label, () => (second ? this.captions.secondary.id : this.captions.primary.id) === t.id,
                () => this.captions.select(t, second))
            }
          }, (t: Track) => t.id)
        }
      }.layoutWeight(1).scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).align(Alignment.Start)
    }.width('100%')
  }

  @Builder
  adjust(name: string, value: () => number, max: number, min: number, unit: string, change: (n: number) => void) {
    Row() {
      Text(name).width(64).fontColor(INK).fontSize(14)
      Slider({ value: value(), min: min, max: max, step: min ? 1 : 5 }).layoutWeight(1)
        .selectedColor(PINK).blockSize({ width: 16, height: 16 })
        .onChange((n: number) => { change(Math.round(n)); this.apply(); })
      Text(value() + unit).width(44).textAlign(TextAlign.End).fontColor(PINK).fontSize(13)
    }.height(34).width('100%')
  }

  build() {
    Stack({ alignContent: this.fullscreen ? Alignment.End : Alignment.Bottom }) {
      Row().width('100%').height('100%').backgroundColor('#18000000').onClick(() => { this.panel = ''; })
      Column() {
        Row() {
          Text(this.defaultsOnly ? '字幕样式' : '字幕与画面').fontSize(18).fontWeight(FontWeight.Bold).fontColor(INK)
          Blank()
          if (!this.defaultsOnly) {
            Text('导入字幕').fontColor(PINK).height(42).fontSize(14).enabled(!this.picking).onClick(() => this.pick())
          }
          Text('完成').fontColor(INK).margin({ left: 18 }).fontSize(15).height(42).onClick(() => { this.panel = ''; })
        }.width('100%')
        Scroll() {
          Column({ space: 6 }) {
            if (this.defaultsOnly) {
              Column() {
                Text('字幕效果预览').fontSize(this.look.size).fontColor(this.look.color)
                  .fontWeight(this.look.bold ? FontWeight.Bold : FontWeight.Normal)
                  .padding(5).backgroundColor('rgba(0,0,0,' + this.look.shade / 100 + ')')
              }.height(110).width('100%').backgroundColor('#647894').borderRadius(12)
                .justifyContent(FlexAlign.End).padding({ bottom: 110 * this.look.bottom / 100 })
            } else {
              if (this.captions.message) {
                Text(this.captions.message + ' · 刷新').fontColor('#687188').fontSize(13).height(25)
                  .onClick(() => this.captions.discover(true))
              }
              if (this.warning) { Text(this.warning).fontSize(13).fontColor(PINK) }
              if (this.captions.tracks.length) {
                this.languages(false)
                this.languages(true)
                if (this.captions.primary.loading || this.captions.secondary.loading) {
                  Text('正在加载字幕…').fontSize(13).fontColor('#687188')
                } else if (this.captions.primary.error || this.captions.secondary.error) {
                  Text('字幕加载失败，点击轨道重试').fontColor(PINK).fontSize(13)
                }
              }
              Row({ space: 8 }) {
                Text('时间偏移').fontColor(INK).fontSize(14)
                Blank()
                this.choice('−', () => false, () => { this.captions.offset = Math.max(-10000, this.captions.offset - 100); })
                Text((this.captions.offset > 0 ? '+' : '') + (this.captions.offset / 1000).toFixed(1) + ' s')
                  .fontColor(PINK).fontSize(14)
                this.choice('＋', () => false, () => { this.captions.offset = Math.min(10000, this.captions.offset + 100); })
                this.choice('归零', () => false, () => { this.captions.offset = 0; })
              }.width('100%')
              Row() {
                Text('提前').fontSize(12).fontColor('#687188')
                Slider({ value: this.captions.offset, min: -10000, max: 10000, step: 100 })
                  .layoutWeight(1).selectedColor(PINK).blockSize({ width: 16, height: 16 })
                  .onChange((n: number) => { this.captions.offset = Math.round(n / 100) * 100; })
                Text('延后').fontSize(12).fontColor('#687188')
              }.height(26).width('100%')
            }
            Row({ space: 9 }) {
              Text('颜色').width(55).fontColor(INK).fontSize(14)
              ForEach(TINTS, (tint: string) => {
                Text(this.look.color === tint ? '✓' : '').fontColor(INK).width(26).height(26)
                  .backgroundColor(tint).borderRadius(13).textAlign(TextAlign.Center)
                  .border({ width: 1, color: '#CDD2DE' }).onClick(() => { this.look.color = tint; this.apply(); })
              })
              Blank()
              this.choice('粗体', () => this.look.bold, () => { this.look.bold = !this.look.bold; this.apply(); })
            }.width('100%')
            this.adjust('字号', () => this.look.size, 30, 12, ' vp', (n: number) => { this.look.size = n; })
            this.adjust('底色浓度', () => this.look.shade, 100, 0, '%', (n: number) => { this.look.shade = n; })
            this.adjust('底部距离', () => this.look.bottom, 50, 0, '%', (n: number) => { this.look.bottom = n; })
            Row() {
              Text(this.defaultsOnly ? '默认样式' : '画面比例').fontWeight(FontWeight.Medium).fontSize(15).fontColor(INK)
              Blank()
              Text('重置样式').fontSize(13).fontColor(PINK).height(26).onClick(() => {
                const defaults = new CaptionStyle();
                this.look.color = defaults.color;
                this.look.bold = defaults.bold;
                this.look.size = defaults.size;
                this.look.shade = defaults.shade;
                this.look.bottom = defaults.bottom;
                this.apply();
              })
            }.width('100%')
            if (!this.defaultsOnly) {
              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(RATIOS, (label: string, i: number) => {
                  this.choice(label, () => this.ratio === i, () => { this.ratio = i; })
                })
              }.width('100%')
              ForEach(this.captions.tracks, (t: Track) => {
                if (t.local) {
                  Text('移除  ' + t.label + '  ×').fontSize(13).fontColor(PINK).height(32).onClick(() => this.remove(t))
                }
              }, (t: Track) => t.id)
            }
          }.width('100%').alignItems(HorizontalAlign.Start).padding({ bottom: 12 })
        }.layoutWeight(1).align(Alignment.Top)
      }.width(this.fullscreen ? 350 : '100%').height(this.fullscreen ? '100%' : 510)
        .constraintSize({ maxHeight: this.fullscreen ? '100%' : '66%' }).backgroundColor(Color.White)
        .padding({ left: 16, right: 16, top: 6 }).borderRadius(18)
    }.width('100%').height('100%')
  }
}
