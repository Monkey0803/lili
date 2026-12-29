import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { HuiSheetHeader, HuiTheme, HuiChoiceChip } from 'harmony_ui';
import { Point } from './VideoDetails';
import { CollectionItem, VideoInfo, Part, timeLabel, qualityLabel, CODECS } from '../data/Bili';
import { Playback, RATES } from './Playback';

@Component
export struct WatchPicker {
  @Consume ui: HuiTheme;
  @ObjectLink player: Playback;
  @Prop video: VideoInfo;
  @Prop points: Point[];
  @Prop part: number;
  @Prop sheetKind: string;
  @Prop cid: number;
  @Link panel: string;
  feedback: (message: string) => void = () => {};
  reveal: () => void = () => {};
  pickCollection: (item: CollectionItem) => void = () => {};
  selectPart: (index: number) => void = () => {};

  @Builder
  choice(label: string, current: boolean, pick: () => void) {
    Row({ space: $r('app.float.hui_space_dense') }) {
      Text(label).fontSize($r('app.float.hui_font_size_compact')).fontColor(current ? this.ui.accent : $r('app.color.ink')).layoutWeight(1).maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      if (current) { SymbolGlyph($r('sys.symbol.checkmark')).fontSize($r('app.float.hui_icon_size_small')).fontColor([this.ui.accent]) }
    }.padding({ left: $r('app.float.hui_space_m'), right: $r('app.float.hui_space_m') }).height($r('app.float.hui_size_50')).width('100%').borderRadius($r('app.float.hui_radius_media'))
      .backgroundColor(current ? this.ui.tint : $r('app.color.surface'))
      .onClick(() => { this.panel = ''; pick(); this.reveal(); })
  }

  private initialRow(): number {
    if (this.panel === '选集') { return this.part; }
    if (this.panel === '视频合集') {
      return Math.max(0, this.video.collection.findIndex((item: CollectionItem) => item.bvid === this.video.bvid));
    }
    if (this.panel === '视频章节') {
      const time = this.player.position / 1000;
      return Math.max(0, this.points.findIndex((p: Point) => time >= p.from && time < p.to));
    }
    return 0;
  }

  build() {
    Column() {
      HuiSheetHeader({ theme: this.ui, title: this.sheetKind === '视频合集' ? this.video.collectionTitle :
        this.sheetKind === '选集' ? '选集 · ' + this.video.parts.length : this.sheetKind,
        close: () => { this.panel = ''; this.reveal(); } })
      List({ initialIndex: this.initialRow() }) {
        if (this.sheetKind === '倍速') {
          ForEach(RATES, (rate: number) => {
            ListItem() { this.choice(String(rate), this.player.rate === rate, () => this.player.setRate(rate)) }
          })
        } else if (this.sheetKind === '视频章节') {
          ForEach(this.points, (p: Point) => {
            ListItem() {
              this.choice(timeLabel(p.from) + '   ' + p.content,
                this.player.position >= p.from * 1000 && this.player.position < p.to * 1000, () => {
                  if (!this.player.ready) { this.feedback('请等待视频加载'); return; }
                  if (p.from * 1000 >= this.player.duration) { this.feedback('超出当前可播放范围'); return; }
                  this.player.seek(p.from * 1000);
                })
            }
          }, (p: Point) => String(p.from))
        } else if (this.sheetKind === '视频合集') {
          ForEach(this.video.collection, (item: CollectionItem, i: number) => {
            ListItem() {
              Column() {
                if (item.section && (i === 0 || this.video.collection[i - 1].section !== item.section)) {
                  Text(item.section).fontColor($r('app.color.secondary')).fontSize($r('app.float.hui_font_size_caption')).height($r('app.float.hui_size_32')).padding({ left: $r('app.float.hui_space_m') })
                }
                this.choice((i + 1) + '   ' + item.title, item.bvid === this.video.bvid &&
                  (!item.cid || item.cid === this.cid || this.video.parts.length <= 1),
                  () => this.pickCollection(item))
              }.alignItems(HorizontalAlign.Start)
            }
          }, (item: CollectionItem) => item.bvid + ':' + item.cid)
        } else if (this.sheetKind === '选集') {
          ForEach(this.video.parts, (item: Part, index: number) => {
            ListItem() {
              this.choice((item.epId ? '' : 'P' + item.page + '   ') + item.part + '   ·   ' + timeLabel(item.duration), index === this.part, () => {
                this.selectPart(index);
              })
            }
          }, (item: Part) => String(item.epId || item.cid))
        } else {
          ListItem() {
            Column({ space: $r('app.float.hui_space_s') }) {
              Text('视频编码 · 当前 ' + CODECS[this.player.codec]).fontSize($r('app.float.hui_font_size_section')).fontColor($r('app.color.secondary'))
              Row({ space: $r('app.float.hui_space_compact') }) {
                ForEach(CODECS, (label: string, index: number) => {
                  HuiChoiceChip({ theme: this.ui, label: label, block: true, compact: true,
                    selected: this.player.preferred === index, disabled: !!index && !this.player.codecs.includes(index),
                    onPick: () => { this.panel = ''; this.player.selectCodec(index); this.reveal(); } }).layoutWeight(1)
                })
              }.width('100%')
              Text('仅显示当前可用画质，灰色编码受片源或设备限制').fontColor($r('app.color.secondary')).fontSize($r('app.float.hui_font_size_label'))
            }.width('100%').padding($r('app.float.hui_space_s')).alignItems(HorizontalAlign.Start)
          }
          ForEach(this.player.choices, (id: number) => {
            ListItem() { this.choice(qualityLabel(id), this.player.quality === id, () => this.player.selectQuality(id)) }
          })
        }
      }.scrollBar(BarState.Off).width('100%').layoutWeight(1)
        .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
    }.width('100%').height('100%').padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l'), bottom: $r('app.float.hui_space_m') })
  }
}
