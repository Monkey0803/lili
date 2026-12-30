import { readingSurface, wallpaperPadding } from '../ui/Appearance';
import { Motion, MotionStyle, Tempo } from 'harmony_motion';
import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { HuiChoiceChip, HuiSheetHeader, HuiTheme, huiExtent } from 'harmony_ui';
import { Part, timeLabel, VideoInfo } from '../data/Bili';
import { EntryItem } from '../data/LibraryEntry';
import { Recent } from '../data/Recent';
import { startup } from '../player/Startup';
import { episodeColumns, episodePages, episodePageSize, episodeRows, episodeTarget } from './EpisodeLayout';

const GROUP_SIZE: number = 30;

@Component
struct EpisodeRow {
  @Consume ui: HuiTheme;
  @Prop parts: Part[];
  bvid: string = '';
  @Prop history: EntryItem[];
  @Prop target: number;
  @Prop start: number;
  @Prop columns: number;
  list: boolean = false;
  preview: boolean = false;
  select: (cid: number) => void = () => {};

  private progress(part: Part): string {
    const entry = this.history.find((row: EntryItem) => row.epId === part.epId);
    return !entry ? '' : entry.progress < 0 ? '已看完' : timeLabel(entry.progress);
  }

  @Builder
  cell(part: Part, active: boolean, progress: string) {
    Flex({ direction: this.list ? FlexDirection.Row : FlexDirection.Column,
      justifyContent: FlexAlign.Center, alignItems: ItemAlign.Center }) {
      Text(this.list ? part.part : part.episodeLabel || part.part)
        .fontSize($r('app.float.hui_font_size_compact')).fontWeight(active ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(active ? this.ui.accent : $r('app.color.ink')).maxLines(this.list ? 2 : 1)
        .textOverflow({ overflow: TextOverflow.Ellipsis }).flexGrow(this.list ? 1 : 0)
      if (progress || (!this.list && part.episodeBadge)) {
        Text(progress || part.episodeBadge || '').fontSize($r('app.float.hui_font_size_label'))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(0)
          .fontColor(progress ? $r('app.color.secondary') : this.ui.accent)
      }
    }.layoutWeight(1).height($r('app.float.hui_tap_target_size'))
      .padding({ left: $r('app.float.hui_space_xs'), right: $r('app.float.hui_space_xs') })
      .backgroundColor(active ? this.ui.tint : $r('app.color.subtle'))
      .animation(Motion.options(Tempo.Feedback, MotionStyle.Quick)).borderRadius($r('app.float.hui_radius_media'))
      .accessibilityGroup(true).accessibilityText(part.part + ' ' + progress).accessibilityRole(AccessibilityRoleType.BUTTON)
      .onVisibleAreaChange([0.65], (visible: boolean) => {
        if (this.preview) { startup.show(part.bvid || this.bvid, visible, part.cid, part.epId); }
      })
      .onClick(() => this.select(part.cid))
  }

  build() {
    Row({ space: $r('app.float.hui_space_s') }) {
      ForEach(this.parts, (part: Part, index: number) => {
        this.cell(part, this.target === this.start + index, this.progress(part))
      }, (part: Part) => String(part.epId) + ':' + this.progress(part) + ':' + this.target)
      ForEach(episodeRows(this.start + this.parts.length, this.start + this.columns, 1), (i: number) => {
        Blank().layoutWeight(1)
      }, (i: number) => 'gap' + i)
    }.width('100%')
  }
}

@Component
export struct EpisodePreview {
  @Consume wallpaperVisible: boolean;
  @Prop video: VideoInfo;
  @Prop @Watch('locate') history: EntryItem[];
  @State columns: number = 5;
  @State anchor: number = 0;
  @State target: number = -1;
  select: (cid: number) => void = () => {};
  open: (index: number) => void = () => {};

  aboutToAppear(): void { this.locate(); }

  locate(): void {
    this.target = episodeTarget(this.video.parts, this.history);
    this.anchor = Math.max(0, this.target);
  }

  private pageSize(): number {
    return episodePageSize(this.video.parts.length, this.columns);
  }

  private page(): number {
    return Math.floor(this.anchor / this.pageSize());
  }

  @Builder
  rows(start: number, end: number) {
    Column({ space: $r('app.float.hui_space_s') }) {
      ForEach(episodeRows(start, end, this.columns), (i: number) => {
        EpisodeRow({ parts: this.video.parts.slice(i, Math.min(i + this.columns, end)), bvid: this.video.bvid,
          history: this.history, target: this.target, start: i, columns: this.columns, preview: true, select: this.select })
      }, (i: number) => i + ':' + this.columns)
    }.width('100%')
  }

  build() {
    Column({ space: $r('app.float.hui_space_s') }) {
      Row() {
        Text('选集').fontSize($r('app.float.hui_font_size_body')).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
        Blank()
        Text('全 ' + this.video.parts.length + ' 集  ›').fontSize($r('app.float.hui_font_size_section'))
          .fontColor($r('app.color.secondary')).height($r('app.float.hui_control_small'))
          .accessibilityText('全部选集').accessibilityRole(AccessibilityRoleType.BUTTON).onClick(() => this.open(this.anchor))
      }.width('100%').padding(wallpaperPadding(this.wallpaperVisible))
        .backgroundColor(readingSurface(this.wallpaperVisible)).borderRadius($r('app.float.hui_radius_media'))
      if (this.video.parts.length <= this.pageSize()) {
        this.rows(0, this.video.parts.length)
      } else {
        Swiper() {
          ForEach(episodePages(this.video.parts.length, this.columns), (start: number, index: number) => {
            Column() {
              if (Math.abs(index - this.page()) <= 1) {
                this.rows(start, Math.min(start + this.pageSize(), this.video.parts.length))
              }
            }.width('100%').height('100%')
          }, (start: number) => start + ':' + this.columns)
        }.width('100%').height(2 * huiExtent(this.getUIContext(), $r('app.float.hui_tap_target_size')) +
          huiExtent(this.getUIContext(), $r('app.float.hui_space_s')))
          .loop(false).indicator(false).index(this.page())
          .onChange((page: number) => {
            if (page !== this.page()) { this.anchor = page * this.pageSize(); }
          })
        Text((this.page() + 1) + ' / ' + Math.ceil(this.video.parts.length / this.pageSize()))
          .fontSize($r('app.float.hui_font_size_label')).fontColor($r('app.color.secondary'))
          .padding(this.wallpaperVisible ? $r('app.float.hui_space_xs') : 0)
          .backgroundColor(readingSurface(this.wallpaperVisible)).borderRadius($r('app.float.hui_radius_media'))
      }
    }.width('100%').onAreaChange((_: Area, area: Area) => { this.columns = episodeColumns(Number(area.width)); })
  }
}

@Component
export struct EpisodePanel {
  @Consume ui: HuiTheme;
  @Prop video: VideoInfo;
  @Prop history: EntryItem[];
  recent: Recent = new Recent();
  @Prop uid: string;
  @Prop initial: number;
  @State list: boolean = false;
  @State columns: number = 5;
  @State group: number = 0;
  private anchor: number = 0;
  private target: number = -1;
  close: () => void = () => {};
  select: (cid: number) => void = () => {};

  aboutToAppear(): void {
    this.list = this.recent.setting(this.uid, 'episodeList', false);
    this.anchor = this.initial;
    this.group = Math.floor(this.initial / GROUP_SIZE) * GROUP_SIZE;
    this.target = episodeTarget(this.video.parts, this.history);
  }

  private label(start: number): string {
    const parts = this.video.parts;
    const end = Math.min(parts.length, start + GROUP_SIZE) - 1;
    const first = parts[start].episodeLabel || parts[start].part;
    return start === end ? first : first + '–' + (parts[end].episodeLabel || parts[end].part);
  }

  @Builder
  content(start: number, end: number, stride: number) {
    List({ initialIndex: Math.floor((this.anchor - start) / stride),
      space: huiExtent(this.getUIContext(), $r('app.float.hui_space_s')) }) {
      ForEach(episodeRows(start, end, stride), (i: number) => {
        ListItem() {
          EpisodeRow({ parts: this.video.parts.slice(i, Math.min(i + stride, end)), history: this.history, target: this.target, start: i,
            columns: stride, list: this.list, select: this.select })
        }
      }, (i: number) => String(i))
    }.layoutWeight(1).width('100%').edgeEffect(EdgeEffect.Spring, SHORT_SCROLL).onScrollIndex((first: number, last: number) => {
      if (first >= 0 && (this.anchor < start + first * stride || this.anchor >= start + (last + 1) * stride)) {
        this.anchor = start + first * stride;
      }
    })
  }

  build() {
    Column({ space: $r('app.float.hui_space_s') }) {
      HuiSheetHeader({ theme: this.ui, title: '全部选集 · ' + this.video.parts.length, close: this.close }) {
        HuiChoiceChip({ theme: this.ui, compact: true, label: this.list ? '切换网格' : '切换列表',
          onPick: () => {
            this.list = !this.list;
            this.recent.setSetting(this.uid, 'episodeList', this.list);
          } })
      }
      if (this.video.parts.length > GROUP_SIZE) {
        List({ initialIndex: Math.floor(this.group / GROUP_SIZE),
          space: huiExtent(this.getUIContext(), $r('app.float.hui_space_s')) }) {
          ForEach(episodeRows(0, this.video.parts.length, GROUP_SIZE), (start: number) => {
            ListItem() {
              HuiChoiceChip({ theme: this.ui, compact: true, label: this.label(start), selected: this.group === start,
                onPick: () => { this.anchor = start; this.group = start; } })
            }
          }, (start: number) => String(start))
        }.listDirection(Axis.Horizontal).width('100%').height($r('app.float.hui_control_small')).scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
      }
      // Recreate the list at the same episode when the row stride changes.
      ForEach([this.group], (start: number) => {
        this.content(start, Math.min(start + GROUP_SIZE, this.video.parts.length), this.list ? 1 : this.columns)
      }, (start: number) => start + ':' + this.list + ':' + this.columns)
    }.width('100%').height('100%')
      .onAreaChange((_: Area, area: Area) => { this.columns = episodeColumns(Number(area.width) -
        2 * huiExtent(this.getUIContext(), $r('app.float.hui_space_l'))); })
      .padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l'), bottom: $r('app.float.hui_space_l') })
  }
}
