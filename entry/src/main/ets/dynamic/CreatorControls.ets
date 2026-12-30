import { SegmentButtonV2Items } from '@kit.ArkUI';
import { MotionPolicy } from 'harmony_motion';
import { HuiTheme, HuiSearch, HuiSegmentButton } from 'harmony_ui';
import { RestoreFrame } from '../ui/ListPositions';
import { Timeline } from './Timeline';

export class CreatorScroll {
  readonly uploads: Scroller = new Scroller();
  readonly activities: Scroller = new Scroller();
  readonly swiper: SwiperController = new SwiperController();
  search: (value: string) => void = () => {};
  focused: boolean = false;
  restoreFocus: boolean = false;
}

@Component
export struct CreatorControls {
  @Consume ui: HuiTheme;
  @Consume wallpaperVisible: boolean;
  @ObjectLink model: Timeline;
  scroll: CreatorScroll = new CreatorScroll();
  private readonly sections: SegmentButtonV2Items = new SegmentButtonV2Items([{ text: '投稿' }, { text: '动态' }]);

  // Reparenting the controls replaces the Search node, not the draft or scroll controllers.
  private restoreFocus(): void {
    if (!this.scroll.restoreFocus) { return; }
    this.scroll.restoreFocus = false;
    const ui = this.getUIContext();
    const pinned = this.model.compactHeader;
    ui.postFrameCallback(new RestoreFrame(() => {
      if (this.model.videos && this.model.compactHeader === pinned) { ui.getFocusController().requestFocus('creator-search'); }
    }));
  }

  private searchHint(): string {
    const ui = this.getUIContext();
    return ui.px2vp(ui.fp2px(16)) > 16 ? '搜索' : '搜索投稿';
  }

  build() {
    Row({ space: $r('app.float.hui_space_s') }) {
      HuiSegmentButton({ theme: this.ui, items: this.sections, selectedIndex: this.model.videos ? 0 : 1,
        controlId: 'creator-sections', config: { compact: true, immersive: this.ui.immersive, width: '44%' },
        onSelectedIndexChange: (index: number) => {
          if (this.model.videos !== (index === 0)) { this.scroll.swiper.changeIndex(index, !MotionPolicy.reduced); }
        } })
      if (this.model.videos) {
        Stack() {
          HuiSearch({ compact: true, maxFontScale: 1.25, theme: this.ui, inputId: 'creator-search', text: this.model.uploadDraft,
            placeholder: this.searchHint(), limit: 100, useImmersiveMaterial: this.ui.immersive,
            onSearchFocus: () => { this.scroll.focused = true; },
            onSearchBlur: () => { this.scroll.focused = false; },
            onChange: (text: string) => {
              this.model.uploadDraft = text;
              if (!text && this.model.submissions.keyword) { this.scroll.search(''); }
            }, onSubmit: (text: string) => this.scroll.search(text) })
        }.layoutWeight(1).height($r('app.float.hui_tap_target_size'))
          .onAppear(() => this.restoreFocus())
      }
    }.width('100%').height($r('app.float.hui_tap_target_size'))
      .padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') })
      .backgroundColor(this.model.compactHeader || this.wallpaperVisible ? Color.Transparent : $r('app.color.surface'))
  }
}
