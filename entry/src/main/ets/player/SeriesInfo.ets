import { DescriptionIcon } from './WatchInfo';
import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { EpisodeStrip } from './EpisodeStrip';
import { HuiTheme } from 'harmony_ui';
import { SwitchControl } from '../ui/Appearance';
import { MODES } from './PlayPlan';
import { VideoInfo } from '../data/Bili';

@Component
export struct SeriesInfo {
  @Consume ui: HuiTheme;
  @Prop video: VideoInfo;
  @Prop detailPane: number;
  @Prop part: number;
  @Prop mode: number;
  @Prop skip: boolean;
  @Prop clearance: number;
  @Link panel: string;
  selectPart: (index: number) => void = () => {};
  changeSkip: (skip: boolean) => void = () => {};
  @BuilderParam seriesHeading: () => void;
  @BuilderParam links: () => void;

  build() {
    Scroll() {
      Column({ space: $r('app.float.hui_space_dense') }) {
        if (!this.detailPane) { this.seriesHeading() }
        EpisodeStrip({ parts: this.video.parts, current: this.part, select: (index: number) => this.selectPart(index),
          all: () => { this.panel = '选集'; } })
        Row() {
          Text('播放模式').fontSize($r('app.float.hui_font_size_compact')).fontColor($r('app.color.ink'))
          Blank()
          Text(MODES[this.mode] + '  ›').fontColor(this.ui.accent).fontSize($r('app.float.hui_font_size_section'))
        }.width('100%').height($r('app.float.hui_size_42')).onClick(() => { this.panel = '播放设置'; })
        Row() {
          Text('跳过片头片尾').fontSize($r('app.float.hui_font_size_compact')).fontColor($r('app.color.ink'))
          Blank()
          SwitchControl({ label: '跳过片头片尾', checked: this.skip, change: (value: boolean) => {
            this.changeSkip(value);
          } })
        }.width('100%').height($r('app.float.hui_size_42'))
        if (this.skip && !this.video.parts[this.part].skip?.op?.end && !this.video.parts[this.part].skip?.ed?.end) {
          Text('本集暂无片头片尾标记').fontSize($r('app.float.hui_font_size_label')).fontColor($r('app.color.secondary'))
        }
        if (this.video.description.trim()) {
          Divider().color($r('app.color.subtle'))
          Row() {
            Text('剧集简介').fontWeight(FontWeight.Bold).fontSize($r('app.float.hui_font_size_body')).fontColor($r('app.color.ink'))
            Blank()
            DescriptionIcon()
          }.height($r('app.float.hui_control_compact')).width('100%')
            .accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
            .onClick(() => { this.panel = '简介'; })
          Text(this.video.description).fontSize($r('app.float.hui_font_size_section')).fontColor($r('app.color.secondary')).lineHeight($r('app.float.hui_line_height_compact'))
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        this.links()
      }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l'),
          top: $r('app.float.hui_space_l'), bottom: this.clearance })
    }.scrollBar(BarState.Off).layoutWeight(1).align(Alignment.Top)
      .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
  }
}
