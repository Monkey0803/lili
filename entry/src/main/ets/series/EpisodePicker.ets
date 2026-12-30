import { UIContext } from '@kit.ArkUI';
import { HuiChoiceChip, HuiSheetHeader, HuiTheme, HuiSearch, huiExtent, HuiMenu, huiMenuOptions, MenuSpec, MenuItemSpec } from 'harmony_ui';
import { readingSurface, wallpaperPadding } from '../ui/Appearance';
import { MoreMenuIcon } from '../ui/Menu';
import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { RestoreFrame } from '../ui/ListPositions';
import { Part, timeLabel, VideoInfo } from '../data/Bili';
import { Recent } from '../data/Recent';
import { startup } from '../player/Startup';
import { EPISODES_PER_GROUP, episodeColumns, episodeGroup, episodeLabel, episodePages, episodePercent,
  episodeRows, groupLabel, searchEpisodes } from './EpisodeLayout';

function largeText(ui: UIContext): boolean {
  return ui.px2vp(ui.fp2px(16)) > 20;
}

@Component
struct EpisodeRow {
  @Consume ui: HuiTheme;
  @Consume wallpaperVisible: boolean;
  @Prop parts: Part[];
  @Prop marks: number[];
  @Prop columns: number;
  @Prop highlight: number = 0;
  bvid: string = '';
  list: boolean = false;
  preview: boolean = false;
  select: (cid: number) => void = () => {};
  clear: (part: Part) => void = () => {};

  private statusText(value: number): string {
    return value < 0 ? '已看完' : value > 0 ? timeLabel(value) : '';
  }

  @Builder
  cell(part: Part, progress: number) {
    Stack({ alignContent: Alignment.Bottom }) {
      if (this.list) {
        Row({ space: $r('app.float.hui_space_s') }) {
          Text(part.part).layoutWeight(1).fontSize($r('app.float.hui_font_size_compact'))
            .fontColor($r('app.color.ink')).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          if (progress) {
            Text(this.statusText(progress)).fontSize($r('app.float.hui_font_size_label')).fontColor($r('app.color.secondary'))
          }
        }.height('100%').width('100%').padding({ left: $r('app.float.hui_space_s'), right: $r('app.float.hui_space_s') })
      } else {
        Text(episodeLabel(part)).fontSize($r('app.float.hui_font_size_compact')).maxFontScale(1.3)
          .fontWeight(progress > 0 ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(progress > 0 ? this.ui.accent : progress < 0 ? $r('app.color.secondary') : $r('app.color.ink'))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.Center)
          .padding({ top: part.episodeBadge ? $r('app.float.hui_space_dense') : 0,
            left: $r('app.float.hui_space_xxs'), right: $r('app.float.hui_space_xxs') }).width('100%').height('100%')
        if (part.episodeBadge) {
          Stack({ alignContent: Alignment.TopEnd }) {
            Text(part.episodeBadge).fontSize($r('app.float.hui_font_size_label')).maxFontScale(1)
              .fontColor(this.ui.accent).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ right: $r('app.float.hui_space_xs') })
          }.width('100%').height('100%').hitTestBehavior(HitTestMode.None)
        }
      }
      if (episodePercent(progress, part.duration) > 0) {
        Row() {
          Row().height($r('app.float.hui_indicator_height')).width(episodePercent(progress, part.duration) + '%')
            .backgroundColor(progress < 0 ? $r('app.color.secondary') : this.ui.accent)
        }.width('84%').height($r('app.float.hui_indicator_height')).borderRadius($r('app.float.hui_radius_indicator'))
          .clip(true).margin({ bottom: $r('app.float.hui_space_xs') })
      }
    }.layoutWeight(1).height($r('app.float.hui_tap_target_size'))
      .borderRadius($r('app.float.hui_radius_thumbnail'))
      .backgroundColor(this.preview && this.wallpaperVisible ? readingSurface(true) : $r('app.color.subtle'))
      .border({ width: 1, color: this.highlight === part.epId ? this.ui.accent : Color.Transparent })
      .accessibilityGroup(true).accessibilityText(part.part + ' ' + this.statusText(progress))
      .accessibilityRole(AccessibilityRoleType.BUTTON)
      .onVisibleAreaChange([0.65], (visible: boolean) => {
        if (this.preview) { startup.show(part.bvid || this.bvid, visible, part.cid, part.epId); }
      })
      .gesture(GestureGroup(GestureMode.Exclusive,
        LongPressGesture({ repeat: false }).onAction(() => this.clear(part)),
        TapGesture().onAction(() => this.select(part.cid))))
  }

  build() {
    Row({ space: $r('app.float.hui_space_s') }) {
      ForEach(this.parts, (part: Part, i: number) => {
        this.cell(part, this.marks[i] || 0)
      }, (part: Part, i: number) => part.epId + ':' + this.marks[i] + ':' + this.highlight)
      ForEach(episodeRows(this.parts.length, this.columns, 1), (i: number) => {
        Blank().layoutWeight(1)
      }, (i: number) => 'gap' + i)
    }.width('100%')
  }
}

@Component
struct EpisodeGroups {
  @Consume ui: HuiTheme;
  @Prop parts: Part[];
  @Prop @Watch('reveal') group: number;
  pick: (start: number) => void = () => {};
  private scroller: Scroller = new Scroller();

  private mounted: boolean = false;

  aboutToAppear(): void { this.mounted = true; }
  aboutToDisappear(): void { this.mounted = false; }

  private reveal(): void {
    this.getUIContext().postFrameCallback(new RestoreFrame(() => {
      if (this.mounted) {
        this.scroller.scrollToIndex(this.group / EPISODES_PER_GROUP, false, ScrollAlign.AUTO);
      }
    }));
  }

  build() {
    List({ scroller: this.scroller, initialIndex: this.group / EPISODES_PER_GROUP,
      space: huiExtent(this.getUIContext(), $r('app.float.hui_space_s')) }) {
      ForEach(episodePages(this.parts.length), (start: number) => {
        ListItem() {
          HuiChoiceChip({ theme: this.ui, compact: !largeText(this.getUIContext()), label: groupLabel(this.parts, start),
            selected: this.group === start, onPick: () => this.pick(start) })
        }
      }, (start: number) => String(start))
    }.listDirection(Axis.Horizontal).width('100%').height($r('app.float.hui_tap_target_size'))
      .scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
  }
}

@Component
export struct EpisodePreview {
  @Consume wallpaperVisible: boolean;
  @Prop video: VideoInfo;
  @Prop marks: number[];
  @Link anchor: number;
  @State columns: number = 5;
  select: (cid: number) => void = () => {};
  clear: (part: Part) => void = () => {};
  open: (index: number) => void = () => {};

  private end(start: number): number {
    return Math.min(this.video.parts.length, start + EPISODES_PER_GROUP);
  }

  private gridHeight(): number {
    const start = episodeGroup(this.anchor);
    const rows = Math.ceil((this.end(start) - start) / this.columns);
    return rows * huiExtent(this.getUIContext(), $r('app.float.hui_tap_target_size')) +
      (rows - 1) * huiExtent(this.getUIContext(), $r('app.float.hui_space_s'));
  }

  @Builder
  rows(start: number) {
    Column({ space: $r('app.float.hui_space_s') }) {
      ForEach(episodeRows(start, this.end(start), this.columns), (i: number) => {
        EpisodeRow({ parts: this.video.parts.slice(i, Math.min(i + this.columns, this.end(start))),
          bvid: this.video.bvid, marks: this.marks.slice(i, i + this.columns), columns: this.columns,
          preview: true, clear: this.clear, select: this.select })
      }, (i: number) => i + ':' + this.columns)
    }.width('100%')
  }

  build() {
    Column({ space: $r('app.float.hui_space_s') }) {
      Row() {
        Text('选集').fontSize($r('app.float.hui_font_size_body')).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
        Blank()
        Text('全 ' + this.video.parts.length + ' 集  ›').fontSize($r('app.float.hui_font_size_section'))
          .fontColor($r('app.color.secondary')).height($r('app.float.hui_tap_target_size'))
      }.width('100%').padding(wallpaperPadding(this.wallpaperVisible))
        .backgroundColor(readingSurface(this.wallpaperVisible)).borderRadius($r('app.float.hui_radius_media'))
        .accessibilityGroup(true).accessibilityText('全部选集').accessibilityRole(AccessibilityRoleType.BUTTON)
        .onClick(() => this.open(this.anchor))
      if (this.video.parts.length <= EPISODES_PER_GROUP) {
        this.rows(0)
      } else {
        EpisodeGroups({ parts: this.video.parts, group: episodeGroup(this.anchor),
          pick: (start: number) => { this.anchor = start; } })
        Swiper() {
          ForEach(episodePages(this.video.parts.length), (start: number) => {
            Column() {
              if (Math.abs(start - episodeGroup(this.anchor)) <= EPISODES_PER_GROUP) { this.rows(start) }
            }.width('100%')
          }, (start: number) => String(start))
        }.width('100%').height(this.gridHeight()).loop(false).indicator(false)
          .index(Math.floor(this.anchor / EPISODES_PER_GROUP))
          .onChange((page: number) => {
            if (page !== Math.floor(this.anchor / EPISODES_PER_GROUP)) { this.anchor = page * EPISODES_PER_GROUP; }
          })
      }
    }.width('100%').onAreaChange((_: Area, area: Area) => {
      const ui = this.getUIContext();
      this.columns = episodeColumns(Number(area.width), ui.px2vp(ui.fp2px(16)) / 16);
    })
  }
}

// Search results are immutable for the lifetime of a keyed list.
class EpisodeMatches implements IDataSource {
  indices: number[] = [];
  totalCount(): number { return this.indices.length; }
  getData(index: number): number { return this.indices[index]; }
  registerDataChangeListener(_listener: DataChangeListener): void {}
  unregisterDataChangeListener(_listener: DataChangeListener): void {}
}

@Component
export struct EpisodePanel {
  @Consume ui: HuiTheme;
  @Prop video: VideoInfo;
  @Prop marks: number[];
  recent: Recent = new Recent();
  @Prop uid: string;
  @Prop initial: number;
  @State list: boolean = false;
  @State columns: number = 5;
  @State group: number = 0;
  @State draft: string = '';
  @State query: string = '';
  @State highlight: number = 0;
  @State empty: boolean = false;
  @State revision: number = 0;
  private anchor: number = 0;
  private matches: EpisodeMatches = new EpisodeMatches();
  close: () => void = () => {};
  clear: (part?: Part) => void = () => {};
  select: (cid: number) => void = () => {};

  aboutToAppear(): void {
    this.list = this.recent.setting(this.uid, 'episodeList', false);
    this.anchor = this.initial;
    this.group = episodeGroup(this.initial);
  }

  private locate(index: number): void {
    this.anchor = index;
    this.group = episodeGroup(index);
    this.revision++;
  }

  private search(value: string): void {
    const text = value.trim();
    this.query = '';
    this.highlight = 0;
    this.empty = false;
    if (!text) { return; }
    const indices = searchEpisodes(this.video.parts, text);
    if (!indices.length) { this.empty = true; return; }
    if (/^[0-9]+$/.test(text) && indices.length === 1) {
      this.highlight = this.video.parts[indices[0]].epId || 0;
      this.locate(indices[0]);
      return;
    }
    this.matches = new EpisodeMatches();
    this.matches.indices = indices;
    this.query = text;
    this.revision++;
  }

  @Builder
  menu() {
    HuiMenu(MenuSpec.fromItems([new MenuItemSpec('clear', '清除本剧全部观看进度', () => this.clear()).markDanger()])
      .inWindow(this.getUIContext()), this.ui)
  }

  @Builder
  content(stride: number) {
    List({ initialIndex: Math.floor((this.anchor - this.group) / stride),
      space: huiExtent(this.getUIContext(), $r('app.float.hui_space_s')) }) {
      ForEach(episodeRows(this.group, Math.min(this.group + EPISODES_PER_GROUP, this.video.parts.length), stride), (i: number) => {
        ListItem() {
          EpisodeRow({ parts: this.video.parts.slice(i, Math.min(i + stride, this.group + EPISODES_PER_GROUP)),
            marks: this.marks.slice(i, i + stride), highlight: this.highlight, columns: stride,
            list: this.list, clear: this.clear, select: this.select })
        }
      }, (i: number) => String(i))
    }.layoutWeight(1).width('100%').edgeEffect(EdgeEffect.Spring, SHORT_SCROLL).onScrollIndex((first: number, last: number) => {
      if (first >= 0 && (this.anchor < this.group + first * stride || this.anchor >= this.group + (last + 1) * stride)) {
        this.anchor = this.group + first * stride;
      }
    })
  }

  build() {
    Column({ space: $r('app.float.hui_space_s') }) {
      HuiSheetHeader({ theme: this.ui, title: largeText(this.getUIContext()) ? '选集' : '全部选集 · ' + this.video.parts.length, close: this.close }) {
        if (!this.query) {
          HuiChoiceChip({ theme: this.ui, compact: !largeText(this.getUIContext()), label: this.list ? '网格' : '列表',
            onPick: () => {
              this.list = !this.list;
              this.recent.setSetting(this.uid, 'episodeList', this.list);
            } })
        }
        MoreMenuIcon({ label: '选集更多操作' })
          .bindMenu(this.menu(), huiMenuOptions(this.ui, { placement: Placement.BottomRight }))
      }
      HuiSearch({ theme: this.ui, compact: true, maxFontScale: 1.25, inputId: 'episode-search',
        placeholder: '输入集数或剧集名称', text: this.draft, limit: 100,
        onChange: (s: string) => { this.draft = s; if (!s) { this.search(''); } },
        onSubmit: (s: string) => { this.getUIContext().getFocusController().clearFocus(); this.search(s); } })
      if (this.empty) {
        Text('未找到匹配的剧集').fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary'))
      }
      if (this.query) {
        ForEach([this.revision], () => {
          List({ space: huiExtent(this.getUIContext(), $r('app.float.hui_space_s')) }) {
            LazyForEach(this.matches, (i: number) => {
              ListItem() {
                EpisodeRow({ parts: [this.video.parts[i]], marks: [this.marks[i]], columns: 1,
                  list: true, clear: this.clear, select: this.select })
              }
            }, (i: number) => String(i))
          }.layoutWeight(1).width('100%').edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
        }, (v: number) => String(v))
      } else {
        if (this.video.parts.length > EPISODES_PER_GROUP) {
          EpisodeGroups({ parts: this.video.parts, group: this.group, pick: (start: number) => {
            this.draft = '';
            this.search('');
            this.locate(start);
          } })
        }
        ForEach([this.revision + ':' + this.list + ':' + this.columns], () => {
          this.content(this.list ? 1 : this.columns)
        }, (key: string) => key)
      }
    }.width('100%').height('100%')
      .onAreaChange((_: Area, area: Area) => {
        const ui = this.getUIContext();
        this.columns = episodeColumns(Number(area.width) -
          2 * huiExtent(ui, $r('app.float.hui_space_l')), ui.px2vp(ui.fp2px(16)) / 16);
      })
      .padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l'), bottom: $r('app.float.hui_space_l') })
  }
}
