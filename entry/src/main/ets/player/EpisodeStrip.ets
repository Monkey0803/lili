import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { huiExtent } from '@yostar/harmony-ui';
import { HuiTheme } from '@yostar/harmony-ui';
import { Part } from '../data/Bili';

@Component
export struct EpisodeStrip {
  @Consume ui: HuiTheme;
  @Prop parts: Part[];
  @Prop @Watch('center') current: number;
  select: (index: number) => void = () => {};
  all: () => void = () => {};
  private list: Scroller = new Scroller();

  center(): void {
    this.list.scrollToIndex(this.current, true, ScrollAlign.CENTER);
  }

  build() {
    Column({ space: $r('app.float.hui_space_compact') }) {
      Row() {
        Text('选集').fontSize($r('app.float.hui_font_size_body')).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
        Blank()
        Text('全 ' + this.parts.length + ' 集  ›').fontColor($r('app.color.secondary')).fontSize($r('app.float.hui_font_size_section'))
          .height($r('app.float.hui_control_compact')).accessibilityRole(AccessibilityRoleType.BUTTON).onClick(() => this.all())
      }.width('100%')
      List({ scroller: this.list, initialIndex: Math.max(0, this.current - 1), space: huiExtent(this.getUIContext(), $r('app.float.hui_space_s')) }) {
        ForEach(this.parts, (item: Part, index: number) => {
          ListItem() {
            Text(String(index + 1)).fontSize($r('app.float.hui_font_size_compact')).fontWeight(FontWeight.Medium).textAlign(TextAlign.Center)
              .height($r('app.float.hui_size_42')).width($r('app.float.hui_row_height')).borderRadius($r('app.float.hui_radius_media'))
              .backgroundColor(index === this.current ? this.ui.tint : $r('app.color.subtle'))
              .fontColor(index === this.current ? this.ui.accent : $r('app.color.ink'))
              .border({ width: index === this.current ? 1 : 0, color: this.ui.accent, radius: 12 })
              .accessibilityText(item.part).accessibilityRole(AccessibilityRoleType.BUTTON)
              .onClick(() => this.select(index))
          }
        }, (item: Part) => String(item.epId || item.cid))
      }.listDirection(Axis.Horizontal).height($r('app.float.hui_control_small')).width('100%').scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
    }.width('100%')
  }
}
