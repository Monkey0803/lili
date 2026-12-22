import { tileCount } from '../ui/Responsive';
import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { HuiSheetHeader, HuiTheme, HuiChoiceChip } from 'harmony_ui';
import { CHANNELS, Channel, Feed } from '../data/Feed';
import { FeedTab } from '../data/Bili';

@Component
export struct ChannelPicker {
  @Consume ui: HuiTheme;
  @State channelColumns: number = 4;
  @ObjectLink feed: Feed;
  close: () => void = () => {};
  chooseChannel: (index: number) => void = () => {};
  build() {
    Column() {
      HuiSheetHeader({ theme: this.ui, title: '全部频道', close: () => { this.close(); } })
      Scroll() {
        GridRow({ columns: this.channelColumns, gutter: 8 }) {
          ForEach(CHANNELS, (item: Channel, index: number) => {
            GridCol() {
              HuiChoiceChip({ theme: this.ui, label: item.name, block: true,
                selected: this.feed.section === FeedTab.Channel && this.feed.channel === index,
                onPick: () => this.chooseChannel(index) })
            }
          }, (item: Channel) => String(item.id))
        }.padding({ top: $r('app.float.hui_space_compact'), bottom: $r('app.float.hui_space_l') })
          .onSizeChange((_old: SizeOptions, size: SizeOptions) => {
            const ui = this.getUIContext();
            this.channelColumns = Math.min(4, tileCount(Number(size.width), ui.px2vp(ui.fp2px(48)) + 16, 8));
          })
      }.scrollBar(BarState.Off).layoutWeight(1).align(Alignment.Top)
        .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
    }.width('100%').height('100%').padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') })
  }
}
