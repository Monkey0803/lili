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
    Column({ space: 6 }) {
      Row() {
        Text('选集').fontSize(16).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
        Blank()
        Text('全 ' + this.parts.length + ' 集  ›').fontColor($r('app.color.secondary')).fontSize(14)
          .height(40).accessibilityRole(AccessibilityRoleType.BUTTON).onClick(() => this.all())
      }.width('100%')
      List({ scroller: this.list, initialIndex: Math.max(0, this.current - 1), space: 8 }) {
        ForEach(this.parts, (item: Part, index: number) => {
          ListItem() {
            Text(String(index + 1)).fontSize(15).fontWeight(FontWeight.Medium).textAlign(TextAlign.Center)
              .height(42).width(56).borderRadius(12)
              .backgroundColor(index === this.current ? this.ui.tint : $r('app.color.subtle'))
              .fontColor(index === this.current ? this.ui.accent : $r('app.color.ink'))
              .border({ width: index === this.current ? 1 : 0, color: this.ui.accent, radius: 12 })
              .accessibilityText(item.part).accessibilityRole(AccessibilityRoleType.BUTTON)
              .onClick(() => this.select(index))
          }
        }, (item: Part) => String(item.epId || item.cid))
      }.listDirection(Axis.Horizontal).height(44).width('100%').scrollBar(BarState.Off)
    }.width('100%')
  }
}
